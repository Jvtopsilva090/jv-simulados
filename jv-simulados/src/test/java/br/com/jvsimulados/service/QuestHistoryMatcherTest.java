package br.com.jvsimulados.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import java.util.List;
import static org.junit.jupiter.api.Assertions.*;

class QuestHistoryMatcherTest {
    private final ObjectMapper json=new ObjectMapper();
    private com.fasterxml.jackson.databind.JsonNode row(long time) throws Exception {
        var node=(com.fasterxml.jackson.databind.node.ObjectNode)json.readTree("""
            {"usedSeconds":120,"correct":1,"questions":[{},{}]}
            """);
        node.put("finishedAt",time);
        return node;
    }
    @Test void matchesOnlyUnambiguousSummaries() throws Exception {
        var a=row(100000);var b=row(102000);
        assertSame(a,QuestHistoryMatcher.match(List.of(a,b),100000,120,1,2));
        assertSame(a,QuestHistoryMatcher.match(List.of(a),101000,120,1,2));
        assertNull(QuestHistoryMatcher.match(List.of(a,b),101000,120,1,2));
        assertNull(QuestHistoryMatcher.match(List.of(a),100000,120,0,2));
        assertNull(QuestHistoryMatcher.match(List.of(a),200000,120,1,2));
    }
}
