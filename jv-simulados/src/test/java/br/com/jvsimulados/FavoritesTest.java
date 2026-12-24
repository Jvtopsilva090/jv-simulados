package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.ui.AppBridge;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;

import static org.junit.jupiter.api.Assertions.*;

class FavoritesTest {
    @TempDir Path temp;

    @Test void migrationPreservesHistoryAndFavoritesPersist() throws Exception {
        Database db = new Database(temp.resolve("personal.db"));
        ExamService exams = new ExamService(db);
        exams.initialize();
        var exam = exams.start(1, 15, "Todas", true);
        exams.finish(exam.id());
        long questionId = exam.questions().getFirst().id();
        try (var c = db.connect(); var s = c.createStatement()) {
            s.execute("DROP TABLE favorite_questions");
            s.execute("PRAGMA user_version=6");
            s.execute("INSERT INTO settings(key,value) VALUES('test_private_setting','preserved')");
        }
        db.migrate();
        var bridge = new AppBridge(exams, db, null, null);
        assertTrue(bridge.questCursor("matéria A").contains("\"data\":\"\""));
        assertTrue(bridge.saveQuestCursor("matéria A","cursor-20").contains("\"ok\":true"));
        assertTrue(bridge.questCursor("matéria A").contains("cursor-20"));
        assertFalse(bridge.questCursor("matéria B").contains("cursor-20"));
        bridge.saveQuestCursor("matéria A","");
        assertFalse(bridge.questCursor("matéria A").contains("cursor-20"));
        assertTrue(bridge.examDate().contains("\"data\":\"\""));
        assertTrue(bridge.setExamDate("2027-04-11").contains("\"ok\":true"));
        assertTrue(bridge.examDate().contains("2027-04-11"));
        assertTrue(bridge.setExamDate("1999-01-01").contains("\"ok\":false"));
        assertTrue(bridge.examDate().contains("2027-04-11"));
        assertTrue(bridge.dailyGoal().contains("\"minutes\":60"));
        assertTrue(bridge.setDailyGoal(90).contains("\"minutes\":90"));
        assertTrue(bridge.dailyGoal().contains("\"minutes\":90"));
        assertTrue(bridge.setDailyGoal(500).contains("\"ok\":false"));
        assertTrue(bridge.recordOnlineSummary(125,3,5).contains("\"saved\":true"));
        assertTrue(((Number)exams.stats().get("studySeconds")).longValue()>=125);
        assertTrue(new com.fasterxml.jackson.databind.ObjectMapper().readTree(bridge.dailyGoal()).path("data").path("todaySeconds").asLong()>=125);
        assertTrue(bridge.toggleFavorite(questionId).contains("\"favorite\":true"));
        assertTrue(bridge.favoriteIds().contains(Long.toString(questionId)));
        db.migrate();
        assertTrue(bridge.favoriteIds().contains(Long.toString(questionId)));
        assertEquals(1, exams.history().size());
        try (var c = db.connect(); var p = c.prepareStatement("SELECT value FROM settings WHERE key='test_private_setting'"); var rs = p.executeQuery()) {
            assertTrue(rs.next());
            assertEquals("preserved", rs.getString(1));
        }
        assertTrue(bridge.toggleFavorite(questionId).contains("\"favorite\":false"));
        assertFalse(bridge.favoriteIds().contains(Long.toString(questionId)));
    }
}
