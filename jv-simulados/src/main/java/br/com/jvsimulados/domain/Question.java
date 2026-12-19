package br.com.jvsimulados.domain;

import java.util.List;

public record Question(long id, String subject, String topic, String statement,
                       List<String> options, int answerIndex, String source) {
    public Question {
        options = List.copyOf(options);
        if (options.size() < 2 || options.size() > 10 || answerIndex < 0 || answerIndex >= options.size()) {
            throw new IllegalArgumentException("Questão requer de duas a dez alternativas e gabarito válido");
        }
    }
}
