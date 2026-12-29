package br.com.jvsimulados.ui;

import br.com.jvsimulados.domain.Exam;
import br.com.jvsimulados.domain.ExamResult;
import br.com.jvsimulados.domain.Question;
import br.com.jvsimulados.domain.QuestionDraft;
import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.service.ImportService;
import br.com.jvsimulados.service.QuestionCatalog;
import br.com.jvsimulados.service.CredentialStore;
import br.com.jvsimulados.service.AppUpdateService;
import br.com.jvsimulados.service.QuestApiClient;
import br.com.jvsimulados.service.StudyService;
import br.com.jvsimulados.service.ReviewService;
import br.com.jvsimulados.service.EssayService;
import br.com.jvsimulados.service.ReportService;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import javafx.application.Platform;
import javafx.scene.control.*;
import javafx.scene.layout.VBox;
import javafx.scene.web.WebEngine;
import javafx.stage.FileChooser;
import javafx.stage.Stage;

import java.io.File;
import java.util.ArrayList;
import java.util.Objects;
import java.awt.Desktop;
import java.net.URI;
import java.net.URLEncoder;
import java.nio.file.Path;
import java.nio.file.Files;
import java.nio.file.StandardOpenOption;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Only safe presentation fields cross into the embedded web page. */
public final class AppBridge {
    public record AuthorialInput(String subject,String topic,String statement,List<String> options,int answerIndex,Integer difficulty,String explanation,String videoUrl) {}
    private final ExamService service;
    private final Database database;
    private final ObjectMapper json = new ObjectMapper();
    private final QuestionCatalog catalog;
    private final ImportService importer;
    private final CredentialStore credentials;
    private final br.com.jvsimulados.service.BetaClient beta;
    private final QuestApiClient quest;
    private final StudyService study;
    private final ReviewService reviews;
    private final EssayService essays;
    private final ReportService reports;
    private final WebEngine engine;
    private final Stage stage;
    private final ExecutorService worker = Executors.newSingleThreadExecutor(r -> { Thread t=new Thread(r,"jv-background");t.setDaemon(true);return t; });
    private final ExecutorService tutorWorker = Executors.newSingleThreadExecutor(r -> { Thread t=new Thread(r,"jv-tutor");t.setDaemon(true);return t; });
    private Path selectedImport;

    public AppBridge(ExamService service) { this(service,null,null,null); }
    public AppBridge(ExamService service, Database db, WebEngine engine, Stage stage) {
        this.service = service; this.database=db; this.engine=engine; this.stage=stage;
        this.catalog=db==null?null:new QuestionCatalog(db);
        this.importer=catalog==null?null:new ImportService(catalog);
        this.credentials=db==null?null:new CredentialStore(db);
        this.quest=credentials==null?null:new QuestApiClient(credentials);
        this.beta=new br.com.jvsimulados.service.BetaClient(credentials);
        this.study=db==null?null:new StudyService(db);
        this.reviews=db==null?null:new ReviewService(db);
        this.essays=db==null?null:new EssayService(db);
        this.reports=db==null?null:new ReportService(service);
    }

    public String betaConfigure(String url,String key) { return reply(() -> {beta.configure(url,key);return true;}); }
    public void betaGoogleStatus(String token) { async(token,beta::googleEnabled); }
    public String betaConfigured() { return reply(beta::configured); }
    public void betaRestore(String token) { async(token,beta::restore); }
    public void betaLogin(String token,String email,String password) { async(token,() -> beta.login(email,password)); }
    public void betaGoogleLogin(String token) { async(token,beta::googleLogin); }
    public void betaRecover(String token,String email) { async(token,() -> {return beta.recover(email);}); }
    public void betaSetPassword(String token,String password) { async(token,() -> {beta.setPassword(password);return true;}); }
    public void betaAction(String token,String action,String topic,int count,String id,String answers) { async(token,() ->
        beta.action(action,topic,count,id,json.readValue(answers,new TypeReference<List<Integer>>(){}))); }
    public String betaLogout() { return reply(() -> {beta.logout();return true;}); }

    private String reply(Callable<Object> action) {
        try { return json.writeValueAsString(Map.of("ok", true, "data", action.call())); }
        catch (Exception e) {
            try { return json.writeValueAsString(Map.of("ok", false, "error", e.getMessage() == null ? "Erro inesperado" : e.getMessage())); }
            catch (Exception ignored) { return "{\"ok\":false,\"error\":\"Erro inesperado\"}"; }
        }
    }

