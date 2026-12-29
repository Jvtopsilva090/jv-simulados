package br.com.jvsimulados.service;

import br.com.jvsimulados.domain.QuestionDraft;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.jsoup.Jsoup;
import org.jsoup.safety.Safelist;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;

public final class QuestApiClient {
    private static final class RouteNotFound extends IllegalStateException {
        RouteNotFound() { super("Recurso Quest não encontrado (HTTP 404)."); }
    }
    private static final ObjectMapper JSON=new ObjectMapper();
    private static final URI BASE=URI.create("https://api.quest.api.br");
    public record Reply(int status,String body,String retryAfter) {}
    public interface Transport { Reply get(URI uri,String key) throws Exception; }
    public record Search(String bank,String subject,String topic,String year,Integer difficulty,String cursor,int limit) {}
    public record SearchResult(List<QuestionDraft> drafts,List<String> skipped,String nextCursor,boolean hasMore,
                               long remainingBefore,int estimatedCredits) {}

    private final Transport transport;
    private final CredentialStore credentials;
    public QuestApiClient(CredentialStore credentials) { this(credentials,new NetworkTransport()); }
    public QuestApiClient(CredentialStore credentials,Transport transport) { this.credentials=credentials;this.transport=transport; }

    private static class NetworkTransport implements Transport {
        private HttpClient client;
        private long lastRequestNanos;
        private void pace() throws InterruptedException {
            long elapsed=System.nanoTime()-lastRequestNanos;
            long remaining=1_200_000_000L-elapsed;
            if(lastRequestNanos!=0&&remaining>0)Thread.sleep((remaining+999_999L)/1_000_000L);
            lastRequestNanos=System.nanoTime();
        }
        public synchronized Reply get(URI uri,String key) throws Exception {
            if(!"https".equals(uri.getScheme()) || !"api.quest.api.br".equals(uri.getHost()) ||
                    uri.getUserInfo()!=null || (uri.getPort()!=-1 && uri.getPort()!=443))
                throw new IllegalArgumentException("Destino da API inválido");
            if(client==null)client=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(12))
                    .followRedirects(HttpClient.Redirect.NEVER).build();
            HttpRequest request=HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(25)).header("X-API-Key",key)
                    .header("Accept","application/json").GET().build();
            for(int attempt=0;attempt<2;attempt++){
                pace();
                HttpResponse<String> response=client.send(request,HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
                String retryAfter=response.headers().firstValue("Retry-After").orElse("");
                if(response.statusCode()==429&&attempt==0&&!uri.getPath().equals("/v2/questoes")){
                    long seconds;
                    try{seconds=Long.parseLong(retryAfter);}catch(NumberFormatException ignored){seconds=2;}
                    Thread.sleep(Math.max(1,Math.min(seconds,10))*1000);
                    continue;
                }
                return new Reply(response.statusCode(),response.body(),retryAfter);
            }
            throw new IllegalStateException("Não foi possível consultar a Quest API");
        }
    }
    private static String encode(String text){return URLEncoder.encode(text,StandardCharsets.UTF_8);}
    private static void param(StringBuilder query,String name,String value){if(value!=null&&!value.isBlank()){if(!query.isEmpty())query.append('&');query.append(name).append('=').append(encode(value));}}
    private JsonNode get(String path,String query) throws Exception {
        return get(path,query,credentials.key());
    }
    private JsonNode get(String path,String query,String key) throws Exception {
        URI uri=BASE.resolve(path+(query.isBlank()?"":"?"+query));
        Reply reply;
        try { reply=transport.get(uri,key); }
        catch (java.io.IOException e) {
            throw new IllegalStateException("Sem conexão com a Quest API ou tempo de espera esgotado. Verifique a rede e tente novamente.");
        }
        String body=reply.body()==null?"":reply.body().stripLeading();
        if(reply.status()==403 && !(body.startsWith("{") || body.startsWith("[")))
            throw new IllegalStateException("Acesso à Quest API bloqueado pelo servidor ou pela rede (HTTP 403). Verifique a conexão e tente novamente.");
        switch(reply.status()) {
            case 200 -> { return JSON.readTree(reply.body()).path("data"); }
            case 401 -> throw new IllegalStateException("Chave Quest inválida ou revogada (HTTP 401). Confira Integrações.");
            case 402 -> throw new IllegalStateException(path.equals("/quota")
                    ?"A Quest API recusou a consulta de cota (HTTP 402). Confira a assinatura e os créditos no painel."
                    :"A Quest API recusou a cota ou assinatura (HTTP 402). Consulte o painel.");
            case 403 -> throw new IllegalStateException("Seu plano não permite este recurso ou gabaritos (HTTP 403).");
            case 404 -> throw new RouteNotFound();
            case 429 -> throw new IllegalStateException("Limite de requisições atingido. Aguarde "+reply.retryAfter()+" segundos");
            case 503 -> throw new IllegalStateException("Quest API temporariamente indisponível");
            default -> throw new IllegalStateException("Quest API retornou HTTP "+reply.status());
        }
    }
    public void validateKey(String candidate) throws Exception {
        if(candidate==null||candidate.trim().length()<12||candidate.trim().matches(".*\\s.*"))
            throw new IllegalArgumentException("Informe uma chave válida da Quest API");
        if(!get("/quota","",candidate.trim()).isObject())
            throw new IllegalStateException("Resposta de cota inválida");
    }
    public JsonNode quota() throws Exception { return get("/quota",""); }
    public static String attribution(QuestionDraft draft) throws Exception {
        JsonNode item=JSON.readTree(draft.rawPayload());
        List<String> parts=new ArrayList<>();
        for(String field:List.of("fonte","autoria","referencia","url","licenca")) {
            JsonNode value=item.path(field);
            if(!value.isMissingNode()&&!value.isNull()) {
                String text=value.isTextual()?Jsoup.parseBodyFragment(value.asText()).text():value.toString();
                if(!text.isBlank())parts.add(text);
            }
        }
        return String.join(" · ",parts);
    }
    public Map<String,Object> quote(int requested) throws Exception {
        JsonNode balance=quota(),pricing=get("/billing/pricing","");
        int unit=pricing.path("questionCredits").asInt(0)*pricing.path("answerMultiplier").asInt(0);
        if(unit<1)throw new IllegalStateException("Preço atual indisponível");
        boolean unlimited=balance.path("unlimited").asBoolean(false);
        long remaining=balance.path("remaining").asLong(0);
        int count=Math.max(1,Math.min(requested,70));
        if(!unlimited)count=(int)Math.min(count,remaining/unit);
        if(count<1)throw new IllegalStateException("Cota insuficiente para uma questão com gabarito");
        return Map.of("count",count,"unitCost",unit,"maximumCost",count*unit,"remaining",remaining,"unlimited",unlimited);
    }
    public JsonNode commonFilters() throws Exception {
        JsonNode data;
        try { data=get("/v2/filtros/questoes","").path("facets"); }
        catch(RouteNotFound e) { return get("/v2/filtros",""); }
        if(!data.isObject())throw new IllegalStateException("Facetas Quest inválidas.");
        var result=JSON.createObjectNode();
        result.set("anos",data.path("ano"));result.set("dificuldades",data.path("dificuldade"));
        result.set("tiposQuestao",data.path("tipo"));result.set("niveisEscolaridade",data.path("nivel_escolaridade"));
        result.set("ufs",data.path("uf"));result.set("esferas",data.path("esfera"));
        return result;
    }
    public JsonNode filter(String type,String search,String subject) throws Exception {
        if(!Set.of("bancas","materias","assuntos").contains(type))throw new IllegalArgumentException("Filtro desconhecido");
        StringBuilder query=new StringBuilder();
        if(type.equals("assuntos")) { if(subject==null||subject.isBlank())throw new IllegalArgumentException("Selecione uma matéria oficial");param(query,"materia",subject); }
        param(query,"q",search);param(query,"per_page","20");
        JsonNode data;
        try { data=get("/v2/filtros/questoes/"+type,query.toString()); }
        catch(RouteNotFound e) { data=get("/v2/filtros/"+type,query.toString()); }
        if(!data.path("items").isArray())throw new IllegalStateException("Filtro Quest inválido.");
        var normalized=JSON.createObjectNode();normalized.setAll((com.fasterxml.jackson.databind.node.ObjectNode)data.deepCopy());
        var items=JSON.createArrayNode();
        for(var item:data.path("items")) {
            String value=item.isTextual()?item.asText():item.path("value").asText("");
            if(!value.isBlank())items.add(value);
        }
        normalized.set("items",items);return normalized;
    }
    public SearchResult search(Search criteria) throws Exception {
        if(criteria.difficulty()!=null&&(criteria.difficulty()<1||criteria.difficulty()>5))
            throw new IllegalArgumentException("Dificuldade deve ficar entre 1 e 5");
        if((criteria.bank()==null||criteria.bank().isBlank()) &&
                (criteria.subject()==null||criteria.subject().isBlank()))
            throw new IllegalArgumentException("Selecione uma matéria ou banca oficial");
        JsonNode quota=quota();
        if(!quota.path("unlimited").asBoolean(false)&&quota.path("remaining").asLong(0)==0)
            throw new IllegalStateException("Cota insuficiente para buscar questões");
        JsonNode pricing=get("/billing/pricing","");
        int price=pricing.path("questionCredits").asInt(0)*pricing.path("answerMultiplier").asInt(0);
        if(price<1)throw new IllegalStateException("Não foi possível confirmar o custo atual das questões");
        boolean unlimited=quota.path("unlimited").asBoolean(false);
        long remaining=unlimited?Long.MAX_VALUE:quota.path("remaining").asLong(0);
        if(!unlimited&&remaining<price)throw new IllegalStateException("Cota insuficiente para buscar questão com gabarito");
        int count=Math.max(1,Math.min(criteria.limit(),20));
        if(!unlimited)count=(int)Math.min(count,remaining/price);
        StringBuilder query=new StringBuilder();
        param(query,"banca",criteria.bank());param(query,"materia",criteria.subject());param(query,"assunto",criteria.topic());
        param(query,"ano",criteria.year());if(criteria.difficulty()!=null)param(query,"dificuldade",criteria.difficulty().toString());
        param(query,"tem_gabarito","true");param(query,"include_gabarito","false");param(query,"anulada","false");
        param(query,"per_page",String.valueOf(count));param(query,"include_total","false");param(query,"after_id",criteria.cursor());
        JsonNode page=get("/v2/questoes",query.toString());
        List<QuestionDraft> drafts=new ArrayList<>();List<String> skipped=new ArrayList<>();
        JsonNode items=page.path("items");if(!items.isArray())throw new IllegalStateException("Resposta de questões inválida");
        for(JsonNode item:items) {
            try { drafts.add(convert(item)); }
            catch(IllegalArgumentException e) { skipped.add(item.path("id").asText("sem ID")+": "+e.getMessage()); }
        }
        String cursor=page.path("next_cursor").isNull()?null:page.path("next_cursor").asText(null);
        return new SearchResult(List.copyOf(drafts),List.copyOf(skipped),cursor,page.path("has_more").asBoolean(false),
                remaining,items.size()*price);
    }

    public static QuestionDraft convert(JsonNode item) {
        String id=item.path("id").asText("").trim();if(id.isBlank())throw new IllegalArgumentException("sem identificador");
        if(item.path("anulada").asBoolean(false))throw new IllegalArgumentException("anulada");
        if(item.path("anexos").size()>0)throw new IllegalArgumentException("contém anexo não exibível nesta versão");
        String html=item.path("enunciado").asText("");
        JsonNode associated=item.path("textos_associados");
        if(unsupportedMedia(html))throw new IllegalArgumentException("enunciado com mídia não exibível");
        if(associated.isArray())for(JsonNode text:associated)
            if(unsupportedMedia(text.asText("")))throw new IllegalArgumentException("texto associado com mídia não exibível");
        List<String> options=new ArrayList<>();List<String> labels=new ArrayList<>();
        JsonNode choices=item.path("alternativas");if(!choices.isArray())throw new IllegalArgumentException("alternativas ausentes");
        for(JsonNode choice:choices) {
            if(choice.path("imagens").size()>0||unsupportedMedia(choice.path("texto").asText("")))throw new IllegalArgumentException("alternativa com mídia não exibível");
            labels.add(choice.path("letra").asText(""));options.add(clean(choice.path("texto").asText("")));
        }
        String answer=item.path("gabarito").asText("").trim();int answerIndex=answer.isEmpty()?-1:labels.indexOf(answer);
        if(!answer.isEmpty() && answerIndex<0)throw new IllegalArgumentException("gabarito não corresponde às alternativas");
        String statement=clean(html);
        if(associated.isArray())for(JsonNode text:associated)statement=clean(text.asText(""))+"\n"+statement;
        JsonNode exam=item.path("provas").isArray()&&item.path("provas").size()>0?item.path("provas").get(0):JSON.createObjectNode();
        JsonNode classification=item.path("classificacao");
        String subject=classification.path("materia").asText("").trim(), topic=classification.path("assunto").asText("").trim();
        Integer difficulty=item.path("dificuldade").isNumber()?item.path("dificuldade").asInt():null;
        return new QuestionDraft(subject,topic,statement,options,answerIndex,"Quest API","quest-api:"+id,"API",
                nullIfEmpty(exam.path("ano").asText("")),nullIfEmpty(exam.path("banca").asText("")),
                nullIfEmpty(exam.path("orgao").asText("")),nullIfEmpty(exam.path("cargo").asText("")),
                difficulty,false,id,answer,item.toString());
    }
    public int answerFor(String id,List<String> options) throws Exception {
        if(id==null||!id.matches("[A-Za-z0-9_-]{1,100}"))throw new IllegalArgumentException("ID inválido");
        JsonNode data=get("/v2/questoes/"+id+"/gabarito","");
        if(!id.equals(data.path("questao_id").asText()))throw new IllegalStateException("Gabarito de outra questão.");
        String label=data.path("gabarito").asText("").trim().toUpperCase(Locale.ROOT);
        boolean trueFalse=options.size()==2&&options.get(0).equalsIgnoreCase("Certo")&&options.get(1).equalsIgnoreCase("Errado");
        int index=trueFalse&&label.equals("C")?0:trueFalse&&label.equals("E")?1:
                label.length()==1?label.charAt(0)-'A':-1;
        if(index<0||index>=options.size())throw new IllegalStateException("Gabarito ainda indisponível.");
        return index;
    }
    public static String explanation(String raw) {
        try {
            JsonNode item=JSON.readTree(raw);
            for(String key:List.of("explicacao","comentario","comentario_gabarito")){
                String value=item.path(key).asText("");
                if(!value.isBlank())return clean(value);
            }
        } catch(Exception ignored) {}
        return "";
    }
    private static String nullIfEmpty(String value){return value==null||value.isBlank()?null:value;}
    private static boolean unsupportedMedia(String html){
        return !Jsoup.parseBodyFragment(html).select("img, svg, math, .ql-formula, video, audio, iframe").isEmpty();
    }
    private static String clean(String html){return Jsoup.parseBodyFragment(Jsoup.clean(html,Safelist.none())).text().trim();}
}
