package br.com.jvsimulados.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class QuestMediaTest {
    @Test void rejectsInlineMediaInAssociatedText() throws Exception {
        var item = new ObjectMapper().readTree("""
            {"id":"test","enunciado":"Pergunta",
             "textos_associados":["<p>Observe <img src='x'></p>"],
             "alternativas":[{"letra":"A","texto":"Sim"},{"letra":"B","texto":"Não"}],
             "gabarito":"A"}
            """);
        assertThrows(IllegalArgumentException.class, () -> QuestApiClient.convert(item));
    }
}
