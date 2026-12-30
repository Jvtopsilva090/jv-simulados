package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;

import java.sql.*;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.*;

/** Authorial technical writing practice with local autosave and self-assessment. */
public final class EssayService {
    private static final String[][] PROMPTS={
            {"Plano de resposta a incidente","Segurança da Informação","Uma equipe detectou acesso indevido a uma base de dados institucional. Descreva as primeiras medidas de contenção, preservação de evidências, comunicação e recuperação, justificando a ordem das ações."},
            {"Arquitetura de sistema de fiscalização","Engenharia de Software","Proponha uma arquitetura para um sistema que recebe prestações de contas, valida documentos e permite auditoria. Explique componentes, controle de acesso, rastreabilidade e testes."},
            {"Migração segura de dados","Banco de Dados","Um órgão precisa migrar um banco legado para uma nova plataforma sem interromper consultas críticas. Apresente etapas, validações, estratégia de retorno e medidas de integridade."},
            {"Serviço público com IA","Inteligência Artificial e sistemas agentivos","Descreva como usar um assistente de IA para triagem de documentos sem delegar decisões finais ao modelo. Aborde qualidade, privacidade, revisão humana e monitoramento."}
    };
    private final Database db;
    private final Clock clock;
    public EssayService(Database db){this(db,Clock.systemUTC());}
    public EssayService(Database db,Clock clock){this.db=db;this.clock=clock;}