    public String bootstrap() {
        return reply(() -> {
            var active = service.activeExam();
            return Map.of("subjects", service.subjects(), "available", service.available("Todas"),
                    "active", active.map(this::examView).orElse(Map.of()), "stats", service.stats());
        });
    }
    public String theme() { return reply(() -> {
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key='ui_theme'");ResultSet rs=p.executeQuery()){
            return rs.next()?rs.getString(1):"dark";
        }
    }); }
    public String setTheme(String value) { return reply(() -> {
        if(!"light".equals(value)&&!"dark".equals(value))throw new IllegalArgumentException("Tema inválido");
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('ui_theme',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
            p.setString(1,value);p.executeUpdate();
        }
        return Map.of("theme",value);
    }); }

    public String examDate() { return reply(() -> {
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key='exam_date'");ResultSet rs=p.executeQuery()){
            if(rs.next()){
                try {
                    var date=java.time.LocalDate.parse(rs.getString(1));
                    if(date.getYear()>=2000&&date.getYear()<=2100)return date.toString();
                } catch(java.time.format.DateTimeParseException ignored) {}
            }
            return study.legacyPlan()?"2027-01-17":"";
        }
    }); }
    public String setExamDate(String value) { return reply(() -> {
        var date=java.time.LocalDate.parse(value);
        if(date.getYear()<2000||date.getYear()>2100)throw new IllegalArgumentException("Data fora do intervalo permitido.");
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('exam_date',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
            p.setString(1,date.toString());p.executeUpdate();
        }
        return date.toString();
    }); }

    private String cursorSetting(String filters) throws Exception {
        if(filters==null||filters.length()>2000)throw new IllegalArgumentException("Filtros inválidos.");
        byte[] hash=java.security.MessageDigest.getInstance("SHA-256").digest(filters.getBytes(StandardCharsets.UTF_8));
        return "quest_cursor_v1_"+java.util.HexFormat.of().formatHex(hash);
    }
    public String questCursor(String filters) { return reply(() -> {
        String key=cursorSetting(filters);
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key=?")){
            p.setString(1,key);
            try(ResultSet rs=p.executeQuery()){return rs.next()?rs.getString(1):"";}
        }
    }); }
    public String saveQuestCursor(String filters,String cursor) { return reply(() -> {
        String key=cursorSetting(filters);
        if(cursor!=null&&cursor.length()>500)throw new IllegalArgumentException("Cursor inválido.");
        try(Connection c=database.connect()){
            if(cursor==null||cursor.isBlank()){
                try(PreparedStatement p=c.prepareStatement("DELETE FROM settings WHERE key=?")){
                    p.setString(1,key);p.executeUpdate();
                }
            } else {
                try(PreparedStatement p=c.prepareStatement("INSERT INTO settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
                    p.setString(1,key);p.setString(2,cursor);p.executeUpdate();
                }
            }
        }
        return true;
    }); }

    public String bank(String subject) { return reply(() -> service.questions(subject).stream().map(this::questionView).toList()); }
    public String favoriteIds() { return reply(() -> {
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT question_id FROM favorite_questions");ResultSet rs=p.executeQuery()){
            var ids=new java.util.ArrayList<Long>();
            while(rs.next())ids.add(rs.getLong(1));
            return ids;
        }
    }); }
    public String dailyGoal() { return reply(() -> {
        int minutes=60;
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT value FROM settings WHERE key='daily_goal_minutes'");ResultSet rs=p.executeQuery()){
            if(rs.next()){
                try { minutes=Integer.parseInt(rs.getString(1)); }
                catch(NumberFormatException ignored){ minutes=60; }
            }
        }
        if(minutes<0||minutes>480)minutes=60;
        var zone=java.time.ZoneId.of("America/Sao_Paulo");
        var today=java.time.LocalDate.now(zone);
        long seconds=service.history().stream().filter(item -> item.finishedAt().atZone(zone).toLocalDate().equals(today)).mapToLong(ExamResult::usedSeconds).sum();
        for(var slot:study.slots(study.currentWeek())){
            if(today.toString().equals(slot.get("date")))seconds+=((Number)slot.get("completedMinutes")).longValue()*60;
        }
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT finished_at,used_seconds FROM online_sessions");ResultSet rs=p.executeQuery()){
            while(rs.next())if(java.time.Instant.parse(rs.getString(1)).atZone(zone).toLocalDate().equals(today))seconds+=rs.getLong(2);
        }
        return Map.of("minutes",minutes,"todaySeconds",seconds);
    }); }
    public String recordOnlineSummary(int seconds,int correct,int total) { return reply(() -> {
        if(seconds<0||seconds>10800||correct<0||total<1||correct>total)throw new IllegalArgumentException("Resumo online inválido.");
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("INSERT INTO online_sessions(finished_at,used_seconds,correct_count,question_count) VALUES(?,?,?,?)")){
            p.setString(1,java.time.Instant.now().toString());p.setInt(2,seconds);p.setInt(3,correct);p.setInt(4,total);p.executeUpdate();
        }
        return Map.of("saved",true);
    }); }
    public String recordOnlineResult(String value) { return reply(() -> {
        var session=json.readTree(value);
        int total=session.path("questions").size(), seconds=session.path("usedSeconds").asInt(-1);
        long finished=session.path("finishedAt").asLong(0);
        int correct=session.path("correct").asInt(-1);
        if(total<1||total>70||seconds<0||seconds>10800||correct<0||correct>total||finished<=0)
            throw new IllegalArgumentException("Resultado inválido.");
        String date=java.time.Instant.ofEpochMilli(finished).toString();
        int wrong=0,blank=0;
        var subjects=new LinkedHashMap<String,int[]>();
        var answers=session.path("answers");
        for(var q:session.path("questions")){
            String id=q.path("id").asText();int answer=q.path("answerIndex").asInt(-1);
            var selected=answers.path(id);boolean right=selected.isNumber()&&selected.asInt()==answer;
            if(selected.isMissingNode()||selected.isNull())blank++;else if(!right)wrong++;
            int[] counts=subjects.computeIfAbsent(q.path("subject").asText("Sem disciplina"),ignored->new int[2]);
            if(right)counts[0]++;counts[1]++;
        }
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement(
            "INSERT INTO online_sessions(finished_at,used_seconds,correct_count,question_count) SELECT ?,?,?,? WHERE NOT EXISTS(SELECT 1 FROM online_sessions WHERE finished_at=?)")){
            p.setString(1,date);p.setInt(2,seconds);p.setInt(3,correct);p.setInt(4,total);p.setString(5,date);p.executeUpdate();
            try(var m=c.prepareStatement("INSERT OR IGNORE INTO online_result_metrics VALUES(?,?,?,?)")){
                m.setString(1,date);m.setInt(2,wrong);m.setInt(3,blank);m.setString(4,json.writeValueAsString(subjects));m.executeUpdate();
            }
        }
        return Map.of("saved",true);
    }); }
    public void onlineCorrection(String token,String sessionId) { async(token,() -> {
        long id=Long.parseLong(sessionId);
        long finished; int seconds,correct,total;
        try(var c=database.connect();var p=c.prepareStatement(
                "SELECT finished_at,used_seconds,correct_count,question_count FROM online_sessions WHERE id=?")) {
            p.setLong(1,id);
            try(var r=p.executeQuery()) {
                if(!r.next())throw new IllegalStateException("Sessão não encontrada.");
                finished=java.time.Instant.parse(r.getString(1)).toEpochMilli();
                seconds=r.getInt(2);correct=r.getInt(3);total=r.getInt(4);
            }
        }
        var row=br.com.jvsimulados.service.QuestHistoryMatcher.match(recentQuestHistory(),finished,seconds,correct,total);
        if(row==null)throw new IllegalStateException("Não foi possível identificar uma única correção protegida para esta sessão. O resumo permanece no histórico; confira a conexão e a chave em Integrações e tente novamente.");
        if(containsExternalQuestions(row))quest.quota();
        return row;
    }); }
    public String setDailyGoal(int minutes) { return reply(() -> {
        if(minutes<0||minutes>480)throw new IllegalArgumentException("Meta diária deve ficar entre 0 e 480 minutos.");
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('daily_goal_minutes',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){
            p.setString(1,Integer.toString(minutes));p.executeUpdate();
        }
        return Map.of("minutes",minutes);
    }); }
    public String toggleFavorite(long id) { return reply(() -> {
        try(Connection c=database.connect()){
            c.setAutoCommit(false);
            try(PreparedStatement exists=c.prepareStatement("SELECT 1 FROM favorite_questions WHERE question_id=?")){
                exists.setLong(1,id);
                boolean favorite;
                try(ResultSet rs=exists.executeQuery()){ favorite=rs.next(); }
                if(favorite){
                    try(PreparedStatement delete=c.prepareStatement("DELETE FROM favorite_questions WHERE question_id=?")){
                        delete.setLong(1,id);delete.executeUpdate();
                    }
                }else{
                    try(PreparedStatement insert=c.prepareStatement("INSERT INTO favorite_questions(question_id) SELECT id FROM questions WHERE id=? AND review_status='VERIFIED'")){
                        insert.setLong(1,id);
                        if(insert.executeUpdate()!=1)throw new IllegalArgumentException("Questão revisada não encontrada.");
                    }
                }
                c.commit();
                return Map.of("favorite",!favorite);
            }catch(Exception e){c.rollback();throw e;}
        }
    }); }

    public String mixedCandidates(String subject,int week,boolean weekly,boolean repeat,int difficulty,int count) {
        return reply(() -> {
            var result=new ArrayList<Map<String,Object>>();
            try(var c=database.connect();var p=c.prepareStatement("SELECT commentary,video_url FROM questions WHERE id=?")){
                for(var q:service.mixedCandidates(subject,week,weekly,repeat,difficulty,count)){
                    var item=new LinkedHashMap<String,Object>();
                    item.putAll(Map.of("id","local:"+q.id(),"subject",q.subject(),"topic",q.topic(),"statement",q.statement(),
                        "options",q.options(),"answerIndex",q.answerIndex(),"attribution",q.source(),"local",true));
                    p.setLong(1,q.id());try(var rs=p.executeQuery()){if(rs.next()){
                        item.put("explanation",Objects.toString(rs.getString(1),""));
                        item.put("videoUrl",Objects.toString(rs.getString(2),""));
                    }}
                    result.add(item);
                }
            }
            return result;
        });
    }
    public String recordMixedAnswers(String answersJson) { return reply(() -> {
        Map<Long,Map<String,Object>> answers=json.readValue(answersJson,new TypeReference<Map<Long,Map<String,Object>>>(){});
        service.recordMixedAnswers(answers);
        return Map.of("saved",true);
    }); }
    public String start(int count, int minutes, String subject) { return reply(() -> examView(service.start(count, minutes, subject))); }
    public String availability(String subject) { return reply(() -> service.availability(subject)); }
    public String availabilityConfigured(String subject,int difficulty) { return reply(() -> service.availabilityConfigured(subject,difficulty)); }
    public String weeklyAvailabilityConfigured(int week,int difficulty) { return reply(() -> service.weeklyAvailabilityConfigured(week,difficulty)); }
    public String startAdvanced(int count,int minutes,String subject,boolean repeat) { return reply(() -> examView(service.start(count,minutes,subject,repeat))); }
    public String startConfigured(int count,int minutes,String subject,boolean repeat,int difficulty,boolean proportional) { return reply(() -> examView(service.startConfigured(count,minutes,subject,repeat,difficulty,proportional))); }
    public String startWeekly(int count,int minutes,int week,boolean repeat) { return reply(() -> examView(service.startWeekly(count,minutes,week,repeat))); }
    public String startWeeklyConfigured(int count,int minutes,int week,boolean repeat,int difficulty,boolean proportional) { return reply(() -> examView(service.startWeeklyConfigured(count,minutes,week,repeat,difficulty,proportional))); }
    public String startReview(int count,int minutes) { return reply(() -> examView(service.startReview(count,minutes))); }
    public String pickExamDate() { return reply(() -> {
        var picker=new javafx.scene.control.DatePicker();
        String saved=examDate();
        var response=json.readTree(saved).path("data").asText("");
        picker.setValue(response.isBlank()?java.time.LocalDate.now():java.time.LocalDate.parse(response));
        var dialog=new Dialog<java.time.LocalDate>();dialog.setTitle("Data da prova");
        dialog.getDialogPane().setContent(picker);dialog.getDialogPane().getButtonTypes().addAll(ButtonType.OK,ButtonType.CANCEL);
        dialog.setResultConverter(b->b==ButtonType.OK?picker.getValue():null);
        return dialog.showAndWait().map(Object::toString).orElse("");
    }); }
    public String personalPlan() { return reply(() -> {var plan=study.getPersonal();return plan==null?Map.of("legacy",study.legacyPlan()):plan;}); }
    public String hasLegacyPlan() { return reply(study::legacyPlan); }
    public String hasPersonalPlan() { return reply(() -> {
        try(var c=database.connect();var s=c.createStatement();var r=s.executeQuery("SELECT 1 FROM settings WHERE key='personal_plan_v1'")){return r.next();}
    }); }
    public String setPlanMode(String mode) { return reply(() -> {study.setPlanMode(mode);return true;}); }
    public String savePersonalPlan(String value) { return reply(() -> {study.savePersonal(value);return true;}); }
    public String studyOverview() { return reply(study::overview); }
    public String studyWeek(int week) { return reply(() -> study.slots(week)); }
    public String saveStudySlot(long id,String subject,String topic,int minutes) { return reply(() -> {study.update(id,subject,topic,minutes);return Map.of("saved",true);}); }
    public String weekPreview(int week) { return reply(() -> study.weeklyPreview(week)); }
    public String reviewSummary() { return reply(reviews::summary); }
    private volatile String sessionGemini="";
    public String integrationStatus() {return reply(()->{
        var store=new br.com.jvsimulados.service.IntegrationStore(database);
        return Map.of("gemini",!store.read("gemini").isEmpty()||!sessionGemini.isEmpty(),"quest",credentials.hasKey());
    });}
    public void configureGemini(String token) {
        Dialog<String> d=new Dialog<>();d.setTitle("Integração Gemini");
        PasswordField field=new PasswordField();field.setPromptText("Sua chave Gemini");
        CheckBox save=new CheckBox("Salvar com proteção do Windows");
        d.getDialogPane().setContent(new VBox(10,new Label("Testar conexão consulta apenas o modelo, sem enviar questões."),field,save));
        d.getDialogPane().getButtonTypes().addAll(ButtonType.OK,ButtonType.CANCEL);
        d.setResultConverter(b->b==ButtonType.OK?field.getText().trim():null);
        String key=d.showAndWait().orElse("");boolean persist=save.isSelected();field.clear();
        async(token,()->{
            if(key.isEmpty())return Map.of("cancelled",true);
            var store=new br.com.jvsimulados.service.IntegrationStore(database);store.test(key);
            if(persist)store.save("gemini",key);else sessionGemini=key;
            return Map.of("tested",true);
        });
    }
    public String removeGemini() {return reply(()->{
        new br.com.jvsimulados.service.IntegrationStore(database).remove("gemini");sessionGemini="";return true;
    });}
    public String openGeminiTerms() {return reply(()->{
        Desktop.getDesktop().browse(URI.create("https://ai.google.dev/gemini-api/docs/pricing"));return true;
    });}
    public String openIntegrationSite(String provider) {return reply(()->{
        String url=switch(provider){case "gemini"->"https://aistudio.google.com/apikey";case "quest"->"https://quest.api.br/";default->throw new IllegalArgumentException("Site inválido");};
        Desktop.getDesktop().browse(URI.create(url));return true;
    });}
    private String tutorKey() {
        try {
            if(!sessionGemini.isEmpty())return sessionGemini;
            String saved=new br.com.jvsimulados.service.IntegrationStore(database).read("gemini");
            if(!saved.isEmpty())return saved;
        } catch(Exception e){throw new IllegalStateException("Não foi possível acessar a credencial segura.");}
        Dialog<String> d=new Dialog<>();d.setTitle("Tutor Gemini");
        PasswordField key=new PasswordField();key.setPromptText("Sua chave Gemini");
        d.getDialogPane().setContent(new VBox(10,new Label("Envio ao Google autorizado por solicitação. O nível gratuito pode usar o conteúdo para melhorar produtos."),key));
        d.getDialogPane().getButtonTypes().addAll(ButtonType.OK,ButtonType.CANCEL);
        d.setResultConverter(b->b==ButtonType.OK?key.getText():null);
        return d.showAndWait().orElse("");
    }
    private final java.util.Set<String> reviewedTutorItems=new java.util.HashSet<>();
    public void tutorGenerate(String token,String value) {
        String key=tutorKey();
        if(key.isBlank()){async(token,()->Map.of("cancelled",true));return;}
        async(token,()->{
            var service=new br.com.jvsimulados.service.EssayTutorService(database);
            var spec=json.readValue(value,br.com.jvsimulados.service.EssayTutorService.Spec.class);
            var review=service.reviewItems(spec,service.request(key,service.generationPrompt(spec)));
            var items=review.items();
            synchronized(reviewedTutorItems){reviewedTutorItems.clear();for(var item:items)reviewedTutorItems.add(item.toString());}
            return Map.of("items",items,"rejected",review.rejected(),"requested",review.requested());
        });
    }
    public String tutorSave(String value) {return reply(()->{
        synchronized(reviewedTutorItems){
            if(!reviewedTutorItems.contains(value))throw new IllegalArgumentException("Revise e gere a questão novamente.");
            new br.com.jvsimulados.service.EssayTutorService(database).saveItem(json.readTree(value));
            reviewedTutorItems.remove(value);return true;
        }
    });}
    public String tutorItems() {return reply(()->new br.com.jvsimulados.service.EssayTutorService(database).items());}
    public String tutorFeedback(long id) {return reply(()->new br.com.jvsimulados.service.EssayTutorService(database).feedback(id));}
    public String hasGemini() {return reply(()->!sessionGemini.isEmpty() || !new br.com.jvsimulados.service.IntegrationStore(database).read("gemini").isEmpty());}
    private final java.util.concurrent.atomic.AtomicLong correctionGeneration=new java.util.concurrent.atomic.AtomicLong();
    public String cancelTutorCorrection() {return reply(()->{correctionGeneration.incrementAndGet();return true;});}
    public void tutorCorrect(String token,long id,String criteria,String mirror) {
        String key=tutorKey();
        if(key.isBlank()){async(token,()->Map.of("cancelled",true));return;}
        long generation=correctionGeneration.incrementAndGet();
        asyncOn(tutorWorker,token,()->{
            var attempt=essays.attempt(id);
            if(!"FINISHED".equals(attempt.get("status")))throw new IllegalStateException("Finalize a resposta primeiro.");
            String origin=String.valueOf(attempt.get("source"));
            if(!java.util.Set.of("Autoral demonstrativa","Gerada por IA · revisada pelo usuário").contains(origin))
                throw new IllegalArgumentException("Origem discursiva sem autorização para envio à IA externa.");
            var input=json.createObjectNode();input.put("statement",String.valueOf(attempt.get("statement")));
            input.put("response",String.valueOf(attempt.get("response")));input.set("criteria",json.readTree(criteria));
            input.put("mirror",mirror==null?"":mirror);
            var service=new br.com.jvsimulados.service.EssayTutorService(database);
            var result=service.request(key,service.correctionPrompt(input));
            if(generation!=correctionGeneration.get())return Map.of("cancelled",true);
            int total=service.validateCorrection(input,result);
            var saved=json.createObjectNode();saved.set("feedback",result);saved.put("estimated",total);
            saved.set("criteria",input.get("criteria"));saved.put("mirror",mirror==null?"":mirror);
            service.saveFeedback(id,saved);return saved;
        });
    }
    public String startTutorEssay(String statement) { return reply(() -> {
        for(var prompt:essays.prompts()) if(statement.equals(prompt.get("statement")))
            return essays.attempt(essays.start(((Number)prompt.get("id")).longValue(),45));
        throw new IllegalArgumentException("Salve o exercício no banco primeiro.");
    }); }
    public String essayPrompts() { return reply(essays::prompts); }
    public String essayRubric() { return reply(essays::rubric); }
    public String configureEssayRubric(int technical,int argument,int organization,int clarity) { return reply(() -> {
        essays.configureRubric(technical,argument,organization,clarity);return essays.rubric();
    }); }
    public String essayAttempts() { return reply(essays::attempts); }
    public String startEssay(long promptId,int minutes) { return reply(() -> essays.attempt(essays.start(promptId,minutes))); }
    public String essayAttempt(long id) { return reply(() -> essays.attempt(id)); }
    public String saveEssay(long id,String response) { return reply(() -> {essays.save(id,response);return Map.of("saved",true);}); }
    public String finishEssay(long id,String response) { return reply(() -> {essays.finish(id,response);return essays.attempt(id);}); }
    public String assessEssay(long id,int technical,int argument,int organization,int clarity,String notes) { return reply(() -> {
        essays.assess(id,technical,argument,organization,clarity,notes);return essays.attempt(id);
    }); }
    public String exportEssay(long id,String format) { return reply(() -> {
        if(!"txt".equals(format)&&!"pdf".equals(format))throw new IllegalArgumentException("Formato inválido");
        FileChooser chooser=new FileChooser();chooser.setTitle("Exportar estudo de caso");
        chooser.setInitialFileName("jv-estudo-de-caso-"+id+"."+format);
        chooser.getExtensionFilters().add(new FileChooser.ExtensionFilter(format.equals("txt")?"Texto UTF-8 (*.txt)":"Documento PDF (*.pdf)","*."+format));
        File file=chooser.showSaveDialog(stage);if(file==null)return Map.of("saved",false);
        if("txt".equals(format))Files.writeString(file.toPath(),essays.exportText(id),StandardCharsets.UTF_8,StandardOpenOption.CREATE_NEW);
        else ReportService.writeEssayPdf(file.toPath(),essays.exportText(id));
        return Map.of("saved",true,"name",file.getName());
    }); }
    public String restorePreviousBackup() { return reply(() -> {
        Path previous=database.latestRecoveryBackup();
        if(previous==null)throw new IllegalStateException("Nenhuma cópia anterior disponível.");
        var confirm=new Alert(Alert.AlertType.CONFIRMATION,
            "Substituir os estudos pela última cópia anterior?",ButtonType.CANCEL,ButtonType.OK);
        confirm.initOwner(stage);
        if(confirm.showAndWait().orElse(ButtonType.CANCEL)!=ButtonType.OK)return Map.of("restored",false);
        database.restoreStudyBackup(previous);
        return Map.of("restored",true);
    }); }

    public String restoreStudyBackup() { return reply(() -> {
        FileChooser chooser=new FileChooser();
        chooser.setTitle("Selecionar backup dos estudos");
        chooser.getExtensionFilters().add(new FileChooser.ExtensionFilter("Banco SQLite (*.db)","*.db"));
        File file=chooser.showOpenDialog(stage);
        if(file==null)return Map.of("restored",false);
        var confirm=new Alert(Alert.AlertType.CONFIRMATION,
            "Os estudos atuais serão substituídos. A chave da Quest API será preservada.",
            ButtonType.CANCEL,ButtonType.OK);
        confirm.initOwner(stage);
        if(confirm.showAndWait().orElse(ButtonType.CANCEL)!=ButtonType.OK)return Map.of("restored",false);
        database.restoreStudyBackup(file.toPath());
        return Map.of("restored",true);
    }); }

    public String exportStudyBackup() { return reply(() -> {
        FileChooser chooser=new FileChooser();
        chooser.setTitle("Salvar backup dos estudos");
        chooser.setInitialFileName("jv-estudos-"+java.time.LocalDate.now()+".db");
        chooser.getExtensionFilters().add(new FileChooser.ExtensionFilter("Banco SQLite (*.db)","*.db"));
        File file=chooser.showSaveDialog(stage);
        if(file==null)return Map.of("saved",false);
        database.backupWithoutCredentials(file.toPath());
        return Map.of("saved",true,"name",file.getName());
    }); }

    public String exportResults(String format) { return reply(() -> {
        if(!"csv".equals(format)&&!"pdf".equals(format))throw new IllegalArgumentException("Formato inválido");
        FileChooser chooser=new FileChooser();chooser.setTitle("Exportar resultados de simulados");
        chooser.setInitialFileName("jv-resultados."+format);
        chooser.getExtensionFilters().add(new FileChooser.ExtensionFilter("Relatório "+format.toUpperCase(),"*."+format));
        File file=chooser.showSaveDialog(stage);if(file==null)return Map.of("saved",false);
        if("csv".equals(format))reports.writeCsv(file.toPath());else reports.writePdf(file.toPath());
        return Map.of("saved",true,"name",file.getName());
    }); }

    public String save(long examId, long questionId, int answerIndex, boolean marked) {
        return reply(() -> {
            service.save(examId, questionId, answerIndex < 0 ? null : answerIndex, marked);
            return Map.of("saved", true);
        });
    }

    public String finish(long examId) {
        return reply(() -> {
            service.finish(examId);
            return resultView(service.result(examId));
        });
    }

    public String reload(long examId) { return reply(() -> examView(service.load(examId))); }

    public String result(long examId) { return reply(() -> resultView(service.result(examId))); }

    public String history() { return reply(() -> service.history().stream().map(r -> Map.of(
            "id",r.id(),"finishedAt",r.finishedAt().toString(),"correct",r.correct(),"wrong",r.wrong(),
            "blank",r.blank(),"voided",r.voided(),"percent",r.percent(),"weightedPercent",r.weightedPercent(),
            "usedSeconds",r.usedSeconds())).toList()); }

    public String onlineHistory() { return reply(() -> {
        var rows=new java.util.ArrayList<java.util.Map<String,Object>>();
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT id,finished_at,used_seconds,correct_count,question_count FROM online_sessions ORDER BY finished_at DESC");ResultSet rs=p.executeQuery()){
            while(rs.next())rows.add(Map.of("id",rs.getLong(1),"finishedAt",rs.getString(2),"usedSeconds",rs.getInt(3),"correct",rs.getInt(4),"total",rs.getInt(5)));
        }
        return rows;
    }); }

    public String stats() { return reply(service::stats); }

    private void async(String token, Callable<Object> action) {
        asyncOn(worker,token,action);
    }
    private void asyncOn(ExecutorService executor,String token,Callable<Object> action) {
        executor.submit(() -> {
            String response=reply(action);
            Platform.runLater(() -> {
                try { engine.executeScript("window.onAsyncResult("+json.writeValueAsString(token)+","+json.writeValueAsString(response)+")"); }
                catch(Exception ignored) { /* UI may have closed. */ }
            });
        });
    }

    public String chooseImportFile() {
        return reply(() -> {
            FileChooser chooser=new FileChooser();chooser.setTitle("Importar questões CSV ou JSON");
            chooser.getExtensionFilters().add(new FileChooser.ExtensionFilter("Questões (*.csv, *.json)","*.csv","*.json"));
            File file=chooser.showOpenDialog(stage);
            if(file==null)return Map.of("selected",false);
            selectedImport=file.toPath();return Map.of("selected",true,"name",file.getName());
        });
    }
    public void previewImport(String token) { async(token,() -> {
        if(selectedImport==null)throw new IllegalStateException("Escolha um arquivo primeiro");
        return importer.preview(selectedImport);
    }); }
    public void previewPoscomp(String token) { async(token,importer::bundledPoscomp); }
    public void previewMmlu(String token,int number) { async(token,()->importer.bundledMmlu(number)); }
    public void saveImport(String token,String draftsJson) { async(token,() ->
            catalog.save(json.readValue(draftsJson,new TypeReference<List<QuestionDraft>>(){}))); }
    public String pendingQuestions() { return reply(catalog::pending); }
    public String authorialQuestions() { return reply(catalog::authorial); }
    public String saveAuthorial(long id,String inputJson) { return reply(() -> {
        AuthorialInput input=json.readValue(inputJson,AuthorialInput.class);
        String video=input.videoUrl()==null?"":input.videoUrl().trim();
        if(!video.isEmpty()){
            URI uri=URI.create(video);String host=uri.getHost()==null?"":uri.getHost().toLowerCase(java.util.Locale.ROOT);
            if(!"https".equals(uri.getScheme())||!java.util.Set.of("youtube.com","www.youtube.com","m.youtube.com","youtu.be").contains(host))
                throw new IllegalArgumentException("Use um link HTTPS do YouTube ou deixe vazio");
        }
        String explanation=input.explanation()==null?"":input.explanation().trim();
        String reference="authorial:"+java.util.UUID.randomUUID();
        QuestionDraft draft=new QuestionDraft(input.subject(),input.topic(),input.statement(),input.options(),input.answerIndex(),
                "Autoral do usuário",reference,"AUTHORIAL",
                null,null,null,null,input.difficulty(),false,null,null,null);
        List<String> errors=catalog.validate(draft);if(!errors.isEmpty())throw new IllegalArgumentException(String.join("; ",errors));
        if(id>0){catalog.updateAuthorial(id,draft);saveAuthorialDetails(id,explanation,video);return Map.of("updated",true);}
        Map<String,Object> saved=catalog.save(List.of(draft));
        if(((Number)saved.get("inserted")).intValue()==1){
            try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT id FROM questions WHERE source_ref=?")){
                p.setString(1,reference);try(ResultSet rs=p.executeQuery()){if(rs.next())saveAuthorialDetails(rs.getLong(1),explanation,video);}
            }
        }
        return saved;
    }); }
    private void saveAuthorialDetails(long id,String explanation,String video) throws Exception {
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("UPDATE questions SET commentary=?,commentary_source=?,video_url=? WHERE id=? AND source_kind='AUTHORIAL'")){
            p.setString(1,explanation);p.setString(2,explanation.isEmpty()?null:"Explicação do autor");p.setString(3,video);p.setLong(4,id);p.executeUpdate();
        }
    }
    public String questionStudyDetails(long id) { return reply(() -> {
        try(Connection c=database.connect();PreparedStatement p=c.prepareStatement("SELECT commentary,video_url FROM questions WHERE id=? AND source_kind<>'API'")){
            p.setLong(1,id);try(ResultSet rs=p.executeQuery()){
                if(!rs.next())throw new IllegalArgumentException("Questão não encontrada");
                return Map.of("explanation",rs.getString(1)==null?"":rs.getString(1),"videoUrl",rs.getString(2)==null?"":rs.getString(2));
            }
        }
    }); }
    public void geminiReview(String token, String value) {
        // Resolve provenance and content from the local database, never from browser text.
        long questionId;
        try {
            var supplied=json.readTree(value);
            questionId=supplied.path("localId").asLong(0);
            if(questionId<=0)throw new IllegalArgumentException("Origem sem autorização para IA externa.");
        } catch(Exception e){async(token,()->{throw new IllegalArgumentException("Origem sem autorização para IA externa. Estude o conceito geral.");});return;}
        String secret=tutorKey();
        if(secret.isBlank()){async(token,()->Map.of("cancelled",true));return;}
        asyncOn(tutorWorker,token,()->{
            var supplied=json.readTree(value);
            if(!supplied.path("authorized").asBoolean(false))
                throw new IllegalArgumentException("Confirme a autorização de uso do conteúdo.");
            var row=br.com.jvsimulados.service.AiReviewOriginPolicy.resolve(database,questionId,supplied.path("selected"));
            String fingerprint=java.util.HexFormat.of().formatHex(java.security.MessageDigest.getInstance("SHA-256")
                .digest((row.path("statement").asText()+json.writeValueAsString(row.path("options"))+
                    row.path("answerIndex").asText()+":"+row.path("selected").asText("-1")).getBytes(StandardCharsets.UTF_8)));
            try(var c=database.connect();var p=c.prepareStatement("SELECT value FROM settings WHERE key=?")){
                p.setString(1,"tutor_review_"+fingerprint);
                try(var r=p.executeQuery()){if(r.next()){
                    String cached=new String(com.sun.jna.platform.win32.Crypt32Util.cryptUnprotectData(
                        java.util.Base64.getDecoder().decode(r.getString(1))),StandardCharsets.UTF_8);
                    return Map.of("text",cached,"cached",true);
                }}
            }
            var options=new java.util.ArrayList<String>();
            for(var o:row.path("options"))options.add(o.asText());
            Integer selected=row.path("selected").isNumber() && row.path("selected").asInt()>=0?row.path("selected").asInt():null;
            String text=new br.com.jvsimulados.service.GeminiReviewService().explain(secret,
                row.path("statement").asText(),options,row.path("answerIndex").asInt(-1),selected);
            try(var c=database.connect();var p=c.prepareStatement("INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)")){
                p.setString(1,"tutor_review_"+fingerprint);
                p.setString(2,java.util.Base64.getEncoder().encodeToString(com.sun.jna.platform.win32.Crypt32Util
                    .cryptProtectData(text.getBytes(StandardCharsets.UTF_8))));p.executeUpdate();
            }
            return Map.of("text",text,"cached",false);
        });
    }
    public String openChatGPT() { return reply(()->{
        Desktop.getDesktop().browse(URI.create("https://chatgpt.com/")); return true;
    }); }
    public String copyReview(String text) { return reply(() -> {
        if(text==null||text.length()>20000)throw new IllegalArgumentException("Texto inválido.");
        var clipboard=java.awt.Toolkit.getDefaultToolkit().getSystemClipboard();
        clipboard.setContents(new java.awt.datatransfer.StringSelection(text),null);
        return true;
    }); }
    public String openStudyVideos(String subject,String topic,String videoUrl) { return reply(() -> {
        URI target;
        if(videoUrl!=null&&!videoUrl.isBlank()){
            target=URI.create(videoUrl);String host=target.getHost()==null?"":target.getHost().toLowerCase(java.util.Locale.ROOT);
            if(!"https".equals(target.getScheme())||!java.util.Set.of("youtube.com","www.youtube.com","m.youtube.com","youtu.be").contains(host))
                throw new IllegalArgumentException("Link de vídeo inválido");
        } else {
            String query=URLEncoder.encode(topic==null||topic.isBlank()?subject+" explicação questões concursos":topic,StandardCharsets.UTF_8);
            target=URI.create("https://www.youtube.com/results?search_query="+query);
        }
        if(!Desktop.isDesktopSupported())throw new IllegalStateException("Navegador não disponível");
        Desktop.getDesktop().browse(target);return Map.of("opened",true);
    }); }
    public String reviewQuestion(long id,int answerIndex,boolean approve) { return reply(() -> {
        catalog.review(id,answerIndex,approve);return Map.of("saved",true);
    }); }
    public String approveReviewed(String json) { return reply(() -> {
        var ids=this.json.readValue(json,new com.fasterxml.jackson.core.type.TypeReference<java.util.Set<Long>>(){});
        if(ids.size()>2000)throw new IllegalArgumentException("Seleção muito grande.");
        return Map.of("approved",catalog.approveReviewed(ids));
    }); }

    public String updateChannel(String value) { return reply(() -> {
        try(var c=database.connect()) {
            if(value!=null && !value.isEmpty()) {
                if(!value.equals("beta")&&!value.equals("stable"))throw new IllegalArgumentException("Canal inválido.");
                try(var p=c.prepareStatement("INSERT INTO settings(key,value) VALUES('update_channel',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value")){p.setString(1,value);p.executeUpdate();}
            }
            try(var p=c.prepareStatement("SELECT value FROM settings WHERE key='update_channel'");var r=p.executeQuery()){return r.next()?r.getString(1):"beta";}
        }
    }); }
    public void checkAppUpdate(String token, String channel) { async(token, () -> Map.of("version", new AppUpdateService().check(!"stable".equals(channel)), "installed",AppUpdateService.VERSION,"channel",channel)); }
    public String openQuestWebsite() { return reply(() -> {
        if(!Desktop.isDesktopSupported()) throw new IllegalStateException("Navegador não disponível");
        Desktop.getDesktop().browse(URI.create("https://quest.api.br/")); return true;
    }); }
    public String openLegalPage() { return reply(() -> {
        if(!Desktop.isDesktopSupported()) throw new IllegalStateException("Navegador não disponível");
        Desktop.getDesktop().browse(URI.create("https://github.com/Jvtopsilva090/jv-simulados/blob/main/TERMS.md")); return true;
    }); }
    private volatile Path downloadedUpdate;
    public void downloadAppUpdate(String token, String channel) { async(token,() -> {
        downloadedUpdate=new AppUpdateService().download(!"stable".equals(channel));
        return Map.of("name",downloadedUpdate.getFileName().toString());
    }); }
    public String installAppUpdate() { return reply(() -> {
        Path file=downloadedUpdate;
        if(file==null||!Files.isRegularFile(file))throw new IllegalStateException("Baixe a atualização primeiro.");
        new ProcessBuilder(file.toAbsolutePath().toString()).start();
        return true;
    }); }
    public String openAppRelease() { return reply(() -> {
        if(!Desktop.isDesktopSupported()) throw new IllegalStateException("Navegador não disponível");
        Desktop.getDesktop().browse(URI.create(AppUpdateService.RELEASE_PAGE)); return true;
    }); }
    public String hasQuestKey() { return reply(credentials::hasKey); }
    public void configureQuestKey(String token) {
        Dialog<String> dialog=new Dialog<>();dialog.setTitle("Quest API Key");dialog.setHeaderText("Guardar chave para este usuário do Windows");
        PasswordField field=new PasswordField();field.setPromptText("qk_...");field.setPrefWidth(320);
        Hyperlink website=new Hyperlink("Criar minha chave no site da Quest API ↗");
        website.setOnAction(event -> {
            try { Desktop.getDesktop().browse(URI.create("https://quest.api.br/")); }
            catch(Exception e) { new Alert(Alert.AlertType.ERROR,"Não foi possível abrir o navegador.").showAndWait(); }
        });
        VBox content=new VBox(9,new Label("Use sua própria conta e assinatura da Quest API. A chave será protegida com Windows DPAPI."),field,website);
        dialog.getDialogPane().setContent(content);dialog.getDialogPane().getButtonTypes().addAll(ButtonType.OK,ButtonType.CANCEL);
        dialog.setResultConverter(button -> button==ButtonType.OK?field.getText():null);
        var value=dialog.showAndWait();field.clear();
        async(token,() -> {
            if(value.isPresent()) {
                String key=value.get().trim();quest.validateKey(key);
                String previous=credentials.hasKey()?credentials.key():"";
                if(!previous.equals(key))credentials.replaceKey(key);
            }
            return Map.of("hasKey",credentials.hasKey());
        });
    }
    public String removeQuestKey() { return reply(() -> {
        Alert dialog=new Alert(Alert.AlertType.CONFIRMATION,"Remover a chave salva neste computador?",ButtonType.YES,ButtonType.NO);
        dialog.setTitle("Remover Quest API Key");
        if(dialog.showAndWait().orElse(ButtonType.NO)==ButtonType.YES){credentials.removeKey();}
        return Map.of("hasKey",credentials.hasKey());
    }); }
    public String saveQuestPending(String value) { return reply(() -> {
        var data=json.readTree(value);
        String previous=credentials.readPrivate("quest_pending");
        if(!previous.isEmpty() && json.readTree(previous).path("startedAt").asLong()!=data.path("startedAt").asLong())
            throw new IllegalStateException("Resolva a correção pendente anterior antes de entregar outro simulado.");
        var rows=data.path("questions");
        if(!rows.isArray()||rows.size()<1||rows.size()>70)throw new IllegalArgumentException("Progresso inválido.");
        var clean=json.createObjectNode();
        clean.set("answers",data.path("answers"));clean.set("marked",data.path("marked"));
        clean.put("startedAt",data.path("startedAt").asLong());clean.put("deadline",data.path("deadline").asLong());
        clean.put("finishedAt",data.path("finishedAt").asLong(System.currentTimeMillis()));
        var out=clean.putArray("questions");
        for(var q:rows){
            if(q.path("local").asBoolean()) {out.add(q);continue;}
            String id=q.path("id").asText();
            if(!id.matches("[A-Za-z0-9_-]{1,100}"))throw new IllegalArgumentException("ID inválido.");
            var row=out.addObject();row.put("id",id);row.put("local",false);
            var options=q.path("options");row.put("count",options.size());
            row.put("trueFalse",options.size()==2&&options.get(0).asText().equalsIgnoreCase("Certo")&&options.get(1).asText().equalsIgnoreCase("Errado"));
        }
        credentials.savePrivate("quest_pending",json.writeValueAsString(clean));return true;
    }); }
    public String readQuestPending() { return reply(() -> credentials.readPrivate("quest_pending")); }
    public String clearQuestPending() { return reply(() -> {credentials.clearPrivate("quest_pending");return true;}); }
    public void questQuota(String token) { async(token,quest::quota); }
    public void questAnswer(String token,String id,String optionsJson) { async(token,() -> {
        var options=json.readValue(optionsJson,new com.fasterxml.jackson.core.type.TypeReference<List<String>>(){});
        return quest.answerFor(id,options);
    }); }
    private boolean containsExternalQuestions(com.fasterxml.jackson.databind.JsonNode session) {
        for (var q:session.path("questions")) if (!q.path("local").asBoolean(false)) return true;
        return false;
    }
    public String saveQuestDraft(String value) { return reply(() -> {
        if(containsExternalQuestions(json.readTree(value))) throw new IllegalArgumentException("Questões externas ficam somente nesta sessão.");
        credentials.saveDraft(value);return true;
    }); }
    public String clearQuestDraft() { return reply(() -> { credentials.clearDraft();return true; }); }
    private com.fasterxml.jackson.databind.node.ArrayNode recentQuestHistory() throws Exception {
        var result=json.createArrayNode();
        var rows=json.readTree(credentials.readHistory());
        long cutoff=System.currentTimeMillis()-java.time.Duration.ofDays(30).toMillis();
        if(rows.isArray())for(var row:rows)if(row.path("startedAt").asLong(0)>=cutoff&&result.size()<10)result.add(row);
        if(rows.isArray()&&rows.size()!=result.size())credentials.saveHistory(json.writeValueAsString(result));
        return result;
    }
    public String saveQuestCompleted(String value) { return reply(() -> {
        var session=json.readTree(value);
        if(!session.path("questions").isArray()||session.path("questions").size()<1||
                session.path("questions").size()>70||session.path("startedAt").asLong(0)<=0)
            throw new IllegalArgumentException("Sessão inválida");
        var rows=recentQuestHistory();
        for(int i=rows.size()-1;i>=0;i--)if(rows.get(i).path("startedAt").asLong()==session.path("startedAt").asLong())rows.remove(i);
        var updated=json.createArrayNode().add(session);
        for(var row:rows)if(updated.size()<10)updated.add(row);
        credentials.saveHistory(json.writeValueAsString(updated));return true;
    }); }
    public void questCompletedHistory(String token) { async(token,() -> {
        return recentQuestHistory();
    }); }
    public void restoreQuestDraft(String token) { async(token,() -> {
        String value=credentials.readDraft();
        if(value.isEmpty())return Map.of();
        var draft=json.readTree(value);
        if(containsExternalQuestions(draft)) return Map.of();
        if(System.currentTimeMillis()-draft.path("startedAt").asLong(0)>java.time.Duration.ofDays(30).toMillis()) {
            credentials.clearDraft();return Map.of();
        }
        quest.quota();
        return draft;
    }); }
    public void questQuote(String token,int count) { async(token,() -> quest.quote(count)); }
    public void questCommonFilters(String token) { async(token,quest::commonFilters); }
    public void questFilter(String token,String type,String search,String subject) { async(token,() -> quest.filter(type,search,subject)); }
    public void questSearch(String token,String criteriaJson) { async(token,() -> {
        QuestApiClient.Search criteria=json.readValue(criteriaJson,QuestApiClient.Search.class);
        var page=quest.search(criteria);
        List<Map<String,Object>> items=new java.util.ArrayList<>();
        for(QuestionDraft draft:page.drafts()) {
            List<String> errors=new java.util.ArrayList<>(catalog.validate(draft));
            // API questions can be played without a key until correction.
            if(draft.answerIndex()==-1)errors.remove("Gabarito não corresponde a uma alternativa");
            if(errors.isEmpty()&&catalog.duplicate(draft))errors.add("Questão duplicada no banco");
            items.add(Map.of("draft",draft,"errors",errors,"attribution",QuestApiClient.attribution(draft),
                    "explanation",QuestApiClient.explanation(draft.rawPayload())));
        }
        Map<String,Object> data=new LinkedHashMap<>();data.put("items",items);data.put("skipped",page.skipped());
        data.put("nextCursor",page.nextCursor());data.put("hasMore",page.hasMore());
        data.put("remainingBefore",page.remainingBefore());data.put("estimatedCredits",page.estimatedCredits());
        return data;
    }); }

    private Map<String,Object> resultView(ExamResult r) {
        Map<String,Object> out = new LinkedHashMap<>();
        out.put("id",r.id()); out.put("startedAt",r.startedAt().toString()); out.put("finishedAt",r.finishedAt().toString());
        out.put("usedSeconds",r.usedSeconds()); out.put("correct",r.correct()); out.put("wrong",r.wrong());
        out.put("blank",r.blank()); out.put("voided",r.voided()); out.put("percent",r.percent());
        out.put("weightedPercent",r.weightedPercent()); out.put("subjects",r.subjects());
        out.put("questions",r.questions().stream().map(q -> {
            Map<String,Object> item = new LinkedHashMap<>(questionView(q.question()));
            item.put("position",q.position()); item.put("selectedIndex",q.selectedIndex());
            item.put("correctIndex",q.correctIndex()); item.put("voided",q.voided());
            item.put("weight",q.weight()); item.put("status",q.status());
            if (q.commentary() != null && q.commentarySource() != null && !q.commentarySource().isBlank()) {
                item.put("commentary",q.commentary()); item.put("commentarySource",q.commentarySource());
            }
            return item;
        }).toList());
        return out;
    }

    private Map<String,Object> examView(Exam exam) {
        Map<String,Object> out = new LinkedHashMap<>();
        out.put("id", exam.id()); out.put("startedAt", exam.startedAt().toString());
        out.put("deadline", exam.deadline().toString()); out.put("status", exam.status());
        out.put("questions", exam.questions().stream().map(this::questionView).toList());
        out.put("answers", exam.answers()); out.put("marked", exam.marked());
        out.put("remainingSeconds", service.remainingSeconds(exam));
        return out;
    }

    private Map<String,Object> questionView(Question q) {
        return Map.of("id", q.id(), "subject", q.subject(), "topic", q.topic(),
                "statement", q.statement(), "options", q.options(), "source", q.source());
    }
}
