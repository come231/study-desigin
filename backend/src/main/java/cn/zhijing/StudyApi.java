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
}