    public void seed() throws SQLException {
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("INSERT OR IGNORE INTO essay_prompts(id,title,subject,statement,source) VALUES(?,?,?,?,'Autoral demonstrativa')")){
            for(int i=0;i<PROMPTS.length;i++){
                p.setInt(1,i+1);p.setString(2,PROMPTS[i][0]);p.setString(3,PROMPTS[i][1]);p.setString(4,PROMPTS[i][2]);p.addBatch();
            }
            p.executeBatch();
        }
    }
    public List<Map<String,Object>> prompts() throws SQLException {
        List<Map<String,Object>> out=new ArrayList<>();
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery("SELECT id,title,subject,statement,source FROM essay_prompts ORDER BY id")){
            while(rs.next())out.add(Map.of("id",rs.getLong(1),"title",rs.getString(2),"subject",rs.getString(3),
                    "statement",rs.getString(4),"source",rs.getString(5)));
        }
        return out;
    }
    public Map<String,Integer> rubric() throws SQLException {
        int[] weights={3,2,1,1};
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key='essay_rubric_weights'");ResultSet rs=p.executeQuery()){
            if(rs.next()){
                String[] parts=rs.getString(1).split(",",-1);
                if(parts.length==4)for(int i=0;i<4;i++)weights[i]=Integer.parseInt(parts[i]);
            }
        }
        return Map.of("technical",weights[0],"argument",weights[1],"organization",weights[2],"clarity",weights[3]);
    }
    public void configureRubric(int technical,int argument,int organization,int clarity) throws SQLException {
        int[] weights={technical,argument,organization,clarity};int sum=0;
        for(int weight:weights){if(weight<0||weight>5)throw new IllegalArgumentException("Pesos da rubrica devem estar entre 0 e 5");sum+=weight;}
        if(sum==0)throw new IllegalArgumentException("Ao menos um critério deve ter peso positivo");
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('essay_rubric_weights',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
            p.setString(1,technical+","+argument+","+organization+","+clarity);p.executeUpdate();
        }
    }
    public long start(long promptId,int minutes) throws SQLException {
        if(minutes<15||minutes>180)throw new IllegalArgumentException("Duração deve estar entre 15 e 180 minutos");
        Instant now=clock.instant();
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("INSERT INTO essay_attempts(prompt_id,started_at,updated_at,deadline) VALUES(?,?,?,?)",Statement.RETURN_GENERATED_KEYS)){
            p.setLong(1,promptId);p.setString(2,now.toString());p.setString(3,now.toString());
            p.setString(4,now.plus(Duration.ofMinutes(minutes)).toString());p.executeUpdate();
            try(ResultSet keys=p.getGeneratedKeys()){if(!keys.next())throw new SQLException("Não foi possível criar o estudo de caso");return keys.getLong(1);}
        }
    }
    public void save(long id,String response) throws SQLException {
        if(response==null||response.length()>50000)throw new IllegalArgumentException("Resposta deve ter até 50 mil caracteres");
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("UPDATE essay_attempts SET response_text=?,updated_at=? WHERE id=? AND status='DRAFT'")){
            p.setString(1,response);p.setString(2,clock.instant().toString());p.setLong(3,id);
            if(p.executeUpdate()!=1)throw new IllegalStateException("Rascunho não encontrado ou já finalizado");
        }
    }
    public void finish(long id,String response) throws SQLException {
        if(response==null||response.length()>50000)throw new IllegalArgumentException("Resposta deve ter até 50 mil caracteres");
        Instant now=clock.instant();
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("UPDATE essay_attempts SET response_text=?,updated_at=?,finished_at=CASE WHEN deadline<? THEN deadline ELSE ? END,status='FINISHED' WHERE id=? AND status='DRAFT'")){
            p.setString(1,response);p.setString(2,now.toString());p.setString(3,now.toString());p.setString(4,now.toString());p.setLong(5,id);
            if(p.executeUpdate()!=1 && !"FINISHED".equals(attempt(id).get("status")))throw new IllegalStateException("Rascunho não encontrado.");
        }
    }
    public void assess(long id,int technical,int argument,int organization,int clarity,String notes) throws SQLException {
        for(int score:new int[]{technical,argument,organization,clarity})if(score<0||score>5)throw new IllegalArgumentException("Cada critério deve estar entre 0 e 5");
        if(notes==null||notes.length()>5000)throw new IllegalArgumentException("Observações devem ter até 5 mil caracteres");
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement("UPDATE essay_attempts SET technical_score=?,argument_score=?,organization_score=?,clarity_score=?,self_notes=? WHERE id=? AND status='FINISHED'")){
            p.setInt(1,technical);p.setInt(2,argument);p.setInt(3,organization);p.setInt(4,clarity);
            p.setString(5,notes);p.setLong(6,id);
            if(p.executeUpdate()!=1)throw new IllegalStateException("Finalize a resposta antes da autoavaliação");
        }
    }
    public Map<String,Object> attempt(long id) throws SQLException {
        String sql="SELECT a.id,p.title,p.subject,p.statement,p.source,a.started_at,a.updated_at,a.deadline,a.finished_at,a.response_text,a.technical_score,a.argument_score,a.organization_score,a.clarity_score,a.self_notes,a.status FROM essay_attempts a JOIN essay_prompts p ON p.id=a.prompt_id WHERE a.id=?";
        try(Connection c=db.connect();PreparedStatement p=c.prepareStatement(sql)){
            p.setLong(1,id);try(ResultSet rs=p.executeQuery()){
                if(!rs.next())throw new IllegalArgumentException("Estudo de caso não encontrado");
                Map<String,Object> row=new LinkedHashMap<>();String[] keys={"id","title","subject","statement","source","startedAt","updatedAt","deadline","finishedAt","response","technical","argument","organization","clarity","notes","status"};
                for(int i=0;i<keys.length;i++)row.put(keys[i],rs.getObject(i+1));return row;
            }
        }
    }
    public List<Map<String,Object>> attempts() throws SQLException {
        List<Map<String,Object>> out=new ArrayList<>();
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery("SELECT a.id,p.title,p.subject,a.updated_at,a.status FROM essay_attempts a JOIN essay_prompts p ON p.id=a.prompt_id ORDER BY a.updated_at DESC,a.id DESC")){
            while(rs.next())out.add(Map.of("id",rs.getLong(1),"title",rs.getString(2),"subject",rs.getString(3),
                    "updatedAt",rs.getString(4),"status",rs.getString(5)));
        }
        return out;
    }
    public String exportText(long id) throws SQLException {
        Map<String,Object> row=attempt(id);
        return "J.V. Simulados — Estudo de caso discursivo\n"+row.get("title")+"\n"+row.get("subject")+"\n"+row.get("source")+"\n\nENUNCIADO\n"+row.get("statement")+"\n\nRESPOSTA\n"+row.get("response")+"\n\nAUTOAVALIAÇÃO (0 a 5)\n"+
                "Domínio técnico: "+score(row.get("technical"))+"\nArgumentação: "+score(row.get("argument"))+"\nOrganização: "+score(row.get("organization"))+"\nClareza: "+score(row.get("clarity"))+"\nObservações: "+row.get("notes")+"\n";
    }
    private static String score(Object value){return value==null?"Não avaliado":value.toString();}
}
