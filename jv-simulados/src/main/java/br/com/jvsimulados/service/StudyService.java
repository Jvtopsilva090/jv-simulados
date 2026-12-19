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
    private final Clock clock;
    public StudyService(Database db) { this(db,Clock.systemUTC()); }
    public StudyService(Database db,Clock clock) { this.db=db;this.clock=clock; }

    public void seed() throws SQLException {
        try(Connection c=db.connect()) {
            c.setAutoCommit(false);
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
        long elapsed=ChronoUnit.DAYS.between(FIRST,LocalDate.now(clock.withZone(ZoneId.of("America/Sao_Paulo"))));
        return (int)Math.max(0,Math.min(10,Math.floorDiv(elapsed,7)));
    }
    public List<Map<String,Object>> slots(int week) throws SQLException {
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
        for(int week=0;week<11;week++) {
            List<Map<String,Object>> rows=slots(week);
            int done=rows.stream().mapToInt(r->(int)r.get("completedMinutes")).sum();totalDone+=done;
            weeks.add(Map.of("index",week,"start",FIRST.plusWeeks(week).toString(),
                    "end",FIRST.plusWeeks(week).plusDays(5).toString(),"doneMinutes",done,"plannedMinutes",720));
        }
        return Map.of("weeks",weeks,"currentWeek",currentWeek(),"doneMinutes",totalDone,"plannedMinutes",7920);
    }
    public void update(long id,String subject,String topic,int completedMinutes) throws SQLException {
        if(subject==null||subject.isBlank()||topic==null||topic.isBlank())throw new IllegalArgumentException("Disciplina e assunto são obrigatórios");
        if(subject.length()>120||topic.length()>180)throw new IllegalArgumentException("Texto do cronograma muito longo");
        if(completedMinutes<0||completedMinutes>240)throw new IllegalArgumentException("Minutos devem estar entre 0 e 240");
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("UPDATE study_slots SET subject=?,topic=?,completed_minutes=? WHERE id=?")){
            p.setString(1,subject.trim());p.setString(2,topic.trim());p.setInt(3,completedMinutes);p.setLong(4,id);
            if(p.executeUpdate()!=1)throw new IllegalArgumentException("Bloco do cronograma não encontrado");
        }
    }
    public Set<Long> weeklyQuestionIds(int week) throws SQLException {
        if(week<0||week>10)throw new IllegalArgumentException("Semana fora do cronograma");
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
