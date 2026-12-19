import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/local_repository.dart';
import 'package:jv_simulados_flutter/main.dart';
import 'package:jv_simulados_flutter/models.dart';

void main() {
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
