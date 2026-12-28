package cn.zhijing;

import com.fasterxml.jackson.databind.*;
import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.util.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api")
public class StudyApi {
    private final Workspace w;
    private final Catalog catalog;
    private final SessionAuth auth;
    private final ObjectMapper json;
    private final String base,secret;
    private final HttpClient client=HttpClient.newBuilder().version(HttpClient.Version.HTTP_1_1).connectTimeout(Duration.ofMillis(250)).build();

    StudyApi(Workspace w,Catalog catalog,SessionAuth auth,ObjectMapper json,@Value("${study.ai}") String base,@Value("${study.token}") String secret){
        this.w=w;this.catalog=catalog;this.auth=auth;this.json=json;this.base=base;this.secret=secret;
        if(secret.length()<16)throw new IllegalArgumentException("SERVICE_TOKEN is too short");
    }
    private static Object ok(Object data){return Map.of("code",0,"message","ok","data",data);}
    @ExceptionHandler(ResponseStatusException.class)
    ResponseEntity<?> fail(ResponseStatusException e){
        return ResponseEntity.status(e.getStatusCode()).body(Map.of("code",e.getStatusCode().value(),"message",e.getReason()));
    }
    @GetMapping("/health") Object health(){return ok("ready");}
    @PostMapping("/auth/register") Object register(@RequestBody SessionAuth.Registration form){
        auth.register(form);return ok(true);
    }
    record Login(String username,String password){}
    @PostMapping("/auth/login") Object login(@RequestBody Login input){
        if(input.username()==null||input.password()==null||input.password().length()>72)throw Workspace.bad();
        return ok(auth.login(input.username(),input.password()));
    }
    @PostMapping("/auth/logout") Object logout(@RequestHeader(value="Authorization",defaultValue="") String key){
        auth.logout(key);return ok(true);
    }
    @GetMapping("/workspace") Object state(@RequestHeader(value="Authorization",defaultValue="") String key){
        return ok(w.get(auth.require(key,null)));
    }
    @PostMapping("/workspace/actions") Object act(@RequestHeader(value="Authorization",defaultValue="") String key,@RequestBody Workspace.Action action){
        w.act(auth.require(key,null),action);return ok(true);
    }
    @PutMapping("/user/profile") Object profile(@RequestHeader(value="Authorization",defaultValue="") String key,@RequestBody Workspace.Profile p){
        var uid=auth.require(key,"STUDENT").id();
        w.profile(uid,p);return ok(w.profile(uid));
    }
    record Weights(List<Integer> weights){}
    @PutMapping("/admin/weights") Object config(@RequestHeader(value="Authorization",defaultValue="") String key,@RequestBody Weights body){
        auth.require(key,"ADMIN");w.configure(body.weights());return ok(w.config());
    }
    private JsonNode call(String path,long uid,Object payload,int ms) throws Exception{
        String trace=UUID.randomUUID().toString();
        var req=HttpRequest.newBuilder(URI.create(base+path)).timeout(Duration.ofMillis(ms))
            .header("Content-Type","application/json").header("X-User-Id",String.valueOf(uid))
            .header("X-Service-Token",secret).header("X-Trace-Id",trace)
            .POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(payload))).build();
        var res=client.send(req,HttpResponse.BodyHandlers.ofString());
        if(res.statusCode()!=200)throw new java.io.IOException("upstream "+res.statusCode());
        var body=json.readTree(res.body());
        if(body.path("code").asInt(-1)!=0)throw new java.io.IOException("bad upstream response");
        return body.required("data");
    }
    @GetMapping("/recommendations") Object recommend(@RequestHeader(value="Authorization",defaultValue="") String key){
        long uid=auth.require(key,"STUDENT").id();
        Workspace.Config c=w.config();
        var weights=c.weights();
        var recent=catalog.db.query("""
            select * from user_behavior where user_id=? and behavior_type in ('VIEW','FAVORITE','UNFAVORITE','COMPLETE','LIKE','RATE')
            order by id desc limit 200""",(r,i)->Map.of("resourceId",r.getString("resource_id"),"type",r.getString("behavior_type"),
                "at",r.getTimestamp("create_time").toInstant().toString(),"value",r.getDouble("behavior_value")),uid);
        Collections.reverse(recent);
        var preferences=w.profile(uid);
        var profile=Map.of("interests",preferences.interests().stream().map(t->Map.of("tagId",t,"weight",1d)).toList(),"goal",preferences.goal());
        var payload=Map.of("modelVersion","demo-1","configVersion",c.version(),"recent",recent,"profile",profile,
            "excludeIds",w.hidden(uid),"weights",Map.of("cf",weights.get(0)/100d,"content",weights.get(1)/100d,"semantic",weights.get(2)/100d));
        Map<String,Object> ranked=new LinkedHashMap<>();
        boolean degraded=false;
        try{
            var data=call("/recommend",uid,payload,300);
            if(!data.path("modelVersion").asText().equals("demo-1")||!data.path("configVersion").asText().equals(c.version())||!data.path("list").isArray())
                throw new IllegalStateException("version");
            for(JsonNode candidate:data.get("list")){
                String rid=candidate.path("resourceId").asText();
                if(catalog.items.containsKey(rid))ranked.put(rid,candidate);
            }
        }catch(Exception e){
            if(e instanceof InterruptedException)Thread.currentThread().interrupt();
            degraded=true;
        }
        var allowed=new LinkedHashSet<>(catalog.visible());
        allowed.removeAll(w.hidden(uid));allowed.removeAll(w.taskIds(uid,true));
        ranked.keySet().retainAll(allowed);
        if(ranked.size()<10){
            var fallback=new ArrayList<>(allowed);
            fallback.sort(Comparator.comparingInt((String id)->{
                int n=0;
                for(JsonNode tag:catalog.items.get(id).get("tags"))if(preferences.interests().contains(tag.asText()))n++;
                return -n;
            }));
            for(String rid:fallback){
                if(ranked.size()>=10)break;
                var resource=catalog.items.get(rid);
                String category=resource.get("category").asText();
                ranked.putIfAbsent(rid,Map.of("resourceId",rid,"reason","可用练习 · "+category));
            }
        }
        return ok(Map.of("list",ranked.values().stream().limit(10).toList(),"configVersion",c.version(),"degraded",degraded));
    }
}
