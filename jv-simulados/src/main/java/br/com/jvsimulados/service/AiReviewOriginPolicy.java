package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

/** Only explicitly authored local questions may leave the device for external review. */
public final class AiReviewOriginPolicy {
    private AiReviewOriginPolicy() {}
    public static ObjectNode resolve(Database database, long id, JsonNode selected) throws Exception {
        var json=new ObjectMapper();
        try(var c=database.connect();var p=c.prepareStatement(
            "SELECT statement,choices_json,correct_position FROM questions WHERE id=? AND source_kind='AUTHORIAL' AND source_ref LIKE 'authorial:%'")) {
            p.setLong(1,id);
            try(var r=p.executeQuery()) {
                if(!r.next()) throw new IllegalArgumentException("Origem sem autorização para IA externa.");
                ObjectNode row=json.createObjectNode();
                row.put("statement",r.getString(1));
                row.set("options",json.readTree(r.getString(2)));
                row.put("answerIndex",r.getInt(3));
                row.set("selected",selected);
                return row;
            }
        }
    }
}
