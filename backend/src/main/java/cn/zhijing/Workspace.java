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
    static ResponseStatusException bad(){return new ResponseStatusException(HttpStatus.BAD_REQUEST,"无效的操作或参数");}
}
