package br.com.jvsimulados.service;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class EssayTutorServiceTest {
    final ObjectMapper json=new ObjectMapper();
    final EssayTutorService tutor=new EssayTutorService(null);
    @Test void validatesGenerationAndRejectsMismatch() throws Exception {
        var spec=new EssayTutorService.Spec("Banco de Dados","SQL","","caso","discursiva",1,2);
        var item=json.readTree("""
          {"items":[{"subject":"Banco de Dados","topic":"SQL","style":"caso","format":"discursiva","level":2,
          "statement":"Descreva a aplicação de transações em uma operação bancária.","options":[],"answerIndex":-1,
          "criteria":[{"name":"Conceitos","points":100}]}]}""");
        assertEquals(1,tutor.validateItems(spec,item).size());
        assertThrows(IllegalArgumentException.class,()->tutor.validateItems(
          new EssayTutorService.Spec("Redes","SQL","","caso","discursiva",1,2),item));
    }
    @Test void validatesScoresAndRejectsEmptyResponse() throws Exception {
        var input=json.readTree(""" 
          {"statement":"Explique transações.","response":"Uma transação agrupa operações.",
           "criteria":[{"name":"Conceitos","points":100}]}""");
        var feedback=json.readTree("""
          {"scores":[{"name":"Conceitos","points":70}],"correct":"Correto","omissions":"Falta isolamento",
           "errors":"Nenhum identificado","concepts":"ACID","structure":"Clara","model":"Modelo","rewrite":"Revisão"}""");
        assertEquals(70,tutor.validateCorrection(input,feedback));
        ((com.fasterxml.jackson.databind.node.ObjectNode)input).put("response","");
        assertThrows(IllegalArgumentException.class,()->tutor.correctionPrompt(input));
    }
}
