package br.com.jvsimulados;

import br.com.jvsimulados.data.Database;
import br.com.jvsimulados.service.ExamService;
import br.com.jvsimulados.service.ReportService;
import org.apache.pdfbox.Loader;
import org.apache.pdfbox.text.PDFTextStripper;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.nio.file.Files;
import java.nio.file.Path;

import static org.junit.jupiter.api.Assertions.*;

class ReportServiceTest {
    @TempDir Path temp;

    @Test void exportsReadableResultsWithoutOverwritingFiles() throws Exception {
        Database db=new Database(temp.resolve("reports.db"));ExamService exams=new ExamService(db);exams.initialize();
        var attempt=exams.start(1,15,"Todas");var question=attempt.questions().getFirst();
        exams.save(attempt.id(),question.id(),question.answerIndex(),false);exams.finish(attempt.id());
        ReportService reports=new ReportService(exams);
        Path csv=temp.resolve("results.csv");reports.writeCsv(csv);
        String text=Files.readString(csv);assertTrue(text.contains("Aproveitamento (%)"));
        assertTrue(text.contains("100,0"));
        byte[] original=Files.readAllBytes(csv);
        assertThrows(java.nio.file.FileAlreadyExistsException.class,()->reports.writeCsv(csv));
        assertArrayEquals(original,Files.readAllBytes(csv));
        Path pdf=temp.resolve("results.pdf");reports.writePdf(pdf);
        assertTrue(Files.size(pdf)>1000);
        try(var document=Loader.loadPDF(pdf.toFile())){
            String extracted=new PDFTextStripper().getText(document);
            assertTrue(extracted.contains("J.V. Simulados"));
            assertTrue(extracted.contains("Simulado #"+attempt.id()));
        }
        byte[] originalPdf=Files.readAllBytes(pdf);
        assertThrows(java.nio.file.FileAlreadyExistsException.class,()->reports.writePdf(pdf));
        assertArrayEquals(originalPdf,Files.readAllBytes(pdf));
    }
    @Test void onlineSummariesAppearInStatisticsAndExports() throws Exception {
        Database db=new Database(temp.resolve("online.db"));ExamService exams=new ExamService(db);exams.initialize();
        try(var c=db.connect();var p=c.prepareStatement("INSERT INTO online_sessions(finished_at,used_seconds,correct_count,question_count) VALUES(?,?,?,?)")){
            p.setString(1,"2026-12-24T19:00:00Z");p.setInt(2,120);p.setInt(3,6);p.setInt(4,9);p.executeUpdate();
            try(var m=c.prepareStatement("INSERT INTO online_result_metrics VALUES(?,?,?,?)")){
                m.setString(1,"2026-12-24T19:00:00Z");m.setInt(2,2);m.setInt(3,1);m.setString(4,"{\"Redes\":[6,9]}");m.executeUpdate();
            }
        }
        var stats=exams.stats();
        assertEquals(1,stats.get("exams"));assertEquals(6,stats.get("correct"));
        assertEquals(2,stats.get("wrong"));assertEquals(1,stats.get("blank"));
        assertEquals(120L,stats.get("studySeconds"));
        ReportService report=new ReportService(exams);
        assertTrue(report.csv().contains("Quest-"));
        Path pdf=temp.resolve("online.pdf");report.writePdf(pdf);
        try(var document=Loader.loadPDF(pdf.toFile())){
            assertTrue(new PDFTextStripper().getText(document).contains("Quest API"));
        }
    }
    @Test void exportsLongEssayAcrossPages() throws Exception {
        String content="J.V. Simulados — Estudo de caso\nEnunciado\n"+"Resposta técnica com acentuação e análise. ".repeat(300);
        Path pdf=temp.resolve("essay.pdf");ReportService.writeEssayPdf(pdf,content);
        try(var document=Loader.loadPDF(pdf.toFile())){
            assertTrue(document.getNumberOfPages()>1);
            String extracted=new PDFTextStripper().getText(document);
            assertTrue(extracted.contains("Resposta técnica"));
            assertTrue(extracted.contains("análise"));
        }
    }
}
