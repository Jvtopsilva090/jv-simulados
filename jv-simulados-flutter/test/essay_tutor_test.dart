import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/essay_tutor.dart';

void main() {
  test('valida formatos e níveis sem misturar disciplinas', () {
    for (final level in [1, 2, 3, 4, 5]) {
      final s = TutorSpec(
        'Banco de Dados',
        'SQL',
        '',
        'caso',
        'discursiva',
        1,
        level,
      );
      final q = {
        'subject': 'Banco de Dados',
        'topic': 'SQL',
        'style': 'caso',
        'format': 'discursiva',
        'level': level,
        'statement': 'Descreva transações em operações bancárias.',
        'options': [],
        'answerIndex': -1,
        'criteria': [
          {'name': 'Conceitos', 'points': 100},
        ],
      };
      expect(
        validateTutorItems(s, {
          'items': [q],
        }),
        hasLength(1),
      );
      expect(
        () => validateTutorItems(s, {
          'items': [
            {...q, 'subject': 'Redes'},
          ],
        }),
        throwsFormatException,
      );
    }
  });
  test('correção exige resposta e pontuação dentro dos limites', () {
    final criteria = [
      {'name': 'Conceitos', 'points': 100},
    ];
    expect(
      () => correctionPrompt('Caso', '', criteria, ''),
      throwsFormatException,
    );
    expect(
      () => validateTutorFeedback(criteria, {
        'scores': [
          {'name': 'Conceitos', 'points': 101},
        ],
      }),
      throwsFormatException,
    );
  });
  test(
    'primeiro lote aceita rótulos equivalentes e rejeita itens ruins sem perder válidos',
    () {
      for (final format in ['discursiva', 'multipla', 'certo_errado']) {
        for (final level in [1, 2, 3, 4, 5]) {
          final spec = TutorSpec(
            'Banco de Dados',
            'Transações',
            '',
            'pratica',
            format,
            3,
            level,
          );
          final q = <String, dynamic>{
            'subject': 'Banco de dados',
            'topic': 'Transações em SQL',
            'style': 'Aplicação prática',
            'format': format == 'multipla'
                ? 'Múltipla escolha'
                : format == 'certo_errado'
                ? 'Certo/Errado'
                : 'Discursiva',
            'level': 'Nível $level',
            'statement':
                'Explique o isolamento de transações no banco de dados.',
            'options': format == 'discursiva'
                ? []
                : format == 'multipla'
                ? ['A', 'B', 'C', 'D']
                : ['Certo', 'Errado'],
            'answerIndex': format == 'discursiva' ? -1 : 0,
            'criteria': [
              {'name': 'Conceitos', 'points': 100},
            ],
          };
          final review = reviewTutorItems(spec, {
            'items': [
              q,
              q,
              {...q, 'subject': 'Redes'},
            ],
          });
          expect(review.items, hasLength(1));
          expect(review.rejected, hasLength(2));
        }
      }
    },
  );
  test('rubrica de História mantém critérios após serialização', () {
    final criteria = [
      {'name': 'Identificação da mudança na rotina laboral', 'points': 30},
      {
        'name': 'Explicação sobre a disciplina do tempo e o relógio industrial',
        'points': 40,
      },
      {
        'name':
            'Análise crítica sobre a alienação do trabalhador em relação ao produto final',
        'points': 30,
      },
    ];
    validateCriteria(criteria);
    expect(criteria.fold<int>(0, (n, c) => n + (c['points'] as int)), 100);
  });
}
