package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.CredentialStore;
import br.com.jvsimulados.service.QuestApiClient;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Path;
import java.sql.Connection;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.*;

class QuestApiClientTest {
    @Test void newContractFetchesAnswerOnlyOnDemandAndNormalizesFilters() throws Exception {
        Database db=new Database(temp.resolve("new-contract.db"));db.migrate();
        CredentialStore secrets=new CredentialStore(db);secrets.saveKey("qk_test_local_only");
        var calls=new java.util.ArrayList<String>();
        var client=new QuestApiClient(secrets,(uri,key)->{
            calls.add(uri.getPath());
            if(uri.getPath().equals("/v2/filtros/questoes/materias"))
                return new QuestApiClient.Reply(200,"{\"data\":{\"items\":[{\"value\":\"Matemática\",\"count\":null}]}}","");
            if(uri.getPath().equals("/v2/questoes/q1/gabarito"))
                return new QuestApiClient.Reply(200,"{\"data\":{\"questao_id\":\"q1\",\"gabarito\":\"E\"}}","");
            throw new AssertionError(uri);
        });
        assertEquals("Matemática",client.filter("materias","Matemática","").path("items").get(0).asText());
        assertEquals(1,client.answerFor("q1",java.util.List.of("Certo","Errado")));
        assertEquals(2,calls.size());
        var raw=new com.fasterxml.jackson.databind.ObjectMapper().readTree(
                "{\"id\":\"q1\",\"enunciado\":\"Item\",\"alternativas\":[{\"letra\":\"C\",\"texto\":\"Certo\"},{\"letra\":\"E\",\"texto\":\"Errado\"}]}");
        assertEquals(-1,QuestApiClient.convert(raw).answerIndex());
    }
    @TempDir Path temp;

    @Test void draftIsProtectedAndCanBeRemoved() throws Exception {
        var db=new Database(temp.resolve("draft.db"));db.migrate();
        var store=new CredentialStore(db);
        String draft="{\"version\":1,\"questions\":[{\"statement\":\"Texto privado de teste\"}]}";
        store.saveDraft(draft);
        assertEquals(draft,store.readDraft());
        try(var c=db.connect();var s=c.createStatement();var r=s.executeQuery("SELECT value FROM settings WHERE key='quest_exam_dpapi'")) {
            assertTrue(r.next());assertFalse(r.getString(1).contains("Texto privado de teste"));
        }
        store.clearDraft();assertEquals("",store.readDraft());
        store.saveHistory("[{\"startedAt\":1}]");
        assertEquals("[{\"startedAt\":1}]",store.readHistory());
        store.clearHistory();assertEquals("[]",store.readHistory());
    }

    @Test void validatesCandidateWithoutReplacingStoredKeyOrBuyingQuestions() throws Exception {
        Database db=new Database(temp.resolve("keys.db"));db.migrate();
        CredentialStore store=new CredentialStore(db);store.saveKey("qk_existing_test_key");
        QuestApiClient client=new QuestApiClient(store,(uri,key)->{
            assertEquals("/quota",uri.getPath());assertEquals("qk_candidate_test_key",key);
            return new QuestApiClient.Reply(401,"","");
        });
        assertThrows(IllegalStateException.class,()->client.validateKey("qk_candidate_test_key"));
        assertEquals("qk_existing_test_key",store.key());
        assertThrows(IllegalArgumentException.class,()->client.validateKey("short"));
    }

    @Test void replacingKeyPreservesProtectedStudySessions() throws Exception {
        var db = new Database(temp.resolve("rotation.db"));
        db.migrate();
        var store = new CredentialStore(db);
        store.saveKey("qk_old_test_key");
        store.saveDraft("{\"version\":1}");
        store.saveHistory("[]");
        store.replaceKey("qk_new_test_key");
        assertEquals("qk_new_test_key", store.key());
        assertEquals("{\"version\":1}", store.readDraft());
        assertEquals("[]", store.readHistory());
    }

    @Test void distinguishesNetworkBlockFromPlanAndInactiveSubscription() throws Exception {
        Database db=new Database(temp.resolve("errors.db"));db.migrate();
        var store=new CredentialStore(db);
        var blocked=new QuestApiClient(store,(uri,key)->new QuestApiClient.Reply(403,"Forbidden",""));
        var plan=new QuestApiClient(store,(uri,key)->new QuestApiClient.Reply(403,"{\"message\":\"Forbidden\"}",""));
        var inactive=new QuestApiClient(store,(uri,key)->new QuestApiClient.Reply(402,"{}",""));
        assertTrue(assertThrows(IllegalStateException.class,()->blocked.validateKey("qk_candidate_test_key")).getMessage().contains("servidor ou pela rede"));
        assertTrue(assertThrows(IllegalStateException.class,()->plan.validateKey("qk_candidate_test_key")).getMessage().contains("plano"));
        assertTrue(assertThrows(IllegalStateException.class,()->inactive.validateKey("qk_candidate_test_key")).getMessage().contains("assinatura"));
    }

