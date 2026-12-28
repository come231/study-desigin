package cn.zhijing;

import java.io.IOException;
import java.nio.file.Path;
import java.util.*;
import com.fasterxml.jackson.databind.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;
import org.springframework.stereotype.Component;

@Component
class Catalog {
    final Map<String,JsonNode> items = new LinkedHashMap<>();
    final Map<String,JsonNode> docs = new LinkedHashMap<>();
    final JdbcTemplate db;

    Catalog(JdbcTemplate db, ObjectMapper json, @Value("${study.data}") String path,
            @Value("${spring.datasource.url}") String url) throws IOException {
        this.db = db;
        for (JsonNode n: json.readTree(Path.of(path,"resources.json").toFile())) items.put(n.get("id").asText(),n);
        for (JsonNode n: json.readTree(Path.of(path,"knowledge.json").toFile())) docs.put(n.get("id").asText(),n);
        if(url.startsWith("jdbc:h2:mem:")) {
            new ResourceDatabasePopulator(new ClassPathResource("demo.sql")).execute(db.getDataSource());
            for(var e:items.entrySet()){
                var n=e.getValue();
                db.update("insert into learning_resource(id,title,description,category_id,resource_type,difficulty,duration,status,uploader_id) values(?,?,?,?,?,?,?,?,?)",
                    Long.valueOf(e.getKey()), n.get("title").asText(),n.get("description").asText(),
                    switch(n.get("category").asText()){case "Java" -> 2;case "前端" -> 4;case "数据库" -> 5;default -> 11;},
                    "EXERCISE",n.get("difficulty").asInt(),n.get("duration").asInt(),1,2);
            }
        }
    }
    List<String> visible(){
        return db.query("select id from learning_resource where status=1 and deleted=0 order by id",
            (r,i)->r.getString(1)).stream().filter(items::containsKey).toList();
    }
    Set<String> allowedDocs(){
        Set<String> result=new TreeSet<>();
        for(String id:visible()) result.add(items.get(id).get("documentId").asText());
        return result;
    }
}
