package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.domain.QuestionDraft;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.sql.*;
import java.util.*;

public final class QuestionCatalog {
    private static final ObjectMapper JSON = new ObjectMapper();
    private final Database db;
    public QuestionCatalog(Database db) { this.db = db; }

    public List<String> validate(QuestionDraft q) {
        List<String> errors = new ArrayList<>();
        if (blank(q.subject())) errors.add("Disciplina obrigatória");
        if (blank(q.topic())) errors.add("Assunto obrigatório");
        if (blank(q.statement())) errors.add("Enunciado obrigatório");
        if (blank(q.source())) errors.add("Origem obrigatória");
        if (blank(q.sourceRef())) errors.add("Referência de origem obrigatória");
        if (q.sourceKind() == null || !Set.of("IMPORT","API","AUTHORIAL").contains(q.sourceKind())) errors.add("Tipo de origem inválido");
        List<String> options = q.options();
        if (options == null || options.size() < 2 || options.size() > 10) errors.add("Informe de 2 a 10 alternativas");
        else {
            Set<String> normalized = new HashSet<>();
            for (String option : options) {
                if (blank(option)) errors.add("Alternativa vazia");
                else if (!normalized.add(option.trim().toLowerCase(Locale.ROOT))) errors.add("Alternativas duplicadas");
            }
            if (q.answerIndex() < 0 || q.answerIndex() >= options.size()) errors.add("Gabarito não corresponde a uma alternativa");
        }
        if (q.difficulty() != null && (q.difficulty() < 1 || q.difficulty() > 5)) errors.add("Dificuldade deve estar entre 1 e 5");
        return errors;
    }
    private static boolean blank(String text) { return text == null || text.isBlank(); }

    public boolean duplicate(QuestionDraft q) throws SQLException {
        try (Connection c = db.connect(); PreparedStatement p = c.prepareStatement("SELECT 1 FROM questions WHERE source_ref=? OR content_hash=? OR (statement=? AND subject_id=(SELECT id FROM subjects WHERE name=?)) LIMIT 1")) {
            p.setString(1,q.sourceRef()); p.setString(2,fingerprint(q)); p.setString(3,q.statement()); p.setString(4,q.subject());
            try (ResultSet rs = p.executeQuery()) { return rs.next(); }
        }
    }

    public Map<String,Object> save(List<QuestionDraft> drafts) throws Exception {
        if (drafts.stream().anyMatch(q -> "API".equals(q.sourceKind()) ||
                (q.sourceRef()!=null && q.sourceRef().startsWith("quest-api:")) ||
                "Quest API".equalsIgnoreCase(q.source())))
            throw new IllegalArgumentException("Questões da Quest API não podem ser armazenadas no banco local conforme os termos do serviço");
        int inserted = 0, duplicates = 0, invalid = 0;
        try (Connection c = db.connect()) {
            c.setAutoCommit(false);
            try (PreparedStatement subject = c.prepareStatement("INSERT OR IGNORE INTO subjects(name,knowledge_group) VALUES(?,?)");
                 PreparedStatement exists = c.prepareStatement("SELECT 1 FROM questions WHERE source_ref=? OR content_hash=? OR (statement=? AND subject_id=(SELECT id FROM subjects WHERE name=?)) LIMIT 1");
                 PreparedStatement insert = c.prepareStatement("INSERT INTO questions(subject_id,topic,statement,option_a,option_b,option_c,option_d,answer_index,source,source_ref,is_void,choices_json,correct_position,source_kind,exam_year,exam_board,exam_agency,exam_role,difficulty,external_id,review_status,provider_answer,raw_payload,content_hash) VALUES((SELECT id FROM subjects WHERE name=?),?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)")) {
                for (QuestionDraft q : drafts) {
                    if (!validate(q).isEmpty()) { invalid++; continue; }
                    String hash = fingerprint(q);
                    exists.setString(1,q.sourceRef()); exists.setString(2,hash); exists.setString(3,q.statement()); exists.setString(4,q.subject());
                    try (ResultSet rs = exists.executeQuery()) { if (rs.next()) { duplicates++; continue; } }
                    subject.setString(1,q.subject());
                    subject.setString(2,Set.of("Português","Matemática e Raciocínio Lógico","Legislação Institucional").contains(q.subject())?"GENERAL":"SPECIFIC");
                    subject.executeUpdate();
                    insert.setString(1,q.subject()); insert.setString(2,q.topic()); insert.setString(3,q.statement());
                    for (int i=0;i<4;i++) insert.setString(4+i,i<q.options().size()?q.options().get(i):"");
                    insert.setInt(8,Math.min(q.answerIndex(),3)); insert.setString(9,q.source()); insert.setString(10,q.sourceRef());
                    insert.setInt(11,q.voided()?1:0); insert.setString(12,JSON.writeValueAsString(q.options()));
                    insert.setInt(13,q.answerIndex()); insert.setString(14,q.sourceKind()); insert.setString(15,q.year());
                    insert.setString(16,q.board()); insert.setString(17,q.agency()); insert.setString(18,q.role());
                    if(q.difficulty()==null)insert.setNull(19,Types.INTEGER);else insert.setInt(19,q.difficulty());
                    insert.setString(20,q.externalId()); insert.setString(21,"PENDING"); insert.setString(22,q.providerAnswer());
                    insert.setString(23,q.rawPayload()); insert.setString(24,hash);
                    insert.executeUpdate(); inserted++;
                    if(q.rawPayload()!=null) {
                        var payload=JSON.readTree(q.rawPayload());
                        String explanation=payload.path("explanation").asText("").trim();
                        if(!explanation.isEmpty()) try(var update=c.prepareStatement("UPDATE questions SET commentary=?,commentary_source=? WHERE source_ref=?")) {
                            update.setString(1,explanation);update.setString(2,q.source());update.setString(3,q.sourceRef());update.executeUpdate();
                        }
                    }
                }
                c.commit();
            } catch (Exception e) { c.rollback(); throw e; }
        }
        return Map.of("inserted",inserted,"duplicates",duplicates,"invalid",invalid);
    }

