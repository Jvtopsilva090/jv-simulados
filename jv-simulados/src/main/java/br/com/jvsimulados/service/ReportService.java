package br.com.jvsimulados.service;

import br.com.jvsimulados.domain.ExamResult;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType0Font;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;

/** Exports result summaries only; API question content is never exported. */
public final class ReportService {
    private static final DateTimeFormatter DATE=DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm")
            .withZone(ZoneId.of("America/Sao_Paulo"));
    private final ExamService exams;
    public ReportService(ExamService exams){this.exams=exams;}

    public record Online(long id, java.time.Instant finished, int seconds, int correct, int total, Integer wrong, Integer blank) {}
    private List<Online> online() throws Exception { return exams.onlineSummaries(); }
    public String csv() throws Exception {
        StringBuilder out=new StringBuilder("\uFEFFID;Data;Acertos;Erros;Em branco;Anuladas;Aproveitamento (%);Ponderado (%);Tempo (s)\r\n");
        for(ExamResult result:exams.history()){
            out.append(result.id()).append(';').append(DATE.format(result.finishedAt())).append(';')
                    .append(result.correct()).append(';').append(result.wrong()).append(';')
                    .append(result.blank()).append(';').append(result.voided()).append(';')
                    .append(decimal(result.percent())).append(';').append(decimal(result.weightedPercent())).append(';')
                    .append(result.usedSeconds()).append("\r\n");
        }
        for(Online r:online()){
            out.append("Quest-").append(r.id()).append(';').append(DATE.format(r.finished())).append(';')
                .append(r.correct()).append(';').append(r.wrong()==null?"":r.wrong()).append(';').append(r.blank()==null?"":r.blank()).append(";0;")
                .append(decimal(r.total()==0?0:r.correct()*100.0/r.total())).append(";;").append(r.seconds()).append("\r\n");
        }
        return out.toString();
    }
    public void writeCsv(Path file) throws Exception {
        Files.writeString(file,csv(),StandardCharsets.UTF_8,StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE);
    }
    public void writePdf(Path file) throws Exception {
        List<ExamResult> history=exams.history();
        List<Online> online=online();
        Path fontFile=Path.of(System.getenv().getOrDefault("WINDIR","C:\\Windows"),"Fonts","arial.ttf");
        if(!Files.isRegularFile(fontFile))throw new IOException("Fonte Arial do Windows não encontrada para gerar PDF");
        try(PDDocument document=new PDDocument()){
            PDType0Font font=PDType0Font.load(document,fontFile.toFile());
            int pageNumber=0,index=0,onlineIndex=0;
            do {
                PDPage page=new PDPage(PDRectangle.A4);document.addPage(page);pageNumber++;
                try(PDPageContentStream stream=new PDPageContentStream(document,page)){
                    float y=790;
                    line(stream,font,16,45,y,"J.V. Simulados — Relatório de resultados");y-=26;
                    line(stream,font,10,45,y,"TCE-GO 2027 • Pontuação ponderada é uma estimativa de treino");y-=24;
                    line(stream,font,10,45,y,"Página "+pageNumber+" • "+(history.size()+online.size())+" simulados entregues");y-=30;
                    if(history.isEmpty()&&online.isEmpty())line(stream,font,11,45,y,"Nenhum simulado entregue até agora.");
                    while(index<history.size()&&y>70){
                        ExamResult r=history.get(index++);
                        line(stream,font,11,45,y,"Simulado #"+r.id()+" • "+DATE.format(r.finishedAt()));y-=17;
                        line(stream,font,9,60,y,"Acertos: "+r.correct()+"   Erros: "+r.wrong()+"   Em branco: "+r.blank()+"   Anuladas: "+r.voided());y-=15;
                        line(stream,font,9,60,y,"Aproveitamento: "+decimal(r.percent())+"%   Ponderado: "+decimal(r.weightedPercent())+"%   Tempo: "+r.usedSeconds()/60+" min");y-=28;
                    }
                    while(index>=history.size()&&onlineIndex<online.size()&&y>70){
                        Online r=online.get(onlineIndex++);
                        line(stream,font,11,45,y,"Quest API #"+r.id()+" • "+DATE.format(r.finished()));y-=17;
                        line(stream,font,9,60,y,"Acertos: "+r.correct()+"   Erros: "+(r.wrong()==null?"n/d":r.wrong())+"   Em branco: "+(r.blank()==null?"n/d":r.blank())+"   Total: "+r.total()+"   Tempo: "+r.seconds()/60+" min");y-=28;
                    }
                }
            }while(index<history.size()||onlineIndex<online.size());
            boolean created=false;
            try(OutputStream out=Files.newOutputStream(file,StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE)){
                created=true;
                document.save(out);
            }catch(Exception e){if(created)Files.deleteIfExists(file);throw e;}
        }
    }
    public static void writeEssayPdf(Path file,String content) throws Exception {
        Path fontFile=Path.of(System.getenv().getOrDefault("WINDIR","C:\\Windows"),"Fonts","arial.ttf");
        if(!Files.isRegularFile(fontFile))throw new IOException("Fonte Arial do Windows não encontrada para gerar PDF");
        try(PDDocument document=new PDDocument()){
            PDType0Font font=PDType0Font.load(document,fontFile.toFile());
            float y=0;
            for(String paragraph:content.replace("\r\n","\n").split("\n",-1)){
                // Long user text is wrapped at word boundaries to fit an A4 page.
                if(paragraph.isEmpty())paragraph=" ";
                while(!paragraph.isEmpty()){
                    int length=Math.min(paragraph.length(),150);
                    while(length>1 && font.getStringWidth(paragraph.substring(0,length))/1000f*10>500)length--;
                    if(length<paragraph.length()){
                        int space=paragraph.lastIndexOf(' ',length);
                        if(space>0)length=space;
                    }
                    String segment=paragraph.substring(0,length);
                    if(document.getNumberOfPages()==0 || y<55){document.addPage(new PDPage(PDRectangle.A4));y=790;}
                    try(PDPageContentStream stream=new PDPageContentStream(document,document.getPage(document.getNumberOfPages()-1),PDPageContentStream.AppendMode.APPEND,true)){
                        line(stream,font,10,45,y,segment);
                    }
                    y-=15;
                    paragraph=paragraph.substring(length).stripLeading();
                }
            }
            boolean created=false;
            try(OutputStream out=Files.newOutputStream(file,StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE)){
                created=true;document.save(out);
            }catch(Exception e){if(created)Files.deleteIfExists(file);throw e;}
        }
    }
    private static String decimal(double value){return String.format(Locale.forLanguageTag("pt-BR"),"%.1f",value);}
    private static void line(PDPageContentStream stream,PDType0Font font,float size,float x,float y,String text) throws IOException {
        stream.beginText();stream.setFont(font,size);stream.newLineAtOffset(x,y);stream.showText(text);stream.endText();
    }
}
