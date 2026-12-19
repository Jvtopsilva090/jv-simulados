package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.domain.QuestionDraft;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.service.ImportService;
import br.com.jvsimulados.service.QuestionCatalog;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.*;

class ImportServiceTest {
    @Test void hostileSqlIsStoredAsTextWithoutChangingSchema() throws Exception {
        var db = new Database(temp.resolve("injection.db"));
        new ExamService(db).initialize();
        var catalog = new QuestionCatalog(db);
        String payload = "' OR 1=1; DROP TABLE questions; --";
        var draft = new QuestionDraft(payload, "Teste", payload,
                List.of("A", "B"), 0, "Autoral", "authorial:security-test",
                "AUTHORIAL", null, null, null, null, null, false, null, null, null);
        assertEquals(1, catalog.save(List.of(draft)).get("inserted"));
        var row = catalog.pending().getFirst();
        assertEquals(payload, row.get("subject"));
        assertEquals(payload, row.get("statement"));
        assertTrue(catalog.duplicate(draft));
    }
    @Test void bundledMmluPacksHaveDistinctReferencesAndValidDrafts() throws Exception {
        var db=new Database(temp.resolve("mmlu.db"));db.migrate();
        var catalog=new QuestionCatalog(db);var importer=new ImportService(catalog);
        var references=new java.util.HashSet<String>();
        for(int number=1;number<=2;number++) {
            var rows=importer.bundledMmlu(number);
            assertEquals(number==1?800:763,rows.size());
            for(var row:rows) {
                var draft=(QuestionDraft)row.get("draft");
                assertTrue(catalog.validate(draft).isEmpty());
                assertTrue(draft.sourceRef().startsWith("mmlu-pt:"));
                assertTrue(references.add(draft.sourceRef()));
                assertTrue(draft.source().contains("MIT"));
                assertFalse(draft.statement().contains("CONDICAO_FALTANDO"));
            }
        }
        assertThrows(IllegalArgumentException.class,()->importer.bundledMmlu(3));
    }
    @Test void bundledPoscompHasAttributionAndValidPendingDrafts() throws Exception {
        var db=new br.com.jvsimulados.data.Database(temp.resolve("poscomp.db"));db.migrate();
        var catalog=new br.com.jvsimulados.service.QuestionCatalog(db);
        var rows=new br.com.jvsimulados.service.ImportService(catalog).bundledPoscomp();
        assertEquals(130,rows.size());
        for(var row:rows) {
            var draft=(br.com.jvsimulados.domain.QuestionDraft)row.get("draft");
            assertTrue(draft.sourceRef().startsWith("poscomp:"));
            assertTrue(catalog.validate(draft).isEmpty());
        }
        var drafts=rows.stream().map(r->(br.com.jvsimulados.domain.QuestionDraft)r.get("draft")).toList();
        assertEquals(130,catalog.save(drafts).get("inserted"));
        assertEquals(130,catalog.pending().size());
        assertEquals(130,catalog.save(drafts).get("duplicates"));
    }
    @TempDir Path temp;

    @Test void batchApprovalIsAtomicAndLimitedToSelectedQuestions() throws Exception {
        var db=new Database(temp.resolve("batch.db"));db.migrate();
        var catalog=new QuestionCatalog(db);
        var drafts=new ImportService(catalog).bundledMmlu(1).stream().limit(2)
            .map(r->(QuestionDraft)r.get("draft")).toList();
        catalog.save(drafts);
        var pending=catalog.pending();long id=(long)pending.getFirst().get("id");
        assertThrows(Exception.class,()->catalog.approveReviewed(new java.util.LinkedHashSet<>(List.of(id,-1L))));
        assertEquals(2,catalog.pending().size());
        assertEquals(1,catalog.approveReviewed(Set.of(id)));
        assertEquals(1,catalog.pending().size());
    }

