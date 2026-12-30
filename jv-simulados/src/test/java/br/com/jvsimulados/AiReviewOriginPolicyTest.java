package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.AiReviewOriginPolicy;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import java.nio.file.Path;
import static org.junit.jupiter.api.Assertions.*;

class AiReviewOriginPolicyTest {
    @TempDir Path temp;
    @Test void onlyExplicitAuthorialRowsCanBeResolved() throws Exception {
        var db=new Database(temp.resolve("origins.db")); db.migrate();
        long id=1;
        try(var c=db.connect();var s=c.createStatement()) {
            s.executeUpdate("INSERT INTO subjects(id,name) VALUES(1,'TI')");
            s.executeUpdate("INSERT INTO questions(id,subject_id,topic,statement,option_a,option_b,option_c,option_d,answer_index,source,source_ref,choices_json,correct_position) VALUES(1,1,'Redes','Questão sintética','A','B','C','D',0,'Teste','test:1','[\"A\",\"B\",\"C\",\"D\"]',0)");
        }
        var selected=new ObjectMapper().getNodeFactory().numberNode(0);
        for(String kind:new String[]{"API","IMPORT","DEMO","AUTHORIAL"}) {
            try(var c=db.connect();var p=c.prepareStatement("UPDATE questions SET source_kind=?,source_ref=? WHERE id=?")) {
                p.setString(1,kind);p.setString(2,"external:test");p.setLong(3,id);p.executeUpdate();
            }
            assertThrows(IllegalArgumentException.class,()->AiReviewOriginPolicy.resolve(db,id,selected));
        }
        try(var c=db.connect();var p=c.prepareStatement("UPDATE questions SET source_ref='authorial:test' WHERE id=?")) {
            p.setLong(1,id);p.executeUpdate();
        }
        assertNotNull(AiReviewOriginPolicy.resolve(db,id,selected).get("statement"));
        try(var c=db.connect();var p=c.prepareStatement("UPDATE questions SET source_kind='API' WHERE id=?")) {
            p.setLong(1,id);p.executeUpdate();
        }
        assertThrows(IllegalArgumentException.class,()->AiReviewOriginPolicy.resolve(db,id,selected));
    }
}
