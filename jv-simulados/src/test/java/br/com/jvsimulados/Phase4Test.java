package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.EssayService;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.service.ReviewService;
import br.com.jvsimulados.service.StudyService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;
import java.sql.Connection;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;

import static org.junit.jupiter.api.Assertions.*;

class Phase4Test {
    @TempDir Path temp;
    private static Clock at(String instant){return Clock.fixed(Instant.parse(instant),ZoneOffset.UTC);}

    @Test void calendarHasElevenWeeksAndWeeklyExamUsesExactTopics() throws Exception {
        Database db=new Database(temp.resolve("plan.db"));
        Clock clock=at("2026-11-02T12:00:00Z");ExamService exams=new ExamService(db,clock);exams.initialize();
        StudyService study=new StudyService(db,clock);
        try(var c=db.connect();var s=c.createStatement()){s.executeUpdate("UPDATE settings SET value='1' WHERE key='legacy_plan_enabled_v1'");}
        assertEquals(11,((java.util.List<?>)study.overview().get("weeks")).size());
        assertEquals(12,study.slots(0).size());
        assertEquals(8,study.weeklyQuestionIds(0).size());
        assertThrows(IllegalArgumentException.class,()->exams.startWeekly(9,15,0,false));
        var weekly=exams.startWeekly(8,15,0,false);
        assertEquals(8,weekly.questions().size());
        long slot=(long)study.slots(0).getFirst().get("id");
        study.update(slot,"Português","Crase",35);
        assertEquals("Crase",study.slots(0).getFirst().get("topic"));
        assertEquals(35,study.slots(0).getFirst().get("completedMinutes"));
        new StudyService(db,clock).seed();
        assertEquals("Crase",study.slots(0).getFirst().get("topic"));
    }

    @Test void wrongAnswerMovesThroughOneSevenThirtyDayReview() throws Exception {
        Database db=new Database(temp.resolve("review.db"));
        ExamService first=new ExamService(db,at("2026-11-02T12:00:00Z"));first.initialize();
        var exam=first.start(1,15,"Todas");var q=exam.questions().getFirst();
        first.save(exam.id(),q.id(),(q.answerIndex()+1)%q.options().size(),false);first.finish(exam.id());
        assertEquals(1,new ReviewService(db,at("2026-11-03T12:00:00Z")).summary().get("dueCount"));
        assertThrows(IllegalArgumentException.class,()->first.start(30,60,"Todas"));
        int[] expected={7,30,0};String[] dates={"2026-11-03T12:00:00Z","2026-11-10T12:00:00Z","2026-12-10T12:00:00Z"};
        for(int i=0;i<3;i++){
            ExamService review=new ExamService(db,at(dates[i]));var attempt=review.startReview(1,15);
            review.save(attempt.id(),q.id(),q.answerIndex(),false);review.finish(attempt.id());
            try(Connection c=db.connect();var p=c.prepareStatement("SELECT stage FROM review_schedule WHERE question_id=?")){
                p.setLong(1,q.id());try(var rs=p.executeQuery()){assertTrue(rs.next());assertEquals(expected[i],rs.getInt(1));}
            }
        }
        assertEquals(0,new ReviewService(db,at("2026-12-10T12:00:00Z")).summary().get("active"));
    }

    @Test void markedCorrectQuestionIsAvailableAndLegacyMarkerIsRecovered() throws Exception {
        Database db=new Database(temp.resolve("marked.db"));
        Clock clock=at("2026-11-06T12:00:00Z");
        ExamService exams=new ExamService(db,clock);exams.initialize();
        var exam=exams.start(1,15,"Engenharia de Software",true);
        var question=exam.questions().getFirst();
        assertEquals("Engenharia de Software",question.subject());
        exams.save(exam.id(),question.id(),question.answerIndex(),true);
        exams.finish(exam.id());
        ReviewService reviews=new ReviewService(db,clock);
        assertEquals(1,reviews.summary().get("active"));
        assertEquals(1,reviews.summary().get("dueCount"));
        assertEquals(1,((java.util.List<?>)reviews.summary().get("all")).size());
        try(Connection c=db.connect();var p=c.prepareStatement("DELETE FROM review_schedule WHERE question_id=?")){
            p.setLong(1,question.id());p.executeUpdate();
        }
        reviews.seedLegacy();
        assertEquals(1,reviews.summary().get("active"));
    }

    @Test void reviewExamPrioritizesDueQuestions() throws Exception {
        Database db=new Database(temp.resolve("priority.db"));
        Clock clock=at("2026-11-10T12:00:00Z");ExamService exams=new ExamService(db,clock);exams.initialize();
        var questions=exams.questions("Todas");long due=questions.getFirst().id(),later=questions.get(1).id();
        try(Connection c=db.connect();var p=c.prepareStatement("INSERT INTO review_schedule(question_id,stage,due_at,last_result,updated_at) VALUES(?,1,?,'WRONG',?)")){
            p.setLong(1,later);p.setString(2,"2026-11-20T12:00:00Z");p.setString(3,"2026-11-09T12:00:00Z");p.addBatch();
            p.setLong(1,due);p.setString(2,"2026-11-09T12:00:00Z");p.setString(3,"2026-11-08T12:00:00Z");p.addBatch();p.executeBatch();
        }
        assertEquals(due,exams.startReview(1,15).questions().getFirst().id());
    }

    @Test void essayDraftSurvivesRestartAndSelfAssessmentIsNotOfficial() throws Exception {
        Database db=new Database(temp.resolve("essay.db"));new ExamService(db,at("2026-11-02T12:00:00Z")).initialize();
        EssayService essays=new EssayService(db,at("2026-11-02T12:00:00Z"));
        essays.configureRubric(3,2,1,1);
        assertEquals(3,new EssayService(db).rubric().get("technical"));
        long id=essays.start(1,45);essays.save(id,"Primeira versão da resposta.");
        EssayService reopened=new EssayService(db,at("2026-11-02T12:10:00Z"));
        assertEquals("Primeira versão da resposta.",reopened.attempt(id).get("response"));
        reopened.finish(id,"Versão final da resposta.");
        assertThrows(IllegalStateException.class,()->reopened.save(id,"Alteração tardia"));
        reopened.assess(id,4,3,5,4,"Revisar exemplos.");
        assertTrue(reopened.exportText(id).contains("Versão final da resposta."));
        assertEquals("FINISHED",reopened.attempt(id).get("status"));
    }
}