    public List<Map<String,Object>> pending() throws Exception {
        List<Map<String,Object>> out = new ArrayList<>();
        String sql = "SELECT q.id,s.name,q.topic,q.statement,q.choices_json,q.correct_position,q.source,q.source_ref,q.source_kind,q.provider_answer,q.exam_board,q.exam_year FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.review_status='PENDING' ORDER BY q.id";
        try (Connection c = db.connect(); Statement s = c.createStatement(); ResultSet rs = s.executeQuery(sql)) {
            while(rs.next()) {
                Map<String,Object> row = new LinkedHashMap<>();
                row.put("id",rs.getLong(1)); row.put("subject",rs.getString(2)); row.put("topic",rs.getString(3));
                row.put("statement",rs.getString(4)); row.put("options",JSON.readValue(rs.getString(5),new TypeReference<List<String>>(){}));
                row.put("answerIndex",rs.getInt(6)); row.put("source",rs.getString(7)); row.put("sourceRef",rs.getString(8));
                row.put("sourceKind",rs.getString(9)); row.put("providerAnswer",rs.getString(10));
                row.put("board",rs.getString(11)); row.put("year",rs.getString(12)); out.add(row);
            }
        }
        return out;
    }

    public List<Map<String,Object>> authorial() throws Exception {
        List<Map<String,Object>> out=new ArrayList<>();
        String sql="SELECT q.id,s.name,q.topic,q.statement,q.choices_json,q.correct_position,q.review_status,(SELECT COUNT(*) FROM exam_items i WHERE i.question_id=q.id) uses,q.difficulty,q.commentary,q.video_url FROM questions q JOIN subjects s ON s.id=q.subject_id WHERE q.source_kind='AUTHORIAL' AND q.review_status<>'REJECTED' ORDER BY q.id DESC";
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery(sql)){
            while(rs.next()){
                Map<String,Object> row=new LinkedHashMap<>();row.put("id",rs.getLong(1));row.put("subject",rs.getString(2));
                row.put("topic",rs.getString(3));row.put("statement",rs.getString(4));
                row.put("options",JSON.readValue(rs.getString(5),new TypeReference<List<String>>(){}));
                row.put("answerIndex",rs.getInt(6));row.put("status",rs.getString(7));row.put("uses",rs.getInt(8));row.put("difficulty",rs.getObject(9));
                row.put("explanation",rs.getString(10));row.put("videoUrl",rs.getString(11));out.add(row);
            }
        }
        return out;
    }

    public void updateAuthorial(long id,QuestionDraft q) throws Exception {
        List<String> errors=validate(q);if(!errors.isEmpty())throw new IllegalArgumentException(String.join("; ",errors));
        if(!"AUTHORIAL".equals(q.sourceKind()))throw new IllegalArgumentException("Somente questão autoral pode ser editada aqui");
        try(Connection c=db.connect()){
            c.setAutoCommit(false);
            try(PreparedStatement old=c.prepareStatement("SELECT source_ref,(SELECT COUNT(*) FROM exam_items i WHERE i.question_id=q.id) FROM questions q WHERE id=? AND source_kind='AUTHORIAL' AND review_status<>'REJECTED'");
                PreparedStatement duplicate=c.prepareStatement("SELECT 1 FROM questions WHERE id<>? AND (content_hash=? OR (statement=? AND subject_id=(SELECT id FROM subjects WHERE name=?))) LIMIT 1");
                PreparedStatement subject=c.prepareStatement("INSERT OR IGNORE INTO subjects(name,knowledge_group) VALUES(?,?)");
                PreparedStatement update=c.prepareStatement("UPDATE questions SET subject_id=(SELECT id FROM subjects WHERE name=?),topic=?,statement=?,option_a=?,option_b=?,option_c=?,option_d=?,answer_index=?,choices_json=?,correct_position=?,review_status='PENDING',content_hash=?,difficulty=?,commentary=NULL,commentary_source=NULL WHERE id=?")){
                old.setLong(1,id);try(ResultSet rs=old.executeQuery()){
                    if(!rs.next())throw new IllegalArgumentException("Questão autoral não encontrada");
                    if(rs.getInt(2)>0)throw new IllegalStateException("Questão já usada em simulado: crie uma nova para preservar o histórico");
                }
                String hash=fingerprint(q);duplicate.setLong(1,id);duplicate.setString(2,hash);
                duplicate.setString(3,q.statement());duplicate.setString(4,q.subject());
                try(ResultSet rs=duplicate.executeQuery()){if(rs.next())throw new IllegalArgumentException("Questão duplicada no banco");}
                subject.setString(1,q.subject());subject.setString(2,Set.of("Português","Matemática e Raciocínio Lógico","Legislação Institucional").contains(q.subject())?"GENERAL":"SPECIFIC");subject.executeUpdate();
                update.setString(1,q.subject());update.setString(2,q.topic());update.setString(3,q.statement());
                for(int i=0;i<4;i++)update.setString(4+i,i<q.options().size()?q.options().get(i):"");
                update.setInt(8,Math.min(q.answerIndex(),3));update.setString(9,JSON.writeValueAsString(q.options()));
                update.setInt(10,q.answerIndex());update.setString(11,hash);
                if(q.difficulty()==null)update.setNull(12,Types.INTEGER);else update.setInt(12,q.difficulty());
                update.setLong(13,id);
                if(update.executeUpdate()!=1)throw new IllegalArgumentException("Questão autoral não encontrada");
                c.commit();
            }catch(Exception e){c.rollback();throw e;}
        }
    }

    public int approveReviewed(Set<Long> ids) throws Exception {
        if(ids.isEmpty())return 0;
        try(Connection c=db.connect()) {
            c.setAutoCommit(false);
            try(PreparedStatement read=c.prepareStatement("SELECT choices_json,correct_position FROM questions WHERE id=? AND review_status='PENDING'");
                PreparedStatement update=c.prepareStatement("UPDATE questions SET review_status='VERIFIED' WHERE id=? AND review_status='PENDING'")) {
                int count=0;
                for(long id:ids) {
                    read.setLong(1,id);
                    try(ResultSet rs=read.executeQuery()) {
                        if(!rs.next())throw new IllegalStateException("Questão não está pendente");
                        int size=JSON.readValue(rs.getString(1),new TypeReference<List<String>>(){}).size();
                        int answer=rs.getInt(2);
                        if(answer<0||answer>=size)throw new IllegalArgumentException("Gabarito inválido");
                    }
                    update.setLong(1,id);count+=update.executeUpdate();
                }
                c.commit();return count;
            } catch(Exception e) { c.rollback();throw e; }
        }
    }

    public void review(long id, int answerIndex, boolean approve) throws Exception {
        try (Connection c = db.connect()) {
            int count;
            try (PreparedStatement p = c.prepareStatement("SELECT choices_json FROM questions WHERE id=? AND review_status='PENDING'")) {
                p.setLong(1,id);
                try(ResultSet rs=p.executeQuery()) { if(!rs.next())throw new IllegalStateException("Questão não está pendente");
                    count=JSON.readValue(rs.getString(1),new TypeReference<List<String>>(){}).size(); }
            }
            if(answerIndex<0||answerIndex>=count)throw new IllegalArgumentException("Gabarito não corresponde a uma alternativa");
            try(PreparedStatement p=c.prepareStatement("UPDATE questions SET correct_position=?,answer_index=?,review_status=?,source=CASE WHEN correct_position<>? THEN source||' • gabarito revisado localmente' ELSE source END WHERE id=? AND review_status='PENDING'")) {
                p.setInt(1,answerIndex);p.setInt(2,Math.min(answerIndex,3));p.setString(3,approve?"VERIFIED":"REJECTED");p.setInt(4,answerIndex);p.setLong(5,id);
                if(p.executeUpdate()!=1)throw new IllegalStateException("Questão não está pendente");
            }
        }
    }

    private static String fingerprint(QuestionDraft q) {
        try {
            String body=(q.subject()+"\n"+q.statement()+"\n"+String.join("\n",q.options()==null?List.of():q.options())).trim().toLowerCase(Locale.ROOT);
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(body.getBytes(StandardCharsets.UTF_8)));
        } catch(Exception e) { throw new IllegalStateException(e); }
    }
}
