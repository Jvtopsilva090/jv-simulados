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
