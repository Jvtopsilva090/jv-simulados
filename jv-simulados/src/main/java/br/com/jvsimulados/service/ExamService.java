package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.domain.Exam;
import br.com.jvsimulados.domain.ExamResult;
import br.com.jvsimulados.domain.Question;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.sql.*;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.TemporalAdjusters;
import java.util.*;

public final class ExamService {
    private final Database db;
    private final Clock clock;
    private static final ObjectMapper JSON = new ObjectMapper();

    public ExamService(Database db) { this(db, Clock.systemUTC()); }
    public ExamService(Database db, Clock clock) { this.db = db; this.clock = clock; }

    public void initialize() throws Exception {
        db.migrate();
        new StudyService(db,clock).seed();
        new ReviewService(db,clock).seedLegacy();
        new EssayService(db,clock).seed();
        boolean hasQuestions;
        try (Connection c = db.connect(); Statement s = c.createStatement();
             ResultSet rs = s.executeQuery("SELECT COUNT(*) FROM questions")) {
            hasQuestions = rs.next() && rs.getInt(1) > 0;
        }
        if (hasQuestions) { loadDemoExplanations(); return; }
        try (var input = ExamService.class.getResourceAsStream("/demo-questions.txt")) {
            if (input == null) throw new IllegalStateException("Questões demonstrativas ausentes");
            try (Connection c = db.connect(); BufferedReader reader = new BufferedReader(new InputStreamReader(input, StandardCharsets.UTF_8))) {
                c.setAutoCommit(false);
                try (PreparedStatement subject = c.prepareStatement("INSERT OR IGNORE INTO subjects(name,knowledge_group) VALUES(?,?)");
                     PreparedStatement insert = c.prepareStatement("INSERT INTO questions(subject_id,topic,statement,option_a,option_b,option_c,option_d,answer_index,source,source_ref) VALUES((SELECT id FROM subjects WHERE name=?),?,?,?,?,?,?,?,?,?)")) {
                    String line; int number = 0;
                    while ((line = reader.readLine()) != null) {
                        if (line.isBlank() || line.startsWith("#")) continue;
                        String[] p = line.split("\\|", -1);
                        if (p.length != 8) throw new IllegalStateException("Questão demo inválida: " + (number + 1));
                        subject.setString(1, p[0]);
                        subject.setString(2, p[0].equals("Português") || p[0].equals("Matemática e Raciocínio Lógico") ? "GENERAL" : "SPECIFIC");
                        subject.executeUpdate();
                        insert.setString(1, p[0]);
                        for (int i = 1; i <= 6; i++) insert.setString(i + 1, p[i]);
                        insert.setInt(8, Integer.parseInt(p[7]));
                        insert.setString(9, "Autoral demonstrativa");
                        insert.setString(10, "demo-" + ++number);
                        insert.executeUpdate();
                    }
                    c.commit();
                } catch (Exception e) { c.rollback(); throw e; }
            }
        }
        loadDemoExplanations();
    }

    private void loadDemoExplanations() throws Exception {
        try (var input=ExamService.class.getResourceAsStream("/demo-explanations.txt")) {
            if(input==null)throw new IllegalStateException("Explicações demonstrativas ausentes");
            try(Connection c=db.connect();BufferedReader reader=new BufferedReader(new InputStreamReader(input,StandardCharsets.UTF_8));
                PreparedStatement update=c.prepareStatement("UPDATE questions SET commentary=?,commentary_source='Explicação autoral revisada' WHERE source_ref=? AND commentary IS NULL")) {
                String line;
                while((line=reader.readLine())!=null) {
                    if(line.isBlank()||line.startsWith("#"))continue;
                    String[] parts=line.split("\\|",2);if(parts.length!=2)throw new IllegalStateException("Explicação inválida");
                    update.setString(1,parts[1]);update.setString(2,parts[0]);update.addBatch();
                }
                update.executeBatch();
            }
        }
    }

    public List<String> subjects() throws SQLException {
        List<String> out = new ArrayList<>();
        try (Connection c = db.connect(); Statement s = c.createStatement();
             ResultSet rs = s.executeQuery("SELECT name FROM subjects ORDER BY name")) {
            while (rs.next()) out.add(rs.getString(1));
        }
        return out;
    }

