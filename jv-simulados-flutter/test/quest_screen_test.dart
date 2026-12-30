import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jv_simulados_flutter/quest_api.dart';
import 'package:jv_simulados_flutter/quest_screen.dart';
import 'package:jv_simulados_flutter/models.dart';

void main() {
  testWidgets(
    'disciplina composta consulta somente redes e sistemas operacionais',
    (tester) async {
      final searched = <String>[];
      final client = MockClient((request) async {
        final path = request.url.path;
        final query = request.url.queryParameters;
        final data = switch (path) {
          '/v2/filtros/questoes/materias' => {
            'items': [query['q']],
          },
          '/quota' => {'remaining': 100, 'used': 0, 'unlimited': false},
          '/billing/pricing' => {'questionCredits': 1, 'answerMultiplier': 1},
          '/v2/questoes' => () {
            final subject = query['materia']!;
            searched.add(subject);
            return {'items': [], 'has_more': false, 'next_cursor': null};
          }(),
          _ => throw StateError('Endpoint inesperado: $path'),
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuestScreen(
              client: QuestApiClient(
                client: client,
                readKey: () async => 'qk_test_user_key',
              ),
              autoPrepare: true,
              examMode: true,
              preferredSubject: 'Redes e Sistemas Operacionais',
              requestedCount: 4,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(searched, ['Redes de Computadores', 'Sistemas Operacionais']);
    },
  );
  testWidgets('sem assunto exato semanal não solicita questões pagas', (
    tester,
  ) async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      final data = switch (request.url.path) {
        '/v2/filtros/questoes/bancas' => {
          'items': ['FCC'],
        },
        '/v2/filtros/questoes/materias' => {
          'items': ['Banco de Dados'],
        },
        '/v2/filtros/questoes/assuntos' => {
          'items': ['Modelagem'],
        },
        '/quota' => {'remaining': 100, 'used': 0, 'unlimited': false},
        _ => throw StateError('Endpoint inesperado'),
      };
      return http.Response(jsonEncode({'data': data}), 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuestScreen(
            client: QuestApiClient(
              client: client,
              readKey: () async => 'qk_test_user_key',
            ),
            planSlots: [
              StudySlot(
                id: 1,
                week: 0,
                day: DateTime.now().weekday,
                slot: 1,
                subject: 'Banco de Dados',
                topic: 'SQL',
                completedMinutes: 0,
              ),
            ],
            autoPrepare: true,
            examMode: true,
            exactTopics: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(paths, isNot(contains('/v2/questoes')));
    expect(find.textContaining('assunto da semana'), findsWidgets);
  });

  testWidgets('permite voltar ao banco local durante a preparação online', (
    tester,
  ) async {
    var selectedLocal = false;
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'data': {'remaining': 10, 'used': 0, 'unlimited': false},
        }),
        200,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuestScreen(
            client: QuestApiClient(client: client, readKey: () async => null),
            examMode: true,
            onLocalFallback: () => selectedLocal = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar banco local neste simulado'));
    expect(selectedLocal, isTrue);
  });

  testWidgets(
    'o plano traduz Português para matéria oficial sem gastar créditos',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        final data = switch (request.url.path) {
          '/v2/filtros/questoes/bancas' => {
            'items': ['FCC'],
          },
          '/v2/filtros/questoes/materias' => {
            'items': ['Língua Portuguesa'],
          },
          '/v2/filtros/questoes/assuntos' => {
            'items': ['Interpretação de Textos'],
          },
          '/quota' => {'remaining': 60, 'used': 0, 'unlimited': false},
          '/billing/pricing' => {'questionCredits': 3, 'answerMultiplier': 2},
          _ => throw StateError('Endpoint inesperado: ${request.url.path}'),
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final api = QuestApiClient(
        client: client,
        readKey: () async => 'qk_test_user_key',
      );
      final slot = StudySlot(
        id: 1,
        week: 0,
        day: DateTime.now().weekday,
        slot: 1,
        subject: 'Português',
        topic: 'Interpretação de Textos',
        completedMinutes: 0,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: QuestScreen(
              client: api,
              planSlots: [slot],
              autoPrepare: true,
              examMode: false,
              preferredSubject: 'Português',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Selecionado: Língua Portuguesa'),
        findsOneWidget,
      );
      expect(paths.contains('/v2/filtros/questoes/materias'), isTrue);
      expect(paths.contains('/v2/questoes'), isFalse);
    },
  );

  testWidgets(
    'simulado online busca automaticamente apenas a disciplina escolhida',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        final data = switch (request.url.path) {
          '/v2/filtros/questoes/bancas' => {
            'items': ['FCC'],
          },
          '/v2/filtros/questoes/materias' => {
            'items': ['Banco de Dados'],
          },
          '/v2/filtros/questoes/assuntos' => {'items': <String>[]},
          '/quota' => {'remaining': 100, 'used': 0, 'unlimited': false},
          '/billing/pricing' => {'questionCredits': 3, 'answerMultiplier': 2},
          '/v2/questoes' => {
            'items': [
              {
                'id': 'db-1',
                'dificuldade': 3,
                'enunciado': '<p>Qual consulta seleciona linhas?</p>',
                'alternativas': [
                  {'letra': 'A', 'texto': 'SELECT', 'imagens': []},
                  {'letra': 'B', 'texto': 'INSERT', 'imagens': []},
                ],
                'gabarito': 'A',
                'classificacao': {
                  'materia': 'Banco de Dados',
                  'assunto': 'SQL',
                },
                'provas': [
                  {'banca': 'FCC', 'ano': '2025'},
                ],
              },
            ],
            'has_more': false,
            'next_cursor': null,
          },
          _ => throw StateError('Endpoint inesperado: ${request.url.path}'),
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final slot = StudySlot(
        id: 1,
        week: 0,
        day: DateTime.now().weekday,
        slot: 1,
        subject: 'Banco de Dados',
        topic: 'SQL',
        completedMinutes: 0,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuestScreen(
              client: QuestApiClient(
                client: client,
                readKey: () async => 'qk_test_user_key',
              ),
              planSlots: [slot],
              autoPrepare: true,
              examMode: true,
              preferredSubject: 'Banco de Dados',
              difficulty: 3,
              requestedCount: 5,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final paid = requests.where((uri) => uri.path == '/v2/questoes').toList();
      expect(paid, hasLength(1));
      expect(paid.single.queryParameters.containsKey('banca'), isFalse);
      expect(paid.single.queryParameters['dificuldade'], '3');
      expect(paid.single.queryParameters['materia'], 'Banco de Dados');
      expect(paid.single.queryParameters['per_page'], '5');
      expect(find.text('Questões insuficientes'), findsOneWidget);
      await tester.tap(find.text('Iniciar assim'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('Qual consulta seleciona linhas?'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Qual consulta seleciona linhas?'),
        findsOneWidget,
      );
      expect(find.text('Próxima'), findsOneWidget);
      await tester.ensureVisible(find.text('Marcar'));
      await tester.tap(find.text('Marcar'));
      await tester.pump();
      expect(find.text('Marcada'), findsOneWidget);
    },
  );

  testWidgets('Todas divide a busca entre matérias do plano', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final paid = <Uri>[];
    final requests = <Uri>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      requests.add(request.url);
      if (path == '/v2/questoes') paid.add(request.url);
      final subject = request.url.queryParameters['materia'] ?? '';
      final data = switch (path) {
        '/v2/filtros/questoes/bancas' => {
          'items': ['FCC'],
        },
        '/v2/filtros/questoes/materias' => {
          'items': [request.url.queryParameters['q']],
        },
        '/v2/filtros/questoes/assuntos' => {'items': <String>[]},
        '/quota' => {'remaining': 100, 'used': 0, 'unlimited': false},
        '/billing/pricing' => {'questionCredits': 3, 'answerMultiplier': 2},
        '/v2/questoes' => {
          'items': [
            {
              'id': subject,
              'enunciado': 'Questão de $subject',
              'alternativas': [
                {'letra': 'A', 'texto': 'A'},
                {'letra': 'B', 'texto': 'B'},
              ],
              'gabarito': 'A',
              'classificacao': {'materia': subject},
            },
          ],
          'has_more': false,
        },
        _ => throw StateError('Endpoint inesperado: $path'),
      };
      return http.Response(
        jsonEncode({'data': data}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final slots = ['Banco de Dados', 'Engenharia de Software']
        .asMap()
        .entries
        .map(
          (entry) => StudySlot(
            id: entry.key + 1,
            week: 0,
            day: DateTime.now().weekday,
            slot: entry.key + 1,
            subject: entry.value,
            topic: 'Introdução',
            completedMinutes: 0,
          ),
        )
        .toList();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuestScreen(
            client: QuestApiClient(
              client: client,
              readKey: () async => 'qk_test_user_key',
            ),
            planSlots: slots,
            autoPrepare: true,
            examMode: true,
            mixSubjects: true,
            requestedCount: 10,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && paid.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump();
    expect(paid, hasLength(2), reason: '$requests');
    expect(paid.map((uri) => uri.queryParameters['materia']).toSet(), {
      'Banco de Dados',
      'Engenharia de Software',
    });
    expect(paid.map((uri) => uri.queryParameters['per_page']).toList(), [
      '5',
      '5',
    ]);
  });

  testWidgets('a tela mostra custo antes de solicitar questões pagas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      final data = switch (request.url.path) {
        '/v2/filtros/questoes/bancas' => {
          'items': ['FCC'],
        },
        '/quota' => {'remaining': 18, 'used': 6, 'unlimited': false},
        '/billing/pricing' => {'questionCredits': 3, 'answerMultiplier': 2},
        '/v2/questoes' => {'items': [], 'has_more': false, 'next_cursor': null},
        _ => throw StateError('Endpoint inesperado'),
      };
      return http.Response(
        jsonEncode({'data': data}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = QuestApiClient(
      client: client,
      readKey: () async => 'qk_test_user_key',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: QuestScreen(client: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Questões de concursos reais'), findsOneWidget);
    expect(paths.contains('/v2/questoes'), false);

    await tester.scrollUntilVisible(
      find.text('1  Escolha os filtros'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byType(TextField).first, 'FCC');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Banca oficial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FCC').last);
    await tester.pumpAndSettle();

    final preview = find.text('Ver estimativa grátis');
    await tester.scrollUntilVisible(
      preview,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.textContaining('no máximo 18 créditos'), findsOneWidget);
    expect(paths.contains('/v2/questoes'), false);
  });
}
