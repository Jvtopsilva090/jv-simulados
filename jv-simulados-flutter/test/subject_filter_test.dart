import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/subject_filter.dart';

void main() {
  test('grupos de matérias não aceitam disciplinas vizinhas', () {
    final groups = {
      'Matemática e Raciocínio Lógico': ['Matemática', 'Raciocínio Lógico'],
      'Português': ['Língua Portuguesa'],
      'Engenharia de Software': ['Desenvolvimento de Software'],
      'Inteligência Artificial e sistemas agentivos': [
        'Inteligência Artificial',
      ],
      'Banco de Dados': ['Banco de Dados'],
    };
    for (final entry in groups.entries) {
      for (final subject in entry.value) {
        expect(matchesLocalSubject(entry.key, subject, ''), isTrue);
      }
      expect(
        matchesLocalSubject(entry.key, 'Redes de Computadores', ''),
        isFalse,
      );
    }
  });
  test('redes e sistemas operacionais aceitam somente as duas matérias', () {
    expect(questSubjectsFor('Redes e Sistemas Operacionais'), [
      'Redes de Computadores',
      'Sistemas Operacionais',
    ]);
    for (final subject in [
      'Redes de Computadores',
      'Sistemas Operacionais',
      'Redes e Sistemas Operacionais',
    ]) {
      expect(
        matchesLocalSubject('Redes e Sistemas Operacionais', subject, ''),
        isTrue,
      );
    }
    for (final subject in [
      'Matemática',
      'Raciocínio Lógico',
      'Banco de Dados',
    ]) {
      expect(
        matchesLocalSubject('Redes e Sistemas Operacionais', subject, 'Redes'),
        isFalse,
      );
    }
    expect(
      matchesLocalSubject(
        'Redes',
        'Redes e Sistemas Operacionais',
        'Sistemas Operacionais',
      ),
      isFalse,
    );
    expect(
      matchesLocalSubject('Redes', 'Redes e Sistemas Operacionais', 'Redes'),
      isTrue,
    );
  });
}