    public int available(String subject) throws SQLException {
        String sql = "SELECT COUNT(*) FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.is_void=0 AND q.review_status='VERIFIED' AND q.source_kind<>'API' AND (?='Todas' OR s.name=?)";
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement(sql)) {
            p.setString(1, subject); p.setString(2, subject);
            try (ResultSet rs = p.executeQuery()) { return rs.getInt(1); }
        }
    }

    public List<Question> questions(String subject) throws SQLException {
        List<Question> out = new ArrayList<>();
        String sql = "SELECT q.id,s.name,q.topic,q.statement,q.option_a,q.option_b,q.option_c,q.option_d,q.answer_index,q.source,q.choices_json,q.correct_position FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.is_void=0 AND q.review_status='VERIFIED' AND q.source_kind<>'API' AND (?='Todas' OR s.name=?) ORDER BY q.id";
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement(sql)) {
            p.setString(1, subject); p.setString(2, subject);
            try (ResultSet rs = p.executeQuery()) { while (rs.next()) out.add(question(rs)); }
        }
        return out;
    }

    public Optional<Exam> activeExam() throws SQLException {
        long id; Instant deadline;
        try (Connection c = db.connect(); Statement s = c.createStatement();
             ResultSet rs = s.executeQuery("SELECT id,deadline FROM exams WHERE status='ACTIVE' ORDER BY id DESC LIMIT 1")) {
            if (!rs.next()) return Optional.empty();
            id = rs.getLong(1); deadline = Instant.parse(rs.getString(2));
        }
        if (!deadline.isAfter(clock.instant())) { finish(id); return Optional.empty(); }
        return Optional.of(load(id));
    }

    public Map<String,Object> availability(String subject) throws SQLException {
        return availabilityConfigured(subject,0);
    }
    public Map<String,Object> availabilityConfigured(String subject,int difficulty) throws SQLException {
        List<Question> pool=filteredQuestions(subject,difficulty);Set<Long> used=attemptedIds();
        return Map.of("total",pool.size(),"new",pool.stream().filter(q->!used.contains(q.id())).count());
    }
    private List<Question> filteredQuestions(String subject,int difficulty) throws SQLException {
        if(difficulty<0||difficulty>5)throw new IllegalArgumentException("Dificuldade deve estar entre 1 e 5");
        List<Question> pool=questions("Todas");
        pool.removeIf(q->!matchesSubject(subject,q.subject(),q.topic()));
        if(difficulty==0)return pool;
        Set<Long> ids=new HashSet<>();
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("SELECT id FROM questions WHERE difficulty=?")){
            p.setInt(1,difficulty);try(ResultSet rs=p.executeQuery()){while(rs.next())ids.add(rs.getLong(1));}
        }
        pool.removeIf(q->!ids.contains(q.id()));return pool;
    }
    public static String normalizeSubject(String value) {
        return java.text.Normalizer.normalize(value==null?"":value,java.text.Normalizer.Form.NFD)
            .replaceAll("\\p{M}","").toLowerCase(Locale.ROOT).replaceAll("\\s+"," ").trim();
    }
    public static boolean matchesSubject(String selected,String actual,String topic) {
        String name=normalizeSubject(selected),found=normalizeSubject(actual),detail=normalizeSubject(topic);
        if(name.equals("todas")||name.equals(found))return true;
        if(name.equals("redes e sistemas operacionais"))
            return found.equals("redes de computadores")||found.equals("redes")||found.equals("sistemas operacionais");
        if(name.equals("redes")||name.equals("redes de computadores"))
            return found.equals("redes")||found.equals("redes de computadores")||
                (found.equals("redes e sistemas operacionais")&&detail.contains("redes"));
        if(name.equals("sistemas operacionais")&&found.equals("redes e sistemas operacionais"))
            return detail.contains("sistemas operacionais");
        if(name.equals("matematica e raciocinio logico"))
            return found.equals("matematica")||found.equals("raciocinio logico");
        if(name.equals("portugues"))return found.equals("lingua portuguesa");
        if(name.equals("desenvolvimento de sistemas")||name.equals("engenharia de software"))
            return found.equals("desenvolvimento de software");
        if(name.equals("inteligencia artificial e sistemas agentivos"))return found.equals("inteligencia artificial");
        if(name.equals("governanca de ti ou legislacao de ti"))
            return found.equals("governanca de ti")||found.equals("legislacao de ti");
        return false;
    }
    private Set<Long> attemptedIds() throws SQLException {
        Set<Long> ids=new HashSet<>();
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery("SELECT DISTINCT i.question_id FROM exam_items i JOIN exams e ON e.id=i.exam_id WHERE e.status='FINISHED' UNION SELECT question_id FROM mixed_used_questions")) {
            while(rs.next())ids.add(rs.getLong(1));
        }
        return ids;
    }
    public List<Question> mixedCandidates(String subject,int week,boolean weekly,boolean repeat,int difficulty,int count) throws SQLException {
        List<Question> pool=filteredQuestions(weekly?"Todas":subject,difficulty);
        if(weekly){Set<Long> ids=new StudyService(db,clock).weeklyQuestionIds(week);pool.removeIf(q->!ids.contains(q.id()));}
        if(!repeat){Set<Long> used=attemptedIds();pool.removeIf(q->used.contains(q.id()));}
        Collections.shuffle(pool);
        return new ArrayList<>(pool.subList(0,Math.min(Math.max(count,0),pool.size())));
    }
    public void recordMixedAnswers(Map<Long,Map<String,Object>> answers) throws SQLException {
        try(Connection c=db.connect()){
            c.setAutoCommit(false);
            try(PreparedStatement read=c.prepareStatement("SELECT COALESCE(correct_position,answer_index) FROM questions WHERE id=? AND review_status='VERIFIED' AND is_void=0");
                PreparedStatement used=c.prepareStatement("INSERT OR IGNORE INTO mixed_used_questions(question_id) VALUES(?)");
                PreparedStatement review=c.prepareStatement("INSERT INTO review_schedule(question_id,stage,due_at,last_result,updated_at) VALUES(?,1,?,?,?) ON CONFLICT(question_id) DO UPDATE SET stage=excluded.stage,due_at=excluded.due_at,last_result=excluded.last_result,updated_at=excluded.updated_at")){
                var now=clock.instant();
                for(var entry:answers.entrySet()){
                    long id=entry.getKey();read.setLong(1,id);int correct;
                    try(ResultSet rs=read.executeQuery()){if(!rs.next())continue;correct=rs.getInt(1);}
                    var value=entry.getValue();Object selected=value.get("answer");
                    boolean wrong=selected instanceof Number n && n.intValue()!=correct;
                    boolean marked=Boolean.TRUE.equals(value.get("marked"));
                    used.setLong(1,id);used.executeUpdate();
                    if(wrong||marked){
                        review.setLong(1,id);review.setString(2,(wrong?now.plus(Duration.ofDays(1)):now).toString());
                        review.setString(3,wrong?"WRONG":"MARKED");review.setString(4,now.toString());review.executeUpdate();
                    }
                }
                c.commit();
            }catch(Exception e){c.rollback();throw e;}
        }
    }
    public Exam start(int count, int minutes, String subject) throws SQLException { return start(count,minutes,subject,false); }
    public Exam start(int count,int minutes,String subject,boolean repeat) throws SQLException {
        return startConfigured(count,minutes,subject,repeat,0,false);
    }
    public Exam startConfigured(int count,int minutes,String subject,boolean repeat,int difficulty,boolean proportional) throws SQLException {
        List<Question> pool=filteredQuestions(subject,difficulty);
        if(!repeat){Set<Long> used=attemptedIds();pool.removeIf(q->used.contains(q.id()));}
        return startSelected(count,minutes,pool,"NORMAL",true,proportional&&"Todas".equals(subject));
    }
    public Exam startWeekly(int count,int minutes,int week,boolean repeat) throws SQLException {
        return startWeeklyConfigured(count,minutes,week,repeat,0,false);
    }
    public Map<String,Object> weeklyAvailabilityConfigured(int week,int difficulty) throws SQLException {
        Set<Long> ids=new StudyService(db,clock).weeklyQuestionIds(week);
        List<Question> pool=filteredQuestions("Todas",difficulty);pool.removeIf(q->!ids.contains(q.id()));
        Set<Long> used=attemptedIds();
        return Map.of("total",pool.size(),"new",pool.stream().filter(q->!used.contains(q.id())).count());
    }
    public Exam startWeeklyConfigured(int count,int minutes,int week,boolean repeat,int difficulty,boolean proportional) throws SQLException {
        Set<Long> ids=new StudyService(db,clock).weeklyQuestionIds(week);
        List<Question> pool=filteredQuestions("Todas",difficulty);pool.removeIf(q->!ids.contains(q.id()));
        if(!repeat){Set<Long> used=attemptedIds();pool.removeIf(q->used.contains(q.id()));}
        return startSelected(count,minutes,pool,"WEEKLY",true,proportional);
    }
    public Exam startReview(int count,int minutes) throws SQLException {
        Map<Long,Question> byId=new HashMap<>();for(Question q:questions("Todas"))byId.put(q.id(),q);
        List<Question> pool=new ArrayList<>();
        String sql="SELECT r.question_id FROM review_schedule r LEFT JOIN exam_items i ON i.question_id=r.question_id LEFT JOIN exams e ON e.id=i.exam_id WHERE r.stage>0 GROUP BY r.question_id ORDER BY CASE WHEN r.due_at<=? THEN 0 ELSE 1 END, SUM(CASE WHEN e.status='FINISHED' AND COALESCE(i.selected_position,i.answer_index) IS NOT NULL AND COALESCE(i.selected_position,i.answer_index)<>COALESCE(i.correct_position_snapshot,i.answer_snapshot) THEN 1 ELSE 0 END) DESC,r.due_at";
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement(sql)){
            p.setString(1,clock.instant().toString());try(ResultSet rs=p.executeQuery()){
                while(rs.next()){Question q=byId.get(rs.getLong(1));if(q!=null)pool.add(q);}
            }
        }
        return startSelected(count,minutes,pool,"REVIEW",false);
    }
    private Exam startSelected(int count, int minutes, List<Question> pool, String mode,boolean randomize) throws SQLException {
        return startSelected(count,minutes,pool,mode,randomize,false);
    }
    private Exam startSelected(int count, int minutes, List<Question> pool, String mode,boolean randomize,boolean proportional) throws SQLException {
        if (count < 1 || minutes < 1) throw new IllegalArgumentException("Quantidade e duração devem ser positivas");
        if (activeExam().isPresent()) throw new IllegalStateException("Já existe um simulado em andamento");
        if (pool.size() < count) throw new IllegalArgumentException("Há apenas " + pool.size() + " questões elegíveis; ajuste a quantidade ou permita repetição");
        if(randomize)Collections.shuffle(pool);
        List<Question> chosen = proportional?proportionalSample(pool,count):pool.subList(0,count);
        Instant started = clock.instant(); Instant deadline = started.plus(Duration.ofMinutes(minutes));
        try (Connection c = db.connect()) {
            c.setAutoCommit(false);
            try (PreparedStatement exam = c.prepareStatement("INSERT INTO exams(started_at,deadline,status,duration_minutes,mode) VALUES(?,?,'ACTIVE',?,?)", Statement.RETURN_GENERATED_KEYS);
                 PreparedStatement item = c.prepareStatement("INSERT INTO exam_items(exam_id,position,question_id,answer_snapshot,weight,correct_position_snapshot) VALUES(?,?,?,(SELECT answer_index FROM questions WHERE id=?),(SELECT CASE WHEN s.knowledge_group='GENERAL' THEN 1 ELSE 2 END FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.id=?),(SELECT COALESCE(correct_position,answer_index) FROM questions WHERE id=?))")) {
                exam.setString(1, started.toString()); exam.setString(2, deadline.toString()); exam.setInt(3, minutes); exam.setString(4,mode); exam.executeUpdate();
                long id;
                try (ResultSet keys = exam.getGeneratedKeys()) { if (!keys.next()) throw new SQLException("ID do simulado ausente"); id = keys.getLong(1); }
                for (int i = 0; i < chosen.size(); i++) { item.setLong(1, id); item.setInt(2, i); item.setLong(3, chosen.get(i).id()); item.setLong(4, chosen.get(i).id()); item.setLong(5, chosen.get(i).id()); item.setLong(6, chosen.get(i).id()); item.addBatch(); }
                item.executeBatch(); c.commit(); return load(id);
            } catch (SQLException e) { c.rollback(); throw e; }
        }
    }
    private static List<Question> proportionalSample(List<Question> pool,int count) {
        Map<String,List<Question>> groups=new TreeMap<>();
        for(Question q:pool)groups.computeIfAbsent(q.subject(),ignored->new ArrayList<>()).add(q);
        Map<String,Integer> quotas=new HashMap<>();int allocated=0;
        for(var entry:groups.entrySet()){
            int base=(int)((long)count*entry.getValue().size()/pool.size());
            quotas.put(entry.getKey(),base);allocated+=base;
        }
        List<String> priority=new ArrayList<>(groups.keySet());
        priority.sort((a,b)->{
            long ra=(long)count*groups.get(a).size()%pool.size();
            long rb=(long)count*groups.get(b).size()%pool.size();
            int order=Long.compare(rb,ra);return order!=0?order:a.compareTo(b);
        });
        for(int i=0;i<count-allocated;i++)quotas.merge(priority.get(i),1,Integer::sum);
        List<Question> chosen=new ArrayList<>(count);
        for(var entry:groups.entrySet())chosen.addAll(entry.getValue().subList(0,quotas.get(entry.getKey())));
        Collections.shuffle(chosen);return chosen;
    }

    public Exam load(long id) throws SQLException {
        Instant started, deadline; String status;
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement("SELECT started_at,deadline,status FROM exams WHERE id=?")) {
            p.setLong(1, id);
            try (ResultSet rs = p.executeQuery()) {
                if (!rs.next()) throw new SQLException("Simulado não encontrado");
                started = Instant.parse(rs.getString(1)); deadline = Instant.parse(rs.getString(2)); status = rs.getString(3);
            }
        }
        List<Question> questions = new ArrayList<>(); Map<Long,Integer> answers = new HashMap<>(); Set<Long> marked = new HashSet<>();
        String sql = "SELECT q.id,s.name,q.topic,q.statement,q.option_a,q.option_b,q.option_c,q.option_d,q.answer_index,q.source,q.choices_json,q.correct_position,COALESCE(i.selected_position,i.answer_index),i.marked FROM exam_items i JOIN questions q ON q.id=i.question_id JOIN subjects s ON s.id=q.subject_id WHERE i.exam_id=? ORDER BY i.position";
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement(sql)) {
            p.setLong(1, id);
            try (ResultSet rs = p.executeQuery()) {
                while (rs.next()) {
                    Question q = question(rs); questions.add(q);
                    int answer = rs.getInt(13); if (!rs.wasNull()) answers.put(q.id(), answer);
                    if (rs.getInt(14) == 1) marked.add(q.id());
                }
            }
        }
        return new Exam(id, started, deadline, status, List.copyOf(questions), Map.copyOf(answers), Set.copyOf(marked));
    }

    private static Question question(ResultSet rs) throws SQLException {
        return question(rs, 1);
    }

    private static Question question(ResultSet rs, int first) throws SQLException {
        List<String> options;
        String choices = rs.getString(first + 10);
        if (choices == null) options = List.of(rs.getString(first + 4),rs.getString(first + 5),rs.getString(first + 6),rs.getString(first + 7));
        else try { options = JSON.readValue(choices, new TypeReference<List<String>>() {}); }
        catch (Exception e) { throw new SQLException("Alternativas armazenadas inválidas", e); }
        int correct = rs.getInt(first + 11);
        if (rs.wasNull()) correct = rs.getInt(first + 8);
        return new Question(rs.getLong(first),rs.getString(first + 1),rs.getString(first + 2),rs.getString(first + 3),options,correct,rs.getString(first + 9));
    }

    public void save(long examId, long questionId, Integer answer, boolean marked) throws SQLException {
        if (answer != null) {
            Question item = load(examId).questions().stream().filter(q -> q.id() == questionId).findFirst()
                    .orElseThrow(() -> new IllegalArgumentException("Questão não pertence ao simulado"));
            if (answer < 0 || answer >= item.options().size()) throw new IllegalArgumentException("Alternativa inválida");
        }
        String sql = "UPDATE exam_items SET selected_position=?, answer_index=?, marked=?, answered_at=? WHERE exam_id=? AND question_id=? AND EXISTS(SELECT 1 FROM exams WHERE id=? AND status='ACTIVE' AND deadline>?)";
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement(sql)) {
            if (answer == null) p.setNull(1, Types.INTEGER); else p.setInt(1, answer);
            if (answer == null || answer > 3) p.setNull(2, Types.INTEGER); else p.setInt(2, answer);
            p.setInt(3, marked ? 1 : 0);
            if (answer == null) p.setNull(4, Types.VARCHAR); else p.setString(4, clock.instant().toString());
            p.setLong(5, examId); p.setLong(6, questionId); p.setLong(7, examId); p.setString(8, clock.instant().toString());
            if (p.executeUpdate() != 1) throw new IllegalStateException("Simulado encerrado ou prazo expirado");
        }
    }

    public void finish(long examId) throws SQLException {
        Instant now=clock.instant();
        try(Connection c=db.connect()){
            c.setAutoCommit(false);
            try(PreparedStatement update=c.prepareStatement("UPDATE exams SET status='FINISHED',finished_at=CASE WHEN deadline<? THEN deadline ELSE ? END WHERE id=? AND status='ACTIVE'");
                PreparedStatement finishTime=c.prepareStatement("SELECT finished_at FROM exams WHERE id=?");
                PreparedStatement items=c.prepareStatement("SELECT i.question_id,COALESCE(i.selected_position,i.answer_index),COALESCE(i.correct_position_snapshot,i.answer_snapshot),q.is_void,e.mode,i.marked FROM exam_items i JOIN questions q ON q.id=i.question_id JOIN exams e ON e.id=i.exam_id WHERE i.exam_id=?");
                PreparedStatement current=c.prepareStatement("SELECT stage FROM review_schedule WHERE question_id=?");
                PreparedStatement review=c.prepareStatement("INSERT INTO review_schedule(question_id,stage,due_at,last_result,updated_at) VALUES(?,?,?,?,?) ON CONFLICT(question_id) DO UPDATE SET stage=excluded.stage,due_at=excluded.due_at,last_result=excluded.last_result,updated_at=excluded.updated_at")){
                update.setString(1,now.toString());update.setString(2,now.toString());update.setLong(3,examId);
                if(update.executeUpdate()!=1)throw new IllegalStateException("Simulado já encerrado");
                finishTime.setLong(1,examId);Instant completed;
                try(ResultSet finished=finishTime.executeQuery()){finished.next();completed=Instant.parse(finished.getString(1));}
                items.setLong(1,examId);
                try(ResultSet rs=items.executeQuery()){while(rs.next()){
                    if(rs.getInt(4)==1)continue;
                    int selected=rs.getInt(2);boolean answered=!rs.wasNull();
                    int answer=rs.getInt(3);boolean hasAnswer=!rs.wasNull();
                    boolean marked=rs.getInt(6)==1;
                    if(!hasAnswer||(!answered&&!marked))continue;
                    boolean correct=answered&&selected==answer;
                    if(correct&&!"REVIEW".equals(rs.getString(5))&&!marked)continue;
                    int stage=1;
                    if(correct){current.setLong(1,rs.getLong(1));try(ResultSet old=current.executeQuery()){
                        if(old.next()&&old.getInt(1)>0&&"REVIEW".equals(rs.getString(5)))
                            stage=old.getInt(1)==1?7:old.getInt(1)==7?30:0;
                        else if(!marked)continue;
                    }}
                    review.setLong(1,rs.getLong(1));review.setInt(2,stage);
                    if(stage==0)review.setNull(3,Types.VARCHAR);else review.setString(3,(marked&&correct&&stage==1?completed:completed.plus(Duration.ofDays(stage))).toString());
                    if(marked&&!answered)review.setString(3,completed.toString());
                    review.setString(4,!answered?"MARKED":correct?"CORRECT":"WRONG");review.setString(5,completed.toString());review.addBatch();
                }}
                review.executeBatch();c.commit();
            }catch(Exception e){c.rollback();if(e instanceof SQLException sql)throw sql;
                if(e instanceof RuntimeException runtime)throw runtime;throw new SQLException(e);}
        }
    }

    public long remainingSeconds(Exam exam) { return Math.max(0, Duration.between(clock.instant(), exam.deadline()).toSeconds()); }

    public ExamResult result(long examId) throws SQLException {
        Instant started; Instant finished;
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement("SELECT started_at,finished_at FROM exams WHERE id=? AND status='FINISHED'")) {
            p.setLong(1, examId);
            try (ResultSet rs = p.executeQuery()) {
                if (!rs.next()) throw new IllegalStateException("O gabarito só aparece após a entrega");
                started = Instant.parse(rs.getString(1)); finished = Instant.parse(rs.getString(2));
            }
        }
        List<ExamResult.QuestionOutcome> outcomes = new ArrayList<>();
        String sql = "SELECT i.position,q.id,s.name,q.topic,q.statement,q.option_a,q.option_b,q.option_c,q.option_d,q.answer_index,q.source,q.choices_json,q.correct_position,COALESCE(i.selected_position,i.answer_index),COALESCE(i.correct_position_snapshot,i.answer_snapshot),q.is_void,i.weight,q.commentary,q.commentary_source FROM exam_items i JOIN questions q ON q.id=i.question_id JOIN subjects s ON s.id=q.subject_id WHERE i.exam_id=? ORDER BY i.position";
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement(sql)) {
            p.setLong(1, examId);
            try (ResultSet rs = p.executeQuery()) {
                while (rs.next()) {
                    int position = rs.getInt(1);
                    Question q = question(rs, 2);
                    int chosen = rs.getInt(14); Integer selected = rs.wasNull() ? null : chosen;
                    int snapshot = rs.getInt(15); if (rs.wasNull()) snapshot = q.answerIndex();
                    boolean voided = rs.getInt(16) == 1;
                    int weight = rs.getInt(17);
                    String commentary = rs.getString(18), commentarySource = rs.getString(19);
                    String status = voided ? "VOID" : selected == null ? "BLANK" : selected == snapshot ? "CORRECT" : "WRONG";
                    outcomes.add(new ExamResult.QuestionOutcome(position,q,selected,snapshot,voided,weight,
                            commentary,commentarySource,status));
                }
            }
        }
        int correct=0,wrong=0,blank=0,voided=0,weightedCorrect=0,weightedPossible=0;
        Map<String,int[]> bySubject = new LinkedHashMap<>();
        for (var o : outcomes) {
            if (o.voided()) { voided++; continue; }
            int[] a = bySubject.computeIfAbsent(o.question().subject(), ignored -> new int[]{0,0,0,0,o.weight()});
            a[3]++; weightedPossible += o.weight();
            switch (o.status()) {
                case "CORRECT" -> { correct++; weightedCorrect += o.weight(); a[0]++; }
                case "WRONG" -> { wrong++; a[1]++; }
                default -> { blank++; a[2]++; }
            }
        }
        List<ExamResult.SubjectScore> subjects = new ArrayList<>();
        bySubject.forEach((name,a) -> subjects.add(new ExamResult.SubjectScore(name,a[0],a[1],a[2],a[3],a[4],pct(a[0],a[3]))));
        return new ExamResult(examId,started,finished,Math.max(0,Duration.between(started,finished).toSeconds()),
                correct,wrong,blank,voided,pct(correct,correct+wrong+blank),pct(weightedCorrect,weightedPossible),
                List.copyOf(subjects),List.copyOf(outcomes));
    }

    private static double pct(int numerator, int denominator) {
        return denominator == 0 ? 0 : Math.round(1000.0 * numerator / denominator) / 10.0;
    }

    public List<ExamResult> history() throws SQLException {
        List<Long> ids = new ArrayList<>();
        try (Connection c = db.connect(); Statement s = c.createStatement();
             ResultSet rs = s.executeQuery("SELECT id FROM exams WHERE status='FINISHED' ORDER BY finished_at DESC,id DESC")) {
            while (rs.next()) ids.add(rs.getLong(1));
        }
        List<ExamResult> out = new ArrayList<>();
        for (long id : ids) out.add(result(id));
        return out;
    }

    public List<ReportService.Online> onlineSummaries() throws SQLException {
        var rows=new ArrayList<ReportService.Online>();
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet r=s.executeQuery("SELECT s.id,s.finished_at,s.used_seconds,s.correct_count,s.question_count,m.wrong_count,m.blank_count FROM online_sessions s LEFT JOIN online_result_metrics m ON m.finished_at=s.finished_at ORDER BY s.finished_at DESC")){
            while(r.next())rows.add(new ReportService.Online(r.getLong(1),Instant.parse(r.getString(2)),r.getInt(3),r.getInt(4),r.getInt(5),r.getObject(6)==null?null:r.getInt(6),r.getObject(7)==null?null:r.getInt(7)));
        }
        return rows;
    }
    public Map<String,Object> stats() throws SQLException {
        List<ExamResult> history = history();
        ZoneId zone = ZoneId.of("America/Sao_Paulo");
        LocalDate today = LocalDate.now(clock.withZone(zone));
        LocalDate weekStart = today.with(TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY));
        int todayAnswers=0, weekAnswers=0, correct=0, wrong=0, blank=0;
        long studySeconds=0;
        Map<String,int[]> subjects = new HashMap<>();
        Map<LocalDate,double[]> weeks = new TreeMap<>();
        for (var exam : history) {
            correct += exam.correct(); wrong += exam.wrong(); blank += exam.blank(); studySeconds += exam.usedSeconds();
            LocalDate monday = exam.finishedAt().atZone(zone).toLocalDate().with(TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY));
            double[] week = weeks.computeIfAbsent(monday, ignored -> new double[2]); week[0] += exam.percent(); week[1]++;
            for (var subject : exam.subjects()) {
                int[] a = subjects.computeIfAbsent(subject.subject(), ignored -> new int[2]);
                a[0] += subject.correct(); a[1] += subject.total();
            }
        }
        int onlineExams=0;
        double onlinePercent=0;
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery("SELECT s.finished_at,s.used_seconds,s.correct_count,s.question_count,m.wrong_count,m.blank_count,m.subjects_json FROM online_sessions s LEFT JOIN online_result_metrics m ON m.finished_at=s.finished_at")){
            while(rs.next()){
                int right=rs.getInt(3), total=rs.getInt(4);
                studySeconds+=rs.getLong(2);correct+=right;
                if(rs.getString(7)!=null){
                    wrong+=rs.getInt(5);blank+=rs.getInt(6);
                    try {
                        var tree=new com.fasterxml.jackson.databind.ObjectMapper().readTree(rs.getString(7));
                        var fields=tree.fields();
                        while(fields.hasNext()){
                            var field=fields.next();var counts=subjects.computeIfAbsent(field.getKey(),ignored->new int[2]);
                            counts[0]+=field.getValue().path(0).asInt();counts[1]+=field.getValue().path(1).asInt();
                        }
                    } catch(com.fasterxml.jackson.core.JsonProcessingException ignored){}
                }
                double percent=total==0?0:right*100.0/total;
                onlineExams++;onlinePercent+=percent;
                LocalDate day=Instant.parse(rs.getString(1)).atZone(zone).toLocalDate();
                double[] week=weeks.computeIfAbsent(day.with(TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY)),ignored->new double[2]);
                week[0]+=percent;week[1]++;
            }
        }
        String sql = "SELECT i.answered_at,e.finished_at FROM exam_items i JOIN exams e ON e.id=i.exam_id WHERE COALESCE(i.selected_position,i.answer_index) IS NOT NULL";
        try (Connection c = db.connect(); Statement s = c.createStatement(); ResultSet rs = s.executeQuery(sql)) {
            while (rs.next()) {
                String timestamp = rs.getString(1) == null ? rs.getString(2) : rs.getString(1);
                if (timestamp == null) continue;
                LocalDate day = Instant.parse(timestamp).atZone(zone).toLocalDate();
                if (day.equals(today)) todayAnswers++;
                if (!day.isBefore(weekStart) && !day.isAfter(today)) weekAnswers++;
            }
        }
        List<Map<String,Object>> subjectStats = new ArrayList<>();
        subjects.forEach((name,a) -> subjectStats.add(Map.of("subject",name,"correct",a[0],"total",a[1],"percent",pct(a[0],a[1]))));
        subjectStats.sort(Comparator.comparingDouble(x -> (double)x.get("percent")));
        List<Map<String,Object>> evolution = new ArrayList<>();
        weeks.forEach((monday,a) -> evolution.add(Map.of("week",monday.toString(),"percent",Math.round(a[0]/a[1]*10)/10.0,"exams",(int)a[1])));
        return Map.of("todayAnswers",todayAnswers,"weekAnswers",weekAnswers,"correct",correct,"wrong",wrong,
                "blank",blank,"averagePercent",history.size()+onlineExams==0?0:Math.round((history.stream().mapToDouble(ExamResult::percent).sum()+onlinePercent)/(history.size()+onlineExams)*10)/10.0,
                "studySeconds",studySeconds,"exams",history.size()+onlineExams,"subjects",subjectStats,"evolution",evolution);
    }
}