    @Test void quotaCapsSearchAndParsesOfficialAnswersWithoutHtml() throws Exception {
        Database db=new Database(temp.resolve("quest.db"));db.migrate();CredentialStore secrets=new CredentialStore(db);
        secrets.saveKey("qk_test_local_only");assertEquals("qk_test_local_only",secrets.key());
        try(Connection c=db.connect();var p=c.prepareStatement("SELECT value FROM settings WHERE key='quest_api_key_dpapi'");var rs=p.executeQuery()) {
            assertTrue(rs.next());assertFalse(rs.getString(1).contains("qk_test_local_only"));
        }
        AtomicInteger paidCalls=new AtomicInteger();
        QuestApiClient.Transport fake=(uri,key)->{
            assertEquals("qk_test_local_only",key);
            if(uri.getPath().equals("/quota"))return new QuestApiClient.Reply(200,"{\"data\":{\"remaining\":12,\"unlimited\":false}}","");
            if(uri.getPath().equals("/billing/pricing"))return new QuestApiClient.Reply(200,"{\"data\":{\"questionCredits\":3,\"answerMultiplier\":2}}","");
            if(uri.getPath().equals("/v2/questoes")) {
                paidCalls.incrementAndGet();String query=uri.getRawQuery();
                assertTrue(query.contains("banca=FCC"));assertTrue(query.contains("tem_gabarito=true"));
                assertTrue(query.contains("include_gabarito=false"));assertTrue(query.contains("anulada=false"));
                assertTrue(query.contains("per_page=2"));assertTrue(query.contains("after_id=old-cursor"));
                return new QuestApiClient.Reply(200,"{\"data\":{\"items\":[{\"id\":\"q5\",\"enunciado\":\"<p>Qual é <b>cinco</b>?</p>\",\"alternativas\":[{\"letra\":\"A\",\"texto\":\"1\"},{\"letra\":\"B\",\"texto\":\"2\"},{\"letra\":\"C\",\"texto\":\"3\"},{\"letra\":\"D\",\"texto\":\"4\"},{\"letra\":\"E\",\"texto\":\"5\"}],\"gabarito\":\"E\",\"anulada\":false,\"provas\":[{\"banca\":\"FCC\",\"ano\":\"2026\",\"orgao\":\"Órgão\"}],\"classificacao\":{\"materia\":\"Matemática\",\"assunto\":\"Números\"}},{\"id\":\"bad\",\"anulada\":true}],\"has_more\":true,\"next_cursor\":\"q5\"}}","");
            }
            throw new AssertionError(uri);
        };
        QuestApiClient client=new QuestApiClient(secrets,fake);
        var result=client.search(new QuestApiClient.Search("FCC","Matemática","Números","2026",null,"old-cursor",20));
        assertEquals(1,paidCalls.get());assertEquals(1,result.drafts().size());assertEquals(1,result.skipped().size());
        assertEquals("Qual é cinco?",result.drafts().getFirst().statement());
        assertEquals(4,result.drafts().getFirst().answerIndex());
        assertEquals("FCC",result.drafts().getFirst().board());assertEquals("quest-api:q5",result.drafts().getFirst().sourceRef());
        assertEquals(12,result.estimatedCredits());assertEquals("q5",result.nextCursor());
    }

    @Test void attributionIsPlainTextAndPreservesSourceFields() throws Exception {
        var draft=new br.com.jvsimulados.domain.QuestionDraft("","","",java.util.List.of(),0,
                "Quest API","quest-api:q","API",null,null,null,null,null,false,"q","A",
                "{\"fonte\":\"<p>Prova</p>\",\"autoria\":\"Banca\",\"licenca\":\"Licença\"}");
        assertEquals("Prova · Banca · Licença",QuestApiClient.attribution(draft));
    }

    @Test void noCreditsPreventsPaidCall() throws Exception {
        Database db=new Database(temp.resolve("empty.db"));db.migrate();CredentialStore secrets=new CredentialStore(db);secrets.saveKey("qk_test");
        AtomicInteger calls=new AtomicInteger();QuestApiClient client=new QuestApiClient(secrets,(uri,key)->{
            calls.incrementAndGet();return new QuestApiClient.Reply(200,"{\"data\":{\"remaining\":0,\"unlimited\":false}}","");
        });
        assertThrows(IllegalStateException.class,()->client.search(new QuestApiClient.Search("FCC",null,null,null,null,null,10)));
        assertEquals(1,calls.get());
    }
}
