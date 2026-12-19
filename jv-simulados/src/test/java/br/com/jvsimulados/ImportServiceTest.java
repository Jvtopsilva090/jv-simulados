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

import static org.junit.jupiter.api.Assertions.*;

class ImportServiceTest {
    @TempDir Path temp;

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
