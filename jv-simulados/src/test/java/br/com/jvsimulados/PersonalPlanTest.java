package br.com.jvsimulados;
import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.service.StudyService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import java.nio.file.Path;
import java.time.*;
import static org.junit.jupiter.api.Assertions.*;
class PersonalPlanTest {
 @TempDir Path temp;
 @Test void newPlanAndLegacyRemainSeparate() throws Exception {
  Database db=new Database(temp.resolve("study.db")); new ExamService(db).initialize();
  StudyService s=new StudyService(db,Clock.fixed(Instant.parse("2026-12-24T12:00:00Z"),ZoneOffset.UTC));
  assertNull(s.getPersonal()); assertFalse(s.legacyPlan()); assertTrue(s.slots(0).isEmpty());
  String plan="{\"name\":\"TI\",\"start\":\"2026-12-21\",\"weeks\":3,\"minutes\":60,\"days\":[1,4],\"topics\":[{\"subject\":\"Redes\",\"topic\":\"TCP\"}]}";
  s.savePersonal(plan);
  assertEquals(3,((java.util.List<?>)s.overview().get("weeks")).size());
  assertEquals(2,s.slots(0).size()); var row=s.slots(0).getFirst();
  assertEquals("2026-12-21",row.get("date"));
  s.update((long)row.get("id"),"Redes","TCP",35);
  assertEquals(35,s.slots(0).getFirst().get("completedMinutes"));
  assertThrows(Exception.class,()->s.savePersonal(plan.replace("2026-12-21","2026-12-22")));
  s.setPlanMode("legacy"); assertNull(s.getPersonal());
  s.setPlanMode("personal"); assertEquals(35,s.slots(0).getFirst().get("completedMinutes"));
 }
}
