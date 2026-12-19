package br.com.jvsimulados.service;

import br.com.jvsimulados.domain.QuestionDraft;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import org.jsoup.Jsoup;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;

public final class ImportService {
    private static final ObjectMapper JSON = new ObjectMapper();
    private final QuestionCatalog catalog;
    public ImportService(QuestionCatalog catalog) { this.catalog = catalog; }

    public List<Map<String,Object>> preview(Path file) throws Exception {
        if (Files.size(file) > 5_000_000) throw new IllegalArgumentException("Arquivo maior que 5 MB");
        String name = file.getFileName().toString();
        String content = Files.readString(file, StandardCharsets.UTF_8).replaceFirst("^\\uFEFF", "");
        return previewContent(content,name);
    }
    public List<Map<String,Object>> bundledPoscomp() throws Exception {
        try(var input=ImportService.class.getResourceAsStream("/poscomp.json")) {
            if(input==null)throw new IllegalStateException("Pacote POSCOMP ausente");
            return previewContent(new String(input.readAllBytes(),StandardCharsets.UTF_8),"poscomp.json");
        }
    }
    public List<Map<String,Object>> bundledMmlu(int number) throws Exception {
        if(number<1||number>2)throw new IllegalArgumentException("Pacote MMLU inválido");
        String name="mmlu-"+number+".json";
        try(var input=ImportService.class.getResourceAsStream("/"+name)) {
            if(input==null)throw new IllegalStateException("Pacote MMLU ausente");
            return previewContent(new String(input.readAllBytes(),StandardCharsets.UTF_8),name);
        }
    }
    private List<Map<String,Object>> previewContent(String content,String name) throws Exception {
        List<JsonNode> rows = name.toLowerCase(Locale.ROOT).endsWith(".json") ? jsonRows(content) : csvRows(content);
        if (rows.size() > 1000) throw new IllegalArgumentException("Importe até 1000 registros por arquivo");
        List<Map<String,Object>> result = new ArrayList<>();
        for (int i=0;i<rows.size();i++) {
            QuestionDraft draft = draft(rows.get(i),name,i+1);
            List<String> errors = new ArrayList<>(catalog.validate(draft));
            if (!name.startsWith("mmlu-") && errors.isEmpty() && catalog.duplicate(draft)) errors.add("Questão duplicada no banco");
            Map<String,Object> item = new LinkedHashMap<>();
            item.put("row",i+1); item.put("draft",draft); item.put("errors",errors); result.add(item);
        }
        return result;
    }

    private static List<JsonNode> jsonRows(String content) throws Exception {
        JsonNode root = JSON.readTree(content);
        if (root.isObject()) root = root.path("questions");
        if (!root.isArray()) throw new IllegalArgumentException("JSON deve ser uma lista ou conter 'questions'");
        List<JsonNode> rows = new ArrayList<>(); root.forEach(rows::add); return rows;
    }

    private static List<JsonNode> csvRows(String content) {
        char delimiter = content.lines().findFirst().orElse("").contains(";") ? ';' : ',';
        List<List<String>> table = parseCsv(content,delimiter);
        if (table.isEmpty()) throw new IllegalArgumentException("CSV vazio");
        List<String> headers = table.getFirst().stream().map(s -> s.trim().toLowerCase(Locale.ROOT).replace(' ','_')).toList();
        List<JsonNode> out = new ArrayList<>();
        for (int i=1;i<table.size();i++) {
            List<String> values=table.get(i); if(values.stream().allMatch(String::isBlank))continue;
            ObjectNode row=JSON.createObjectNode();
            for(int j=0;j<Math.min(headers.size(),values.size());j++)row.put(headers.get(j),values.get(j));
            out.add(row);
        }
        return out;
    }

    static List<List<String>> parseCsv(String content, char delimiter) {
        List<List<String>> rows=new ArrayList<>();List<String> row=new ArrayList<>();StringBuilder cell=new StringBuilder();boolean quoted=false;
        for(int i=0;i<content.length();i++) {
            char ch=content.charAt(i);
            if(ch=='"') { if(quoted && i+1<content.length() && content.charAt(i+1)=='"'){cell.append('"');i++;}else quoted=!quoted; }
            else if(ch==delimiter && !quoted){row.add(cell.toString());cell.setLength(0);}
            else if((ch=='\n'||ch=='\r')&&!quoted){if(ch=='\r'&&i+1<content.length()&&content.charAt(i+1)=='\n')i++;row.add(cell.toString());cell.setLength(0);rows.add(row);row=new ArrayList<>();}
            else cell.append(ch);
        }
        if(quoted)throw new IllegalArgumentException("Aspas não fechadas no CSV");
        if(cell.length()>0||!row.isEmpty()){row.add(cell.toString());rows.add(row);}
        return rows;
    }

    private static String field(JsonNode row,String... names) {
        for(String name:names){JsonNode value=row.path(name);if(!value.isMissingNode()&&!value.isNull())return value.asText().trim();}
        return "";
    }
    private static String clean(String value) { return Jsoup.parseBodyFragment(value).text().trim(); }
    private static String nullable(String value) { return value.isBlank()?null:value; }
    private static QuestionDraft draft(JsonNode row,String filename,int number) {
        boolean plainText=filename.equals("mmlu-1.json")||filename.equals("mmlu-2.json");
        String subject=clean(field(row,"subject","disciplina","materia"));
        String topic=clean(field(row,"topic","assunto"));
        String statement=plainText?field(row,"statement","enunciado","pergunta"):clean(field(row,"statement","enunciado","pergunta"));
        List<String> options=new ArrayList<>();JsonNode array=row.path("options");if(!array.isArray())array=row.path("alternativas");
        if(array.isArray())for(JsonNode node:array) {
            String value=node.isObject()?field(node,"text","texto"):node.asText();
            options.add(plainText?value.trim():clean(value));
        }
        else for(char letter='a';letter<='j';letter++){String option=field(row,"option_"+letter,"alternativa_"+letter,String.valueOf(letter));if(!option.isBlank())options.add(clean(option));}
        String answer=field(row,"answer","gabarito","correct_index","answerIndex");
        int answerIndex=-1;
        try { answerIndex=answer.matches("[A-Ja-j]")?Character.toUpperCase(answer.charAt(0))-'A':Integer.parseInt(answer); }
        catch(Exception ignored) {}
        Integer difficulty=null;try{String text=field(row,"difficulty","dificuldade");if(!text.isBlank())difficulty=Integer.parseInt(text);}catch(Exception ignored){difficulty=0;}
        String source=field(row,"source","origem");if(source.isBlank())source="Arquivo local: "+filename;
        String reference=field(row,"source_ref","sourceRef","referencia","reference");if(reference.isBlank())reference="import:"+filename+":"+number;
        return new QuestionDraft(subject,topic,statement,options,answerIndex,source,reference,"IMPORT",
                nullable(field(row,"year","ano")),nullable(field(row,"board","banca")),nullable(field(row,"agency","orgao")),
                nullable(field(row,"role","cargo")),difficulty,false,nullable(field(row,"external_id","id")),
                nullable(answer),row.toString());
    }
}
