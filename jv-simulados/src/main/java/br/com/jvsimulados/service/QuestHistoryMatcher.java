package br.com.jvsimulados.service;

import com.fasterxml.jackson.databind.JsonNode;

/** Matches older summary timestamps only when the result is unambiguous. */
public final class QuestHistoryMatcher {
    private QuestHistoryMatcher() {}

    public static JsonNode match(Iterable<JsonNode> rows, long finished, int seconds, int correct, int total) {
        JsonNode exact = null, nearby = null;
        int nearbyCount = 0;
        for (JsonNode row : rows) {
            long time = row.path("finishedAt").asLong(0);
            if (time <= 0 || row.path("usedSeconds").asInt(-1) != seconds ||
                    row.path("correct").asInt(-1) != correct ||
                    row.path("questions").size() != total) continue;
            if (time == finished) exact = row;
            else if (Math.abs(time - finished) <= 5000) { nearby = row; nearbyCount++; }
        }
        return exact != null ? exact : nearbyCount == 1 ? nearby : null;
    }
}
