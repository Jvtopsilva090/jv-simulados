package br.com.jvsimulados.domain;

import java.time.Instant;
import java.util.List;

public record ExamResult(long id, Instant startedAt, Instant finishedAt, long usedSeconds,
                         int correct, int wrong, int blank, int voided,
                         double percent, double weightedPercent,
                         List<SubjectScore> subjects, List<QuestionOutcome> questions) {
    public record SubjectScore(String subject, int correct, int wrong, int blank,
                               int total, int weight, double percent) {}

    public record QuestionOutcome(int position, Question question, Integer selectedIndex,
                                  int correctIndex, boolean voided, int weight,
                                  String commentary, String commentarySource, String status) {}
}
