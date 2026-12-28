package cn.zhijing;

import java.time.*;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

@Component
class SessionAuth {
    record User(long id,String role,String nickname,int version,Instant until){}
    private final JdbcTemplate db;
    private final BCryptPasswordEncoder encoder=new BCryptPasswordEncoder();
    private final Map<String,User> sessions=new ConcurrentHashMap<>();
    private final Workspace work;
    SessionAuth(JdbcTemplate db,Workspace work){this.db=db;this.work=work;}
    synchronized Map<String,Object> login(String name,String password){
        var found=db.queryForList("""
            select u.*,r.role_code from sys_user u join sys_user_role ur on u.id=ur.user_id
            join sys_role r on r.id=ur.role_id where username=? and u.status=1 and deleted=0
            order by r.id desc limit 1""",name);
        var invalid=new ResponseStatusException(HttpStatus.UNAUTHORIZED,"账号或密码不正确");
        if(found.isEmpty())throw invalid;
        var row=found.get(0);
        long id=((Number)row.get("id")).longValue();
        var until=db.queryForObject("select locked_until from sys_user where id=?",java.sql.Timestamp.class,id);
        if(until!=null&&until.toInstant().isAfter(Instant.now()))
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,"请在锁定期结束后再试");
        if(!encoder.matches(password,(String)row.get("password"))){
            int n=until!=null?1:((Number)row.get("login_fail_count")).intValue()+1;
            db.update("update sys_user set login_fail_count=?,locked_until=? where id=?",n,
                n>=5?java.sql.Timestamp.from(Instant.now().plusSeconds(900)):null,id);
            if(n>=5)throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,"已锁定 15 分钟");
            throw invalid;
        }
        db.update("update sys_user set login_fail_count=0, locked_until=null,last_login_time=current_timestamp where id=?",id);
        String key=UUID.randomUUID().toString();
        var user=new User(id,row.get("role_code").toString(),row.get("nickname").toString(),((Number)row.get("session_version")).intValue(),Instant.now().plusSeconds(7200));
        sessions.entrySet().removeIf(e->!e.getValue().until().isAfter(Instant.now()));
        sessions.put("Bearer "+key,user);
        return Map.of("token",key,"nickname",user.nickname(),"role",user.role(),"expiresIn",7200);
    }

    User require(String key,String role){
        User u=sessions.get(key);
        if(u==null||!u.until().isAfter(Instant.now())||db.queryForObject("""
            select count(*) from sys_user u join sys_user_role ur on u.id=ur.user_id join sys_role r on ur.role_id=r.id
            where u.id=? and u.status=1 and u.deleted=0 and u.session_version=? and r.role_code=?""",
            Integer.class,u.id(),u.version(),u.role())==0)
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED,"请重新登录");
        if(role!=null&&!u.role().equals(role))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"权限不足");
        return u;
    }
    void logout(String key){sessions.remove(key);}
}
