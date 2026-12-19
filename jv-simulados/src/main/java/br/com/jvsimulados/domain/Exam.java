package br.com.jvsimulados.domain;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Set;

public record Exam(long id, Instant startedAt, Instant deadline, String status,
                   List<Question> questions, Map<Long, Integer> answers, Set<Long> marked) {}
