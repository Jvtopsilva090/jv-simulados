package br.com.jvsimulados.data;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.sql.Statement;

public final class Database {
    private final Path file;

    public Database(Path file) { this.file = file; }

    public Path latestRecoveryBackup() throws IOException {
        try (var entries = Files.list(file.toAbsolutePath().getParent())) {
            return entries.filter(p -> p.getFileName().toString().startsWith("before-restore-")
                    && p.getFileName().toString().endsWith(".db"))
                .max(java.util.Comparator.comparing(p -> p.toFile().lastModified())).orElse(null);
        }
    }

    public void backupWithoutCredentials(Path destination) throws SQLException, IOException {
        Path temporary = Files.createTempFile("jv-study-backup-", ".db");
        try {
            Files.delete(temporary);
            try (Connection c = connect(); var p = c.prepareStatement("VACUUM INTO ?")) {
                p.setString(1, temporary.toAbsolutePath().toString());
                p.execute();
            }
            try (Connection c = DriverManager.getConnection("jdbc:sqlite:" + temporary);
                 Statement s = c.createStatement()) {
                s.executeUpdate("DELETE FROM settings WHERE key IN ('quest_api_key_dpapi','quest_exam_dpapi','quest_history_dpapi','github_update_token_dpapi','beta_session_dpapi','beta_config_dpapi','quest_pending_dpapi')");
                s.executeUpdate("DELETE FROM settings WHERE key LIKE 'integration_%' OR key LIKE 'tutor_review_%'");
                s.execute("VACUUM");
            }
            Files.copy(temporary, destination);
        } finally {
            Files.deleteIfExists(temporary);
        }
    }

    public void restoreStudyBackup(Path source) throws SQLException, IOException {
        if (!Files.isRegularFile(source) || Files.size(source) > 50L * 1024 * 1024)
            throw new IOException("Backup inválido ou maior que 50 MB.");
        Path directory = Files.createTempDirectory(file.toAbsolutePath().getParent(), "jv-restore-");
        Path candidate = directory.resolve("candidate.db"), rollback = directory.resolve("previous.db");
        boolean keepRecovery = false;
        try {
            Files.copy(source, candidate);
            try (Connection c = DriverManager.getConnection("jdbc:sqlite:" + candidate);
                 Statement s = c.createStatement()) {
                try (var r = s.executeQuery("PRAGMA integrity_check")) {
                    if (!r.next() || !"ok".equals(r.getString(1))) throw new IOException("Backup danificado.");
                }
                try (var r = s.executeQuery("PRAGMA user_version")) {
                    if (!r.next() || r.getInt(1) < 6 || r.getInt(1) > 9) throw new IOException("Versão de backup incompatível.");
                }
                try (var r = s.executeQuery("SELECT count(*) FROM sqlite_master WHERE type='table' AND name IN ('questions','exams','exam_items','settings')")) {
                    if (!r.next() || r.getInt(1) != 4) throw new IOException("Banco de estudos inválido.");
                }
                try (var r = s.executeQuery("SELECT count(*) FROM pragma_table_info('questions') WHERE name IN ('subject_id','option_a','answer_index')")) {
                    if (!r.next() || r.getInt(1) != 3) throw new IOException("Esquema de backup incompatível.");
                }
                s.executeUpdate("DELETE FROM settings WHERE key IN ('quest_api_key_dpapi','quest_exam_dpapi','quest_history_dpapi','github_update_token_dpapi','beta_session_dpapi','beta_config_dpapi','quest_pending_dpapi')");
                s.executeUpdate("DELETE FROM settings WHERE key LIKE 'integration_%' OR key LIKE 'tutor_review_%'");
                try (Connection current = connect(); var read = current.prepareStatement(
                        "SELECT key,value FROM settings WHERE key LIKE 'integration_%' OR key LIKE 'tutor_review_%'"); var r = read.executeQuery();
                     var insert = c.prepareStatement("INSERT INTO settings(key,value) VALUES(?,?)")) {
                    while (r.next()) {
                        insert.setString(1,r.getString(1));insert.setString(2,r.getString(2));insert.executeUpdate();
                    }
                }
                // Preserve pending answers and the current device session when restoring a study backup.
                try (Connection current = connect(); var read = current.prepareStatement(
                        "SELECT key,value FROM settings WHERE key IN ('beta_session_dpapi','beta_config_dpapi','quest_pending_dpapi')");
                     var r = read.executeQuery(); var insert = c.prepareStatement("INSERT INTO settings(key,value) VALUES(?,?)")) {
                    while(r.next()) { insert.setString(1,r.getString(1));insert.setString(2,r.getString(2));insert.executeUpdate(); }
                }
                try (Connection current = connect(); var read = current.prepareStatement("SELECT value FROM settings WHERE key='quest_api_key_dpapi'"); var r = read.executeQuery()) {
                    if (r.next()) try (var insert = c.prepareStatement("INSERT INTO settings(key,value) VALUES('quest_api_key_dpapi',?)")) {
                        insert.setString(1, r.getString(1)); insert.executeUpdate();
                    }
                }
                try (Connection current = connect(); var read = current.prepareStatement("SELECT value FROM settings WHERE key='github_update_token_dpapi'"); var r = read.executeQuery()) {
                    if (r.next()) try (var insert = c.prepareStatement("INSERT INTO settings(key,value) VALUES('github_update_token_dpapi',?)")) {
                        insert.setString(1, r.getString(1)); insert.executeUpdate();
                    }
                }
            }
            try (Connection c = connect(); var p = c.prepareStatement("VACUUM INTO ?")) {
                p.setString(1, rollback.toString()); p.execute();
            }
            Files.copy(rollback, file.resolveSibling("before-restore-" + java.util.UUID.randomUUID() + ".db"));
            keepRecovery = true;
            try {
                Files.copy(candidate, file, java.nio.file.StandardCopyOption.REPLACE_EXISTING);
                migrate();
            } catch (Exception e) {
                Files.copy(rollback, file, java.nio.file.StandardCopyOption.REPLACE_EXISTING);
                keepRecovery = false;
                throw new IOException("Restauração falhou. Banco anterior recuperado.", e);
            }
            keepRecovery = false;
        } finally {
            if (!keepRecovery) {
                Files.deleteIfExists(candidate);
                Files.deleteIfExists(rollback);
                Files.deleteIfExists(directory);
            }
        }
    }

