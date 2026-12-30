import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/essay_tutor_ui.dart';

void main() {
  for (final format in ['discursiva', 'multipla', 'certo_errado']) {
    testWidgets('treino $format oculta gabarito até entregar', (tester) async {
      final q = <String, dynamic>{
        'format': format,
        'statement': 'Explique a mudança na rotina laboral.',
        'options': format == 'discursiva'
            ? []
            : format == 'multipla'
            ? ['A', 'B', 'C', 'D']
            : ['Certo', 'Errado'],
        'answerIndex': format == 'discursiva' ? -1 : 0,
        'criteria': [
          {'name': 'Identificação da mudança na rotina laboral', 'points': 30},
          {
            'name':
                'Explicação sobre a disciplina do tempo e o relógio industrial',
            'points': 40,
          },
          {
            'name':
                'Análise crítica sobre a alienação do trabalhador em relação ao produto final',
            'points': 30,
          },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => TutorPracticeDialog(question: q),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Identificação da mudança'), findsNothing);
      if (format == 'discursiva') {
        await tester.enterText(
          find.byType(TextField),
          'A jornada passou a seguir o relógio.',
        );
        await tester.tap(find.text('Entregar resposta'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Identificação da mudança'), findsOneWidget);
      } else {
        await tester.tap(find.textContaining('A ·'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Acerto · Gabarito'), findsOneWidget);
      }
    });
  }
}
