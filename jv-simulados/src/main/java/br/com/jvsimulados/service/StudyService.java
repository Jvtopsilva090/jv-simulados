package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;

import java.sql.*;
import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import java.util.*;

/** Local 11-week plan; topics are editable and weekly exams match exact subject/topic pairs. */
public final class StudyService {
    private static final LocalDate FIRST=LocalDate.of(2026,11,2);
    private static final String[] DAYS={"Segunda","Terça","Quarta","Quinta","Sexta","Sábado"};
    private static final String[][] SUBJECTS={
            {"Português","Engenharia de Software"},
            {"Matemática e Raciocínio Lógico","Banco de Dados"},
            {"Legislação Institucional","Segurança da Informação"},
            {"Desenvolvimento de Sistemas","Inteligência Artificial e sistemas agentivos"},
            {"Redes e Sistemas Operacionais","Governança de TI ou Legislação de TI"},
            {"Questões e revisão semanal","Estudo de caso discursivo e inglês técnico"}
    };
    private static final String[][] TOPICS={
            {"Interpretação,Coesão,Pontuação,Concordância,Crase","Requisitos,Testes,Versionamento,Ágil,Arquitetura"},
            {"Porcentagem,Proporção,Lógica,Sequências,Probabilidade","SQL,Chaves,Transações,Normalização,Índices"},
            {"Lei Orgânica,Regimento Interno,Ética","Autenticação,Autorização,Senhas,Backups,Criptografia"},
            {"Java,APIs,Testes de integração","Fundamentos de IA,Agentes,Ética em IA"},
            {"Redes,Sistemas Operacionais","Governança,Legislação de TI"},
            {"Revisão semanal,Questões comentadas","Estudo de caso,Inglês técnico"}
    };
    private final Database db;
    private final com.fasterxml.jackson.databind.ObjectMapper json=new com.fasterxml.jackson.databind.ObjectMapper();
    public record Topic(String subject,String topic) {}
    public record Plan(String name,String start,int weeks,int minutes,List<Integer> days,List<Topic> topics) {}
    private Plan personal() throws SQLException {
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet r=s.executeQuery("SELECT value FROM settings WHERE key='personal_plan_mode_v1'")) {
            if(r.next()&&"legacy".equals(r.getString(1)))return null;
        }
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key='personal_plan_v1'");ResultSet r=p.executeQuery()) {
            if(!r.next())return null;
            try{return json.readValue(r.getString(1),Plan.class);}catch(Exception e){throw new SQLException("Plano salvo inválido",e);}
        }
    }
    public Plan getPersonal() throws SQLException { return personal(); }
    public void savePersonal(String value) throws Exception {
        if(value==null||value.length()>30000)throw new IllegalArgumentException("Plano inválido");
        Plan p=json.readValue(value,Plan.class);
        LocalDate start=LocalDate.parse(p.start());
        if(start.getYear()<2000||start.getYear()>2100||start.getDayOfWeek().getValue()!=1||
           p.name()==null||p.name().isBlank()||p.name().length()>120||p.weeks()<1||p.weeks()>52||
           p.minutes()<15||p.minutes()>480||p.days()==null||p.days().isEmpty()||
           p.days().stream().anyMatch(d->d==null||d<1||d>7)||new HashSet<>(p.days()).size()!=p.days().size()||
           p.topics()==null||p.topics().isEmpty()||p.topics().size()>100||
           p.topics().stream().anyMatch(t->t==null||t.subject()==null||t.subject().isBlank()||t.subject().length()>120||t.topic()==null||t.topic().isBlank()||t.topic().length()>180))
            throw new IllegalArgumentException("Confira nome, segunda-feira inicial, semanas, dias e assuntos.");
        try(Connection c=db.connect();PreparedStatement q=c.prepareStatement("INSERT INTO settings(key,value) VALUES('personal_plan_v1',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")) {
            q.setString(1,json.writeValueAsString(p));q.executeUpdate();
        }
        setPlanMode("personal");
    }
    public void setPlanMode(String mode) throws SQLException {
        if(!Set.of("legacy","personal").contains(mode))throw new IllegalArgumentException("Modo inválido");
        try(Connection c=db.connect();PreparedStatement q=c.prepareStatement("INSERT INTO settings(key,value) VALUES('personal_plan_mode_v1',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")) {
            q.setString(1,mode);q.executeUpdate();
        }
    }
    private void progressTable(Connection c) throws SQLException {
        try(Statement s=c.createStatement()){s.execute("CREATE TABLE IF NOT EXISTS personal_progress(day TEXT NOT NULL,subject TEXT NOT NULL,topic TEXT NOT NULL,minutes INTEGER NOT NULL,PRIMARY KEY(day,subject,topic))");}
    }
    private List<Map<String,Object>> personalSlots(Plan plan,int week) throws SQLException {
        if(week<0||week>=plan.weeks())throw new IllegalArgumentException("Semana fora do plano");
        List<Map<String,Object>> out=new ArrayList<>(); LocalDate start=LocalDate.parse(plan.start());
        List<Integer> days=plan.days().stream().sorted().toList(); int index=week*days.size();
        try(Connection c=db.connect()) {
            progressTable(c);
            try(PreparedStatement q=c.prepareStatement("SELECT minutes FROM personal_progress WHERE day=? AND subject=? AND topic=?")) {
                for(int day:days) {
                    LocalDate date=start.plusDays(week*7L+day-1); Topic topic=plan.topics().get(index++%plan.topics().size());
                    q.setString(1,date.toString());q.setString(2,topic.subject());q.setString(3,topic.topic());
                    int done;try(ResultSet r=q.executeQuery()){done=r.next()?r.getInt(1):0;}
                    Map<String,Object> row=new LinkedHashMap<>();row.put("id",-date.toEpochDay());row.put("day",day);
                    row.put("dayName",date.getDayOfWeek().getDisplayName(java.time.format.TextStyle.FULL,Locale.forLanguageTag("pt-BR")));
                    row.put("slot",1);row.put("date",date.toString());row.put("subject",topic.subject());row.put("topic",topic.topic());
                    row.put("plannedMinutes",plan.minutes());row.put("completedMinutes",done);out.add(row);
                }
            }
        }
        return out;
    }
    private final Clock clock;
    public StudyService(Database db) { this(db,Clock.systemUTC()); }
    public StudyService(Database db,Clock clock) { this.db=db;this.clock=clock; }

    public boolean legacyPlan() throws SQLException {
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet r=s.executeQuery("SELECT value FROM settings WHERE key='legacy_plan_enabled_v1'")) {
            return r.next() && "1".equals(r.getString(1));
        }
    }
    public void seed() throws SQLException {
        try(Connection c=db.connect()) {
            c.setAutoCommit(false);
            try(Statement init=c.createStatement()) {
                init.executeUpdate("INSERT OR IGNORE INTO settings(key,value) SELECT 'legacy_plan_enabled_v1', CASE WHEN EXISTS(SELECT 1 FROM study_slots) THEN '1' ELSE '0' END");
            }
            try(Statement count=c.createStatement();ResultSet rs=count.executeQuery("SELECT COUNT(*) FROM study_slots")) {
                if(rs.next()&&rs.getInt(1)>0){c.commit();return;}
            }
            try(PreparedStatement insert=c.prepareStatement("INSERT INTO study_slots(week_index,day_index,slot_index,subject,topic) VALUES(?,?,?,?,?)")) {
                for(int week=0;week<11;week++)for(int day=0;day<6;day++)for(int slot=0;slot<2;slot++) {
                    String[] choices=TOPICS[day][slot].split(",");
                    insert.setInt(1,week);insert.setInt(2,day+1);insert.setInt(3,slot+1);
                    insert.setString(4,SUBJECTS[day][slot]);insert.setString(5,choices[week%choices.length]);insert.addBatch();
                }
                insert.executeBatch();c.commit();
            } catch(SQLException e){c.rollback();throw e;}
        }
    }

    public int currentWeek() {
        try {
            Plan plan=personal(); LocalDate start=plan==null?FIRST:LocalDate.parse(plan.start());
            long elapsed=ChronoUnit.DAYS.between(start,LocalDate.now(clock.withZone(ZoneId.systemDefault())));
            return (int)Math.max(0,Math.min(plan==null?10:plan.weeks()-1,Math.floorDiv(elapsed,7)));
        } catch(SQLException e){throw new IllegalStateException(e);}
    }
    public List<Map<String,Object>> slots(int week) throws SQLException {
        Plan plan=personal();
        if(plan!=null)return personalSlots(plan,week);
        if(!legacyPlan())return List.of();
        if(week<0||week>10)throw new IllegalArgumentException("Semana fora do cronograma");
        List<Map<String,Object>> out=new ArrayList<>();
        String sql="SELECT id,day_index,slot_index,subject,topic,planned_minutes,completed_minutes FROM study_slots WHERE week_index=? ORDER BY day_index,slot_index";
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement(sql)) {
            p.setInt(1,week);try(ResultSet rs=p.executeQuery()){while(rs.next()){
                Map<String,Object> row=new LinkedHashMap<>();row.put("id",rs.getLong(1));row.put("day",rs.getInt(2));
                row.put("dayName",DAYS[rs.getInt(2)-1]);row.put("slot",rs.getInt(3));
                row.put("date",FIRST.plusDays(week*7L+rs.getInt(2)-1).toString());
                row.put("subject",rs.getString(4));row.put("topic",rs.getString(5));
                row.put("plannedMinutes",rs.getInt(6));row.put("completedMinutes",rs.getInt(7));out.add(row);
            }}
        }
        return out;
    }
    public Map<String,Object> overview() throws SQLException {
        List<Map<String,Object>> weeks=new ArrayList<>();int totalDone=0;
        Plan plan=personal();
        if(plan!=null) {
            LocalDate first=LocalDate.parse(plan.start()); int total=0;
            for(int week=0;week<plan.weeks();week++){
                int done=0;
                // Progress is keyed by date, subject and topic; only current plan blocks count.
                LocalDate from=first.plusWeeks(week),to=from.plusDays(6);
                try(Connection c=db.connect()){progressTable(c);
                    try(PreparedStatement q=c.prepareStatement("SELECT day,subject,topic,minutes FROM personal_progress WHERE day BETWEEN ? AND ?")){
                        q.setString(1,from.toString());q.setString(2,to.toString());
                        try(ResultSet r=q.executeQuery()){while(r.next()){
                            LocalDate date=LocalDate.parse(r.getString(1));
                            int day=date.getDayOfWeek().getValue();
                            var days=plan.days().stream().sorted().toList();int pos=days.indexOf(day);
                            if(pos<0)continue;
                            Topic t=plan.topics().get((week*days.size()+pos)%plan.topics().size());
                            if(t.subject().equals(r.getString(2))&&t.topic().equals(r.getString(3)))done+=r.getInt(4);
                        }}
                    }
                }
                total+=done; weeks.add(Map.of("index",week,"start",first.plusWeeks(week).toString(),
                    "end",first.plusWeeks(week).plusDays(6).toString(),"doneMinutes",done,
                    "plannedMinutes",plan.minutes()*plan.days().size()));
            }
            return Map.of("weeks",weeks,"currentWeek",currentWeek(),"doneMinutes",total,
                "plannedMinutes",plan.weeks()*plan.minutes()*plan.days().size());
        }
        int count=11;
        LocalDate first=plan==null?FIRST:LocalDate.parse(plan.start());
        int totalPlanned=0;
        for(int week=0;week<count;week++) {
            List<Map<String,Object>> rows=slots(week);
            int planned=plan==null?720:plan.minutes()*plan.days().size(); totalPlanned+=planned;
            int done=rows.stream().mapToInt(r->(int)r.get("completedMinutes")).sum();totalDone+=done;
            weeks.add(Map.of("index",week,"start",first.plusWeeks(week).toString(),
                    "end",first.plusWeeks(week).plusDays(plan==null?5:6).toString(),"doneMinutes",done,"plannedMinutes",planned));
        }
        return Map.of("weeks",weeks,"currentWeek",currentWeek(),"doneMinutes",totalDone,"plannedMinutes",totalPlanned);
    }
    public void update(long id,String subject,String topic,int completedMinutes) throws SQLException {
        if(id<0) {
            LocalDate date=LocalDate.ofEpochDay(-id);
            if(completedMinutes<0||completedMinutes>480)throw new IllegalArgumentException("Minutos devem estar entre 0 e 480");
            Plan plan=personal(); if(plan==null)throw new IllegalArgumentException("Plano ausente");
            int week=(int)Math.floorDiv(ChronoUnit.DAYS.between(LocalDate.parse(plan.start()),date),7);
            var slot=personalSlots(plan,week).stream().filter(r->r.get("date").equals(date.toString())).findFirst().orElseThrow();
            if(!slot.get("subject").equals(subject)||!slot.get("topic").equals(topic))throw new IllegalArgumentException("Edite os assuntos no plano.");
            try(Connection c=db.connect()){progressTable(c);try(PreparedStatement q=c.prepareStatement("INSERT INTO personal_progress VALUES(?,?,?,?) ON CONFLICT(day,subject,topic) DO UPDATE SET minutes=excluded.minutes")){
                q.setString(1,date.toString());q.setString(2,subject);q.setString(3,topic);q.setInt(4,completedMinutes);q.executeUpdate();
            }} return;
        }
        if(subject==null||subject.isBlank()||topic==null||topic.isBlank())throw new IllegalArgumentException("Disciplina e assunto são obrigatórios");
        if(subject.length()>120||topic.length()>180)throw new IllegalArgumentException("Texto do cronograma muito longo");
        if(completedMinutes<0||completedMinutes>480)throw new IllegalArgumentException("Minutos devem estar entre 0 e 480");
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("UPDATE study_slots SET subject=?,topic=?,completed_minutes=? WHERE id=?")){
            p.setString(1,subject.trim());p.setString(2,topic.trim());p.setInt(3,completedMinutes);p.setLong(4,id);
            if(p.executeUpdate()!=1)throw new IllegalArgumentException("Bloco do cronograma não encontrado");
        }
    }
    public Set<Long> weeklyQuestionIds(int week) throws SQLException {
        Set<Long> ids=new LinkedHashSet<>();
        String sql="SELECT q.id,s.name,q.topic FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.is_void=0 AND q.review_status='VERIFIED' AND q.source_kind<>'API'";
        List<Map<String,Object>> slots=slots(week);
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery(sql)){
            while(rs.next()){
                String subject=rs.getString(2),topic=rs.getString(3);
                if(slots.stream().anyMatch(slot->ExamService.matchesSubject((String)slot.get("subject"),subject,topic)
                    && ExamService.normalizeSubject((String)slot.get("topic")).equals(ExamService.normalizeSubject(topic))))
                    ids.add(rs.getLong(1));
            }
        }
        return ids;
    }
    public Map<String,Object> weeklyPreview(int week) throws SQLException {
        List<Map<String,Object>> detail=new ArrayList<>();
        String sql="SELECT COUNT(*) FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.is_void=0 AND q.review_status='VERIFIED' AND q.source_kind<>'API' AND lower(trim(s.name))=lower(trim(?)) AND lower(trim(q.topic))=lower(trim(?))";
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement(sql)){
            for(Map<String,Object> slot:slots(week)){
                p.setString(1,(String)slot.get("subject"));p.setString(2,(String)slot.get("topic"));
                int count;try(ResultSet rs=p.executeQuery()){count=rs.getInt(1);}
                Map<String,Object> row=new LinkedHashMap<>(slot);row.put("available",count);detail.add(row);
            }
        }
        Set<Long> ids=weeklyQuestionIds(week);
        int fresh=0;
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("SELECT 1 FROM exam_items i JOIN exams e ON e.id=i.exam_id WHERE i.question_id=? AND e.status='FINISHED' LIMIT 1")){
            for(long id:ids){p.setLong(1,id);try(ResultSet rs=p.executeQuery()){if(!rs.next())fresh++;}}
        }
        return Map.of("slots",detail,"available",ids.size(),"new",fresh,"week",week,
                "withoutQuestions",detail.stream().filter(r->(int)r.get("available")==0).count());
    }
}
