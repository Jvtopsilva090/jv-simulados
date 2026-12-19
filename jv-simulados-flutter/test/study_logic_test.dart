import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/local_repository.dart';
import 'package:jv_simulados_flutter/main.dart';
import 'package:jv_simulados_flutter/models.dart';

void main() {
  test('tempo de hoje respeita meia-noite e prazo', () {
    final now = DateTime(2026, 12, 20, 0, 10);
    final start = DateTime(2026, 12, 19, 23, 50);
    expect(
      studySecondsToday(start, now.add(const Duration(hours: 1)), now),
      600,
    );
    expect(studySecondsToday(start, DateTime(2026, 12, 20, 0, 5), now), 300);
    expect(studySecondsToday(start, DateTime(2026, 12, 19, 23, 55), now), 0);
  });

  test('semana conta somente disciplina e assunto, respeitando filtros', () {
    const slots = [
      StudySlot(
        id: 1,
        week: 0,
        day: 1,
        slot: 1,
        subject: 'Banco de Dados',
        topic: 'SQL',
        completedMinutes: 0,
      ),
      StudySlot(
        id: 2,
        week: 0,
        day: 1,
        slot: 2,
        subject: 'Português',
        topic: 'Crase',
        completedMinutes: 0,
      ),
    ];
    StudyQuestion question(int id, String subject, String topic, int level) =>
        StudyQuestion(
          id: id,
          subject: subject,
          topic: topic,
          statement: 'Teste',
          options: const ['A', 'B'],
          answer: 0,
          explanation: '',
          source: 'Teste',
          difficulty: level,
        );
    final questions = [
      question(1, ' banco de dados ', 'sql', 2),
      question(2, 'Banco de Dados', 'SQL', 2),
      question(3, 'Português', 'SQL', 2),
      question(4, 'Português', 'Crase', 3),
    ];
    expect(weeklySlotCounts(slots, questions, used: {1}, difficulty: 2), {
      1: 1,
      2: 0,
    });
    expect(weeklySlotCounts(slots, questions, used: {1}, repeat: true), {
      1: 2,
      2: 1,
    });
  });

  test('a contagem usa dias de calendário, inclusive na virada do ano', () {
    expect(daysUntil(DateTime(2027, 1, 17), DateTime(2026, 11, 5, 23, 59)), 73);
    expect(daysUntil(DateTime(2027, 1, 17), DateTime(2027, 1, 17, 0, 1)), 0);
  });

  test('a semana acompanha o calendário e respeita o fim do plano', () {
    final repository = LocalRepository();
    expect(repository.currentWeek(DateTime(2026, 11, 2)), 0);
    expect(repository.currentWeek(DateTime(2026, 11, 9)), 1);
    expect(repository.currentWeek(DateTime(2027, 1, 20)), 10);
  });

  test('amostragem proporcional não repete e respeita a quantidade', () {
    final pool = List.generate(
      10,
      (index) => StudyQuestion(
        id: index,
        subject: index < 6 ? 'Português' : 'Matemática',
        topic: 'Tema',
        statement: 'Questão $index',
        options: const ['A', 'B'],
        answer: 0,
        explanation: '',
        source: 'Teste',
      ),
    );
    final selected = LocalRepository.proportionalSample(pool, 5, Random(1));
    expect(selected.length, 5);
    expect(selected.map((q) => q.id).toSet().length, 5);
    expect(selected.where((q) => q.subject == 'Português').length, 3);
  });
}
