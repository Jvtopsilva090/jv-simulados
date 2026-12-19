package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import java.nio.file.Path;
import java.sql.DriverManager;
import static org.junit.jupiter.api.Assertions.*;

class BackupTest {
    @TempDir Path temp;

    @Test void rejectsForeignDatabaseWithoutChangingCurrentData() throws Exception {
        Database db = new Database(temp.resolve("source.db"));
        ExamService exams = new ExamService(db);
        exams.initialize();
        try (var c = db.connect(); var s = c.createStatement()) {
            s.execute("INSERT INTO settings(key,value) VALUES('quest_api_key_dpapi','test-only')");
            s.execute("INSERT INTO settings(key,value) VALUES('quest_exam_dpapi','test-draft')");
        }
        Path foreign = temp.resolve("foreign.db");
        try (var c = DriverManager.getConnection("jdbc:sqlite:" + foreign); var s = c.createStatement()) {
            s.execute("CREATE TABLE questions(id INTEGER PRIMARY KEY, subject TEXT, topic TEXT)");
            s.execute("CREATE TABLE exams(id INTEGER PRIMARY KEY)");
            s.execute("CREATE TABLE exam_items(id INTEGER PRIMARY KEY)");
            s.execute("CREATE TABLE settings(key TEXT PRIMARY KEY,value TEXT)");
            s.execute("PRAGMA user_version=6");
        }
        assertThrows(java.io.IOException.class, () -> db.restoreStudyBackup(foreign));
        try (var c = db.connect(); var s = c.createStatement();
             var r = s.executeQuery("SELECT count(*) FROM settings WHERE key='quest_api_key_dpapi'")) {
            assertTrue(r.next()); assertEquals(1, r.getInt(1));
        }
        assertFalse(exams.questions("Todas").isEmpty());
    }

    @Test void snapshotPreservesStudyAndExcludesCredential() throws Exception {
        Database db = new Database(temp.resolve("source.db"));
        ExamService exams = new ExamService(db);
        exams.initialize();
        var exam = exams.start(1, 15, "Todas", true);
        exams.finish(exam.id());
        try (var c = db.connect(); var s = c.createStatement()) {
            s.execute("INSERT INTO settings(key,value) VALUES('quest_api_key_dpapi','test-only')");
        }
        Path backup = temp.resolve("backup.db");
        db.backupWithoutCredentials(backup);
        db.restoreStudyBackup(backup);
        try (var c = DriverManager.getConnection("jdbc:sqlite:" + backup); var s = c.createStatement()) {
            try (var r = s.executeQuery("PRAGMA integrity_check")) {
                assertTrue(r.next()); assertEquals("ok", r.getString(1));
            }
            try (var r = s.executeQuery("SELECT count(*) FROM settings WHERE key IN ('quest_api_key_dpapi','quest_exam_dpapi')")) {
                assertTrue(r.next()); assertEquals(0, r.getInt(1));
            }
            try (var r = s.executeQuery("SELECT count(*) FROM exams WHERE status='FINISHED'")) {
                assertTrue(r.next()); assertEquals(1, r.getInt(1));
            }
        }
        try (var c = db.connect(); var s = c.createStatement();
             var r = s.executeQuery("SELECT count(*) FROM settings WHERE key='quest_api_key_dpapi'")) {
            assertTrue(r.next()); assertEquals(1, r.getInt(1));
        }
    }
}
