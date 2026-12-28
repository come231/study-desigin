package cn.zhijing;

import java.time.*;
import java.sql.Timestamp;
import java.util.*;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
class Workspace {
    private final JdbcTemplate db;
    private final Catalog catalog;
    Workspace(Catalog catalog){this.catalog=catalog;db=catalog.db;}
    List<String> ids(String sql,Object...args){
        return db.query(sql,(r,i)->r.getString(1),args);
    }
    List<String> hidden(long id){
        return ids("select resource_id from user_feedback where user_id=? and (expire_time is null or expire_time>current_timestamp)",id);
    }
    List<String> taskIds(long id,boolean done){
        return ids("""
            select t.resource_id from learning_plan_item t join learning_plan p on p.id=t.plan_id
            where p.user_id=? and p.generation_key='workspace' and p.deleted=0
            """+(done?"and t.status=2 ":"")+"order by t.id",id);
    }
    record Config(String version,List<Integer> weights){}
    Config config(){
        return db.queryForObject("select * from recommendation_config where is_active=1 order by id desc limit 1",
            (r,i)->new Config(r.getString("config_version"),List.of(Math.round(100*r.getFloat("alpha_cf")),
                Math.round(100*r.getFloat("beta_content")),Math.round(100*r.getFloat("gamma_semantic")))));
    }
    @Transactional
    public void configure(List<Integer> w){
        if(w==null||w.size()!=3||w.stream().anyMatch(x->x==null||x<0||x>100)||w.stream().mapToInt(x->x).sum()!=100)throw bad();
        db.update("update recommendation_config set is_active=0 where is_active=1");
        db.update("insert into recommendation_config(config_name,alpha_cf,beta_content,gamma_semantic,config_version,cold_start_strategy) values(?,?,?,?,?,'TAG')",
            "管理员配置",w.get(0)/100d,w.get(1)/100d,w.get(2)/100d,UUID.randomUUID().toString());
    }
    record Profile(String goal,List<String> interests){}
    Profile profile(long uid){
        var tags=ids("select t.name from user_interest i join resource_tag t on i.tag_id=t.id where i.user_id=? and i.source='MANUAL' order by t.id",uid);
        var goals=ids("select coalesce(learning_goal,'') from user_profile where user_id=?",uid);
        return new Profile(goals.isEmpty()?"":goals.get(0),tags);
    }
    @Transactional
    public void profile(long uid,Profile p){
        if(p.goal()==null||p.goal().length()>200||p.interests()==null||p.interests().size()>12||p.interests().contains(null))throw bad();
        var tags=new LinkedHashSet<>(p.interests());
        if(tags.size()<3)throw bad();
        db.queryForObject("select id from sys_user where id=? for update",Long.class,uid);
        db.update("delete from user_interest where user_id=? and source='MANUAL'",uid);
        for(String name:tags){
            if(db.update("insert into user_interest(user_id,tag_id,interest_weight,source) select ?,id,1,'MANUAL' from resource_tag where name=?",uid,name)!=1)throw bad();
        }
        if(db.update("update user_profile set learning_goal=?,profile_revision=profile_revision+1 where user_id=?",p.goal(),uid)==0)
            db.update("insert into user_profile(user_id,learning_goal) values(?,?)",uid,p.goal());
    }
    @Transactional(readOnly=true)
    public Map<String,Object> get(SessionAuth.User u){
        var visible=new HashSet<>(catalog.visible());
        var off=catalog.items.keySet().stream().filter(x->!visible.contains(x)).toList();
        return Map.of("favorites",ids("select resource_id from resource_interaction where user_id=? and favorite=1",u.id()),
            "hidden",hidden(u.id()),"history",ids("select resource_id from user_behavior where user_id=? and behavior_type='VIEW' group by resource_id order by max(id) desc limit 50",u.id()),
            "tasks",taskIds(u.id(),false),"done",taskIds(u.id(),true),"unpublished",off,"weights",config().weights(),"profile",profile(u.id()));
    }
    static ResponseStatusException bad(){return new ResponseStatusException(HttpStatus.BAD_REQUEST,"无效的操作或参数");}
    record Action(String op,String id,String key){}
    @Transactional
    public void act(SessionAuth.User u,Action a){
        if(a.op()==null||a.id()==null||!catalog.items.containsKey(a.id())||a.key()==null||a.key().length()>80||a.key().isBlank())throw bad();
        long uid=u.id(),rid=Long.parseLong(a.id());
        db.queryForObject("select id from sys_user where id=? for update",Long.class,uid);
        var prior=db.queryForList("select resource_id,behavior_type from user_behavior where user_id=? and event_key=?",uid,a.key());
        if(!prior.isEmpty()){
            var e=prior.get(0);
            String type=e.get("behavior_type").toString().toLowerCase(Locale.ROOT);
            if(!e.get("resource_id").toString().equals(a.id())||!(type.equals(a.op())||type.equals("un"+a.op())||(a.op().equals("finish")&&type.equals("complete"))))
                throw new ResponseStatusException(HttpStatus.CONFLICT,"请求标识与原操作不匹配");
            return;
        }
        String action=a.op().toUpperCase(Locale.ROOT);
        if("publish".equals(a.op())){
            if(!u.role().equals("TEACHER")||db.update("update learning_resource set status=case when status=1 then 2 else 1 end, revision=revision+1 where id=? and uploader_id=? and deleted=0",rid,uid)!=1)
                throw new ResponseStatusException(HttpStatus.FORBIDDEN,"仅可维护自己的资源");
        }else{
            if(!"STUDENT".equals(u.role()))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"需要学习者权限");
            if(!catalog.visible().contains(a.id())&&!("task".equals(a.op())&&taskIds(uid,false).contains(a.id())))
                throw new ResponseStatusException(HttpStatus.NOT_FOUND,"资源已下架");
            switch(a.op()){
                case "view" -> {}
                case "favorite" -> {
                    if(db.update("update resource_interaction set favorite=1-favorite where user_id=? and resource_id=?",uid,rid)==0)
                        db.update("insert into resource_interaction(user_id,resource_id,favorite) values(?,?,1)",uid,rid);
                    if(db.queryForObject("select favorite from resource_interaction where user_id=? and resource_id=?",Integer.class,uid,rid)==0)action="UNFAVORITE";
                }
                case "hide" -> {
                    boolean was=hidden(uid).contains(a.id());
                    db.update("delete from user_feedback where user_id=? and resource_id=? and feedback_type='NOT_INTERESTED'",uid,rid);
                    if(!was)db.update("insert into user_feedback(user_id,resource_id,expire_time) values(?,?,?)",uid,rid,Timestamp.from(Instant.now().plus(Duration.ofDays(30))));
                    else action="UNHIDE";
                }
                case "task","finish" -> {
                    if(a.op().equals("finish")&&taskIds(uid,true).contains(a.id()))return;
                    updateTask(uid,rid,a.op().equals("finish"));
                    if(a.op().equals("finish"))action="COMPLETE";
                }
                default -> throw bad();
            }
        }
        db.update("insert into user_behavior(user_id,resource_id,behavior_type,event_key) values(?,?,?,?)",uid,rid,action,a.key());
    }
    private void updateTask(long uid,long rid,boolean finish){
        var plans=ids("select id from learning_plan where user_id=? and generation_key='workspace'",uid);
        if(plans.isEmpty()){
            if(finish)throw bad();
            db.update("insert into learning_plan(user_id,plan_name,start_date,end_date,generation_key) values(?,?,?,?,'workspace')",
                uid,"我的学习计划",LocalDate.now(),LocalDate.now().plusDays(299));
        }
        long pid=db.queryForObject("select id from learning_plan where user_id=? and generation_key='workspace'",Long.class,uid);
        if(finish){
            if(db.update("update learning_plan_item set status=2,finish_time=current_timestamp where plan_id=? and resource_id=? and status<>2",pid,rid)!=1)throw bad();
        }else if(db.update("delete from learning_plan_item where plan_id=? and resource_id=?",pid,rid)==0){
            var item=catalog.items.get(Long.toString(rid));
            db.update("insert into learning_plan_item(plan_id,item_name,resource_id,plan_date,expected_minutes) values(?,?,?,?,?)",
                pid,item.get("title").asText(),rid,LocalDate.now().plusDays(taskIds(uid,false).size()),item.get("duration").asInt());
        }
        int total=taskIds(uid,false).size(),done=taskIds(uid,true).size();
        db.update("update learning_plan set total_items=?,done_items=?,progress=? where id=?",total,done,total==0?0:100d*done/total,pid);
    }
}
