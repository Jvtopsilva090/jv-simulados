package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.domain.ExamResult;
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

class CorrectionTest {
    @TempDir Path temp;
    private static final Instant START = Instant.parse("2026-11-01T12:00:00Z");
    private static Clock at(Instant instant) { return Clock.fixed(instant, ZoneOffset.UTC); }

    @Test void correctsAllOutcomesWithSnapshotAndWeights() throws Exception {
        Database db = new Database(temp.resolve("correction.db"));
        ExamService service = new ExamService(db, at(START)); service.initialize();
        var exam = service.start(30, 60, "Todas");
        var general = exam.questions().stream().filter(q -> q.subject().equals("Português")).toList();
        var specific = exam.questions().stream().filter(q -> q.subject().equals("Banco de Dados")).toList();
        assertEquals(5, general.size()); assertEquals(5, specific.size());
        service.save(exam.id(), general.get(0).id(), general.get(0).answerIndex(), false);
        service.save(exam.id(), specific.get(0).id(), specific.get(0).answerIndex(), false);
        service.save(exam.id(), general.get(1).id(), (general.get(1).answerIndex() + 1) % 4, false);
        assertFalse(new AppBridge(service).result(exam.id()).contains("correctIndex"));

        try (Connection c = db.connect(); var p = c.prepareStatement("UPDATE questions SET answer_index=? WHERE id=?")) {
            p.setInt(1, (general.get(0).answerIndex() + 1) % 4); p.setLong(2, general.get(0).id()); p.executeUpdate();
        }
        ExamService later = new ExamService(db, at(START.plusSeconds(600)));
        later.finish(exam.id());
        ExamResult result = later.result(exam.id());
        assertEquals(2, result.correct()); assertEquals(1, result.wrong()); assertEquals(27, result.blank());
        assertEquals(0, result.voided()); assertEquals(6.7, result.percent());
        assertEquals(6.0, result.weightedPercent());
        assertEquals(600, result.usedSeconds());
        assertEquals("CORRECT", result.questions().stream().filter(q -> q.question().id() == general.get(0).id()).findFirst().orElseThrow().status());
        assertEquals(1, result.subjects().stream().filter(s -> s.subject().equals("Português")).findFirst().orElseThrow().weight());
        assertEquals(2, result.subjects().stream().filter(s -> s.subject().equals("Banco de Dados")).findFirst().orElseThrow().weight());
        assertTrue(new AppBridge(later).result(exam.id()).contains("correctIndex"));
        assertEquals(1, later.history().size());
        assertEquals(3, later.stats().get("todayAnswers"));
        assertEquals(3, later.stats().get("weekAnswers"));
    }

    @Test void voidedQuestionIsExcludedAndExpiredExamUsesDeadline() throws Exception {
        Database db = new Database(temp.resolve("void.db"));
        ExamService service = new ExamService(db, at(START)); service.initialize();
        var exam = service.start(2, 15, "Português");
        service.save(exam.id(), exam.questions().getFirst().id(), exam.questions().getFirst().answerIndex(), false);
        try (Connection c = db.connect(); var p = c.prepareStatement("UPDATE questions SET is_void=1 WHERE id=?")) {
            p.setLong(1, exam.questions().getFirst().id()); p.executeUpdate();
        }
        ExamService later = new ExamService(db, at(exam.deadline().plusSeconds(3600)));
        assertTrue(later.activeExam().isEmpty());
        ExamResult result = later.result(exam.id());
        assertEquals(1, result.voided()); assertEquals(0, result.correct());
        assertEquals(1, result.blank()); assertEquals(0.0, result.percent());
        assertEquals(900, result.usedSeconds());
        assertThrows(IllegalStateException.class, () -> later.save(exam.id(), exam.questions().getLast().id(), 1, false));
    }
}
