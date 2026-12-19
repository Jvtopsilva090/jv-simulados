package br.com.jvsimulados.domain;

import java.util.List;

/** External or locally imported question awaiting answer review. */
public record QuestionDraft(String subject, String topic, String statement, List<String> options,
                            int answerIndex, String source, String sourceRef, String sourceKind,
                            String year, String board, String agency, String role, Integer difficulty,
                            boolean voided, String externalId, String providerAnswer, String rawPayload) {}
