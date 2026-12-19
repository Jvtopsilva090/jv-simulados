package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.ui.AppBridge;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;
import java.sql.Connection;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;

import static org.junit.jupiter.api.Assertions.*;

class ExamServiceTest {
    @TempDir Path temp;

    @Test void networksAndOperatingSystemsExcludeMathAndLogic() {
        assertTrue(ExamService.matchesSubject("Redes e Sistemas Operacionais","Redes de Computadores",""));
        assertTrue(ExamService.matchesSubject("Redes e Sistemas Operacionais","Sistemas Operacionais",""));
        assertFalse(ExamService.matchesSubject("Redes e Sistemas Operacionais","Matemática","Redes"));
        assertFalse(ExamService.matchesSubject("Redes e Sistemas Operacionais","Raciocínio Lógico",""));
        assertFalse(ExamService.matchesSubject("Redes","Redes e Sistemas Operacionais","Sistemas Operacionais"));
    }
    @Test void subjectGroupsMatchOnlyTheirExplicitMembers() {
        assertTrue(ExamService.matchesSubject("Português","Língua Portuguesa",""));
        assertTrue(ExamService.matchesSubject("Engenharia de Software","Desenvolvimento de Software",""));
        assertTrue(ExamService.matchesSubject("Matemática e Raciocínio Lógico","Raciocínio Lógico",""));
        assertTrue(ExamService.matchesSubject("Governança de TI ou Legislação de TI","Legislação de TI",""));
        for(String subject:java.util.List.of("Português","Banco de Dados","Engenharia de Software","Segurança da Informação"))
            assertFalse(ExamService.matchesSubject(subject,"Matemática",""));
    }

    @Test void mixedAnswersEnterReviewAndAreExcludedFromFreshPool() throws Exception {
        Database db=new Database(temp.resolve("mixed.db"));
        ExamService service=new ExamService(db);
        service.initialize();
        var q=service.mixedCandidates("Português",0,false,false,0,1).getFirst();
        service.recordMixedAnswers(java.util.Map.of(q.id(),java.util.Map.of("answer",(q.answerIndex()+1)%q.options().size(),"marked",false)));
        assertTrue(service.mixedCandidates("Português",0,false,false,0,30).stream().noneMatch(item->item.id()==q.id()));
        assertTrue(service.startReview(1,15).questions().stream().anyMatch(item->item.id()==q.id()));
    }

    @Test void demoExamPersistsAndRecoversWithoutExposingAnswer() throws Exception {
        Database db = new Database(temp.resolve("demo.db"));
        Clock start = Clock.fixed(Instant.parse("2026-11-01T12:00:00Z"), ZoneOffset.UTC);
        ExamService service = new ExamService(db, start);
        service.initialize();
        assertEquals(30, service.available("Todas"));
        assertEquals(5, service.available("Português"));
        var exam = service.start(10, 60, "Todas");
        assertEquals(10, exam.questions().size());
        long questionId = exam.questions().getFirst().id();
        service.save(exam.id(), questionId, 2, true);
        ExamService restored = new ExamService(db, Clock.fixed(start.instant().plusSeconds(90), ZoneOffset.UTC));
        var recovered = restored.activeExam().orElseThrow();
        assertEquals(2, recovered.answers().get(questionId));
        assertTrue(recovered.marked().contains(questionId));
        assertEquals(3510, restored.remainingSeconds(recovered));
        String visible = new AppBridge(restored).reload(exam.id());
        assertFalse(visible.contains("answerIndex"));
        restored.finish(exam.id());
        assertTrue(restored.activeExam().isEmpty());
        assertThrows(IllegalStateException.class, () -> restored.save(exam.id(), questionId, 1, false));
    }

    @Test void deadlineBlocksLateAnswers() throws Exception {
        Database db = new Database(temp.resolve("expiry.db"));
        ExamService service = new ExamService(db, Clock.fixed(Instant.parse("2026-11-01T12:00:00Z"), ZoneOffset.UTC));
        service.initialize();
        var exam = service.start(1, 15, "Todas");
        ExamService late = new ExamService(db, Clock.fixed(exam.deadline().plusSeconds(1), ZoneOffset.UTC));
        assertEquals(0, late.remainingSeconds(exam));
        assertThrows(IllegalStateException.class, () -> late.save(exam.id(), exam.questions().getFirst().id(), 0, false));
    }

    @Test void unansweredMarkedQuestionIsAvailableForImmediateReview() throws Exception {
        Database db = new Database(temp.resolve("marked.db"));
        Instant now = Instant.parse("2026-11-01T12:00:00Z");
        ExamService service = new ExamService(db, Clock.fixed(now, ZoneOffset.UTC));
        service.initialize();
        var exam = service.start(1, 15, "Todas");
        long questionId = exam.questions().getFirst().id();
        service.save(exam.id(), questionId, null, true);
        service.finish(exam.id());
        try (Connection c = db.connect(); var p = c.prepareStatement(
                "SELECT last_result,due_at,stage FROM review_schedule WHERE question_id=?")) {
            p.setLong(1, questionId);
            try (var rs = p.executeQuery()) {
                assertTrue(rs.next());
                assertEquals("MARKED", rs.getString(1));
                assertEquals(now, Instant.parse(rs.getString(2)));
                assertEquals(1, rs.getInt(3));
            }
        }
    }

    @Test void reviewedDemoAnswersHaveExplanations() throws Exception {
        Database db=new Database(temp.resolve("audit.db"));ExamService service=new ExamService(db);service.initialize();
        int[] reviewed={0,2,0,1,0,2,2,1,3,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
        try(Connection c=db.connect();var p=c.prepareStatement("SELECT source_ref,answer_index,commentary,commentary_source FROM questions WHERE source_ref LIKE 'demo-%' ORDER BY id");var rs=p.executeQuery()) {
            int index=0;while(rs.next()){
                assertEquals("demo-"+(index+1),rs.getString(1));
                assertEquals(reviewed[index],rs.getInt(2),"Gabarito da questão "+(index+1));
                assertFalse(rs.getString(3).isBlank());
                assertEquals("Explicação autoral revisada",rs.getString(4));index++;
            }
            assertEquals(30,index);
        }
    }
    @Test void difficultyAndProportionalDistributionUseEligiblePool() throws Exception {
        Database db=new Database(temp.resolve("distribution.db"));ExamService service=new ExamService(db);service.initialize();
        try(Connection c=db.connect();var p=c.prepareStatement("UPDATE questions SET difficulty=2 WHERE id<=6")){p.executeUpdate();}
        assertEquals(6,service.availabilityConfigured("Todas",2).get("total"));
        assertEquals(0,service.availabilityConfigured("Todas",3).get("total"));
        var exam=service.startConfigured(4,15,"Todas",false,2,true);
        assertEquals(3,exam.questions().stream().filter(q->q.subject().equals("Português")).count());
        assertEquals(1,exam.questions().stream().filter(q->q.subject().equals("Matemática e Raciocínio Lógico")).count());
        service.finish(exam.id());
        assertEquals(2L,service.availabilityConfigured("Todas",2).get("new"));
    }
}