    public static Path defaultPath() {
        return Path.of(System.getenv().getOrDefault("LOCALAPPDATA", System.getProperty("user.home")),
                "JVSimulados", "jv-simulados.db");
    }

    public Connection connect() throws SQLException {
        try { Files.createDirectories(file.toAbsolutePath().getParent()); }
        catch (IOException e) { throw new SQLException("Não foi possível criar pasta de dados", e); }
        Connection c = DriverManager.getConnection("jdbc:sqlite:" + file.toAbsolutePath());
        try (Statement s = c.createStatement()) {
            s.execute("PRAGMA foreign_keys=ON");
            s.execute("PRAGMA busy_timeout=5000");
        }
        return c;
    }

    public void migrate() throws SQLException {
        try (Connection c = connect(); Statement s = c.createStatement()) {
            int version;
            try (var rs = s.executeQuery("PRAGMA user_version")) { version = rs.getInt(1); }
            if (version < 1) {
              c.setAutoCommit(false);
              try {
                s.execute("CREATE TABLE subjects (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE)");
                s.execute("CREATE TABLE questions (id INTEGER PRIMARY KEY, subject_id INTEGER NOT NULL REFERENCES subjects(id), topic TEXT NOT NULL, statement TEXT NOT NULL, option_a TEXT NOT NULL, option_b TEXT NOT NULL, option_c TEXT NOT NULL, option_d TEXT NOT NULL, answer_index INTEGER NOT NULL CHECK(answer_index BETWEEN 0 AND 3), source TEXT NOT NULL, source_ref TEXT UNIQUE, is_void INTEGER NOT NULL DEFAULT 0 CHECK(is_void IN (0,1)))");
                s.execute("CREATE INDEX idx_questions_subject ON questions(subject_id)");
                s.execute("CREATE TABLE exams (id INTEGER PRIMARY KEY, started_at TEXT NOT NULL, deadline TEXT NOT NULL, finished_at TEXT, status TEXT NOT NULL CHECK(status IN ('ACTIVE','FINISHED')), duration_minutes INTEGER NOT NULL CHECK(duration_minutes > 0))");
                s.execute("CREATE TABLE exam_items (exam_id INTEGER NOT NULL REFERENCES exams(id), position INTEGER NOT NULL, question_id INTEGER NOT NULL REFERENCES questions(id), answer_index INTEGER CHECK(answer_index BETWEEN 0 AND 3), marked INTEGER NOT NULL DEFAULT 0 CHECK(marked IN (0,1)), PRIMARY KEY(exam_id,position), UNIQUE(exam_id,question_id))");
                s.execute("CREATE INDEX idx_exam_items_question ON exam_items(question_id)");
                s.execute("CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)");
                s.execute("PRAGMA user_version=1");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
              version = 1;
            }
            if (version < 2) {
              c.setAutoCommit(false);
              try {
                s.execute("ALTER TABLE subjects ADD COLUMN knowledge_group TEXT NOT NULL DEFAULT 'SPECIFIC' CHECK(knowledge_group IN ('GENERAL','SPECIFIC'))");
                s.execute("UPDATE subjects SET knowledge_group='GENERAL' WHERE name IN ('Português','Matemática e Raciocínio Lógico','Legislação Institucional')");
                s.execute("ALTER TABLE questions ADD COLUMN commentary TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN commentary_source TEXT");
                s.execute("ALTER TABLE exam_items ADD COLUMN answer_snapshot INTEGER CHECK(answer_snapshot BETWEEN 0 AND 3)");
                s.execute("ALTER TABLE exam_items ADD COLUMN weight INTEGER NOT NULL DEFAULT 1 CHECK(weight IN (1,2))");
                s.execute("ALTER TABLE exam_items ADD COLUMN answered_at TEXT");
                s.execute("UPDATE exam_items SET answer_snapshot=(SELECT answer_index FROM questions WHERE questions.id=exam_items.question_id)");
                s.execute("UPDATE exam_items SET weight=CASE WHEN (SELECT knowledge_group FROM subjects WHERE subjects.id=(SELECT subject_id FROM questions WHERE questions.id=exam_items.question_id))='GENERAL' THEN 1 ELSE 2 END");
                s.execute("UPDATE exam_items SET answered_at=(SELECT finished_at FROM exams WHERE exams.id=exam_items.exam_id) WHERE answer_index IS NOT NULL AND answered_at IS NULL");
                s.execute("CREATE INDEX idx_exams_finished ON exams(status,finished_at)");
                s.execute("CREATE INDEX idx_items_answered_at ON exam_items(answered_at)");
                s.execute("PRAGMA user_version=2");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
              version = 2;
            }
            if (version < 3) {
              c.setAutoCommit(false);
              try {
                s.execute("UPDATE subjects SET knowledge_group='GENERAL' WHERE name IN ('Português','Matemática e Raciocínio Lógico','Legislação Institucional')");
                s.execute("UPDATE exam_items SET weight=1 WHERE question_id IN (SELECT q.id FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE s.knowledge_group='GENERAL')");
                s.execute("PRAGMA user_version=3");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
              version = 3;
            }
            if (version < 4) {
              c.setAutoCommit(false);
              try {
                s.execute("ALTER TABLE questions ADD COLUMN choices_json TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN correct_position INTEGER CHECK(correct_position BETWEEN 0 AND 9)");
                s.execute("ALTER TABLE questions ADD COLUMN source_kind TEXT NOT NULL DEFAULT 'DEMO' CHECK(source_kind IN ('DEMO','IMPORT','API','AUTHORIAL'))");
                s.execute("ALTER TABLE questions ADD COLUMN exam_year TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN exam_board TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN exam_agency TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN exam_role TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN difficulty INTEGER");
                s.execute("ALTER TABLE questions ADD COLUMN external_id TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN review_status TEXT NOT NULL DEFAULT 'VERIFIED' CHECK(review_status IN ('PENDING','VERIFIED','REJECTED'))");
                s.execute("ALTER TABLE questions ADD COLUMN provider_answer TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN raw_payload TEXT");
                s.execute("ALTER TABLE questions ADD COLUMN content_hash TEXT");
                s.execute("ALTER TABLE exam_items ADD COLUMN selected_position INTEGER CHECK(selected_position BETWEEN 0 AND 9)");
                s.execute("ALTER TABLE exam_items ADD COLUMN correct_position_snapshot INTEGER CHECK(correct_position_snapshot BETWEEN 0 AND 9)");
                s.execute("UPDATE exam_items SET selected_position=answer_index,correct_position_snapshot=answer_snapshot");
                s.execute("CREATE INDEX idx_questions_source_kind ON questions(source_kind)");
                s.execute("CREATE INDEX idx_questions_exam_board ON questions(exam_board,exam_year)");
                s.execute("CREATE UNIQUE INDEX idx_questions_content_hash ON questions(content_hash)");
                s.execute("PRAGMA user_version=4");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
              version = 4;
            }
            if (version < 5) {
              c.setAutoCommit(false);
              try {
                s.execute("CREATE TABLE study_slots (id INTEGER PRIMARY KEY, week_index INTEGER NOT NULL CHECK(week_index BETWEEN 0 AND 10), day_index INTEGER NOT NULL CHECK(day_index BETWEEN 1 AND 6), slot_index INTEGER NOT NULL CHECK(slot_index BETWEEN 1 AND 2), subject TEXT NOT NULL, topic TEXT NOT NULL, planned_minutes INTEGER NOT NULL DEFAULT 60 CHECK(planned_minutes > 0), completed_minutes INTEGER NOT NULL DEFAULT 0 CHECK(completed_minutes >= 0), UNIQUE(week_index,day_index,slot_index))");
                s.execute("CREATE INDEX idx_study_slots_week ON study_slots(week_index,day_index)");
                s.execute("ALTER TABLE exams ADD COLUMN mode TEXT NOT NULL DEFAULT 'NORMAL' CHECK(mode IN ('NORMAL','WEEKLY','REVIEW'))");
                s.execute("CREATE TABLE review_schedule (question_id INTEGER PRIMARY KEY REFERENCES questions(id), stage INTEGER NOT NULL CHECK(stage IN (0,1,7,30)), due_at TEXT, last_result TEXT NOT NULL CHECK(last_result IN ('WRONG','CORRECT')), updated_at TEXT NOT NULL)");
                s.execute("CREATE INDEX idx_review_due ON review_schedule(stage,due_at)");
                s.execute("CREATE TABLE essay_prompts (id INTEGER PRIMARY KEY, title TEXT NOT NULL, subject TEXT NOT NULL, statement TEXT NOT NULL, source TEXT NOT NULL)");
                s.execute("CREATE TABLE essay_attempts (id INTEGER PRIMARY KEY, prompt_id INTEGER NOT NULL REFERENCES essay_prompts(id), started_at TEXT NOT NULL, updated_at TEXT NOT NULL, deadline TEXT NOT NULL, finished_at TEXT, response_text TEXT NOT NULL DEFAULT '', technical_score INTEGER CHECK(technical_score BETWEEN 0 AND 5), argument_score INTEGER CHECK(argument_score BETWEEN 0 AND 5), organization_score INTEGER CHECK(organization_score BETWEEN 0 AND 5), clarity_score INTEGER CHECK(clarity_score BETWEEN 0 AND 5), self_notes TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'DRAFT' CHECK(status IN ('DRAFT','FINISHED')))" );
                s.execute("CREATE INDEX idx_essay_attempts_status ON essay_attempts(status,updated_at)");
                s.execute("PRAGMA user_version=5");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
            }
            if (version < 6) {
              c.setAutoCommit(false);
              try {
                s.execute("ALTER TABLE questions ADD COLUMN video_url TEXT NOT NULL DEFAULT ''");
                s.execute("PRAGMA user_version=6");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
            }
            if (version < 7) {
              c.setAutoCommit(false);
              try {
                s.execute("CREATE TABLE favorite_questions (question_id INTEGER PRIMARY KEY REFERENCES questions(id))");
                s.execute("PRAGMA user_version=7");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
            }
            if (version < 8) {
              c.setAutoCommit(false);
              try {
                s.execute("CREATE TABLE IF NOT EXISTS online_sessions (id INTEGER PRIMARY KEY, finished_at TEXT NOT NULL, used_seconds INTEGER NOT NULL CHECK(used_seconds>=0), correct_count INTEGER NOT NULL CHECK(correct_count>=0), question_count INTEGER NOT NULL CHECK(question_count>=correct_count))");
                s.execute("PRAGMA user_version=8");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
            }
            if (version < 9) {
              c.setAutoCommit(false);
              try {
                s.execute("CREATE TABLE review_schedule_new (question_id INTEGER PRIMARY KEY REFERENCES questions(id), stage INTEGER NOT NULL CHECK(stage IN (0,1,7,30)), due_at TEXT, last_result TEXT NOT NULL CHECK(last_result IN ('WRONG','CORRECT','MARKED')), updated_at TEXT NOT NULL)");
                s.execute("INSERT INTO review_schedule_new SELECT question_id,stage,due_at,last_result,updated_at FROM review_schedule");
                s.execute("DROP TABLE review_schedule");
                s.execute("ALTER TABLE review_schedule_new RENAME TO review_schedule");
                s.execute("CREATE INDEX idx_review_due ON review_schedule(stage,due_at)");
                s.execute("PRAGMA user_version=9");
                c.commit();
              } catch (SQLException e) { c.rollback(); throw e; }
            }
            c.setAutoCommit(true);
            s.execute("CREATE TABLE IF NOT EXISTS online_result_metrics(finished_at TEXT PRIMARY KEY, wrong_count INTEGER NOT NULL, blank_count INTEGER NOT NULL, subjects_json TEXT NOT NULL)");
            s.execute("CREATE TABLE IF NOT EXISTS mixed_used_questions(question_id INTEGER PRIMARY KEY REFERENCES questions(id))");
        }
    }
}