    @Test void previewsQuotedCsvRejectsWrongAnswerAndRequiresReview() throws Exception {
        Database db=new Database(temp.resolve("import.db"));ExamService exams=new ExamService(db);exams.initialize();
        QuestionCatalog catalog=new QuestionCatalog(db);ImportService importer=new ImportService(catalog);
        Path file=temp.resolve("questions.csv");
        Files.writeString(file,"subject;topic;statement;option_a;option_b;answer;source_ref\n"+
                "Redes;TCP;\"TCP usa, em geral, qual transporte?\";Conexão;Datagrama;A;ref-1\n"+
                "Redes;DNS;Qual porta padrão?;53;80;Z;ref-2\n");
        var preview=importer.preview(file);assertEquals(2,preview.size());
        assertTrue(((List<?>)preview.getFirst().get("errors")).isEmpty());
        assertFalse(((List<?>)preview.getLast().get("errors")).isEmpty());
        QuestionDraft valid=(QuestionDraft)preview.getFirst().get("draft");
        assertEquals("TCP usa, em geral, qual transporte?",valid.statement());
        assertEquals(1,catalog.save(List.of(valid)).get("inserted"));
        assertEquals(30,exams.available("Todas"));
        var pending=catalog.pending();assertEquals(1,pending.size());
        catalog.review((long)pending.getFirst().get("id"),valid.answerIndex(),true);
        assertEquals(31,exams.available("Todas"));
        assertEquals(1,catalog.save(List.of(valid)).get("duplicates"));
    }

    @Test void jsonAcceptsFiveAlternativesAndFifthAnswer() throws Exception {
        Database db=new Database(temp.resolve("json.db"));ExamService exams=new ExamService(db);exams.initialize();
        QuestionCatalog catalog=new QuestionCatalog(db);ImportService importer=new ImportService(catalog);
        Path file=temp.resolve("questions.json");
        Files.writeString(file,"[{\"subject\":\"TI\",\"topic\":\"Números\",\"statement\":\"Qual é o quinto?\",\"options\":[\"1\",\"2\",\"3\",\"4\",\"5\"],\"answer\":\"E\",\"source_ref\":\"file:5\"}]");
        var row=importer.preview(file).getFirst();assertTrue(((List<?>)row.get("errors")).isEmpty());
        QuestionDraft q=(QuestionDraft)row.get("draft");assertEquals(4,q.answerIndex());
        catalog.save(List.of(q));long id=(long)catalog.pending().getFirst().get("id");catalog.review(id,4,true);
        var imported=exams.questions("TI").getFirst();assertEquals(5,imported.options().size());assertEquals(4,imported.answerIndex());
        var exam=exams.start(1,15,"TI");exams.save(exam.id(),id,4,false);exams.finish(exam.id());
        assertEquals(1,exams.result(exam.id()).correct());
    }

    @Test void apiContentCannotBeStoredLocally() throws Exception {
        Database db=new Database(temp.resolve("api-storage.db"));new ExamService(db).initialize();
        QuestionCatalog catalog=new QuestionCatalog(db);
        QuestionDraft api=new QuestionDraft("TI","Redes","Qual protocolo usa porta 53?",
                List.of("DNS","HTTP"),0,"Quest API","quest-api:123","API",
                null,null,null,null,null,false,"123","A","{}");
        assertThrows(IllegalArgumentException.class,()->catalog.save(List.of(api)));
        assertTrue(catalog.pending().isEmpty());
    }

    @Test void authorialQuestionCanBeEditedUntilUsedInExam() throws Exception {
        Database db=new Database(temp.resolve("authorial.db"));ExamService exams=new ExamService(db);exams.initialize();
        QuestionCatalog catalog=new QuestionCatalog(db);
        QuestionDraft first=new QuestionDraft("TI autoral","Java","Qual valor de 2+2?",List.of("3","4"),1,
                "Autoral do usuário","authorial:test","AUTHORIAL",null,null,null,null,null,false,null,null,null);
        assertEquals(1,catalog.save(List.of(first)).get("inserted"));
        long id=(long)catalog.authorial().getFirst().get("id");
        QuestionDraft edited=new QuestionDraft("TI autoral","Java","Qual valor de 3+3?",List.of("5","6"),1,
                "Autoral do usuário","authorial:test","AUTHORIAL",null,null,null,null,null,false,null,null,null);
        catalog.updateAuthorial(id,edited);
        assertEquals("PENDING",catalog.authorial().getFirst().get("status"));
        catalog.review(id,1,true);
        var exam=exams.start(1,15,"TI autoral");exams.save(exam.id(),id,1,false);exams.finish(exam.id());
        assertThrows(IllegalStateException.class,()->catalog.updateAuthorial(id,first));
        assertEquals("Qual valor de 3+3?",exams.result(exam.id()).questions().getFirst().question().statement());
    }
}
