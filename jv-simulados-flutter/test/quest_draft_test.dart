import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jv_simulados_flutter/quest_api.dart';
import 'package:jv_simulados_flutter/quest_draft.dart';
import 'package:jv_simulados_flutter/quest_history.dart';
import 'package:jv_simulados_flutter/quest_screen.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryStorage extends FlutterSecureStorage {
  MemoryStorage() : super();
  final values = <String, String>{};
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
  }
}

class FailingKeyStorage extends MemoryStorage {
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == 'quest_api_key') throw StateError('Armazenamento indisponível');
    await super.write(key: key, value: value);
  }
}

void main() {
  test('tempo online em andamento respeita prazo e virada do dia', () async {
    final storage = MemoryStorage();
    final store = QuestDraftStore(storage: storage);
    expect(await store.activeTiming(), isNull);
    final now = DateTime.now();
    storage.values['quest_active_exam_v1'] = jsonEncode({
      'version': 1,
      'started': now.subtract(const Duration(seconds: 20)).toIso8601String(),
      'minutes': 1,
    });
    final timing = (await store.activeTiming())!;
    expect(timing.elapsed(now), 20);
    expect(timing.elapsed(now.add(const Duration(hours: 2))), 60);
    final overnight = QuestDraftTiming(
      DateTime(2026, 12, 19, 23, 55),
      DateTime(2026, 12, 20, 0, 15),
    );
    expect(overnight.today(DateTime(2026, 12, 20, 0, 5)), 300);
    await store.clear();
    expect(await store.activeTiming(), isNull);
  });
  test('histórico integrado preserva marcações e explicações locais', () async {
    final store = QuestDraftStore(storage: MemoryStorage());
    const q = QuestQuestion(
      id: 'local:1',
      statement: 'Questão de teste',
      options: ['A', 'B'],
      answer: 0,
      subject: 'Banco de Dados',
      topic: 'SQL',
      bank: '',
      year: '',
      organization: '',
      role: '',
      attribution: 'Teste',
      local: true,
      explanation: 'Explicação cadastrada',
    );
    await store.saveCompleted(
      [q],
      {'local:1': 0},
      DateTime.now(),
      20,
      marked: {'local:1'},
    );
    final row = (await store.history()).single;
    final restored = QuestQuestion.fromSnapshot(
      Map<String, dynamic>.from((row['questions'] as List).single as Map),
    );
    expect(row['marked'], contains('local:1'));
    expect(restored.local, isTrue);
    expect(restored.explanation, q.explanation);
  });
  test('correção externa é preservada apenas no histórico protegido', () async {
    final store = QuestDraftStore(storage: MemoryStorage());
    const q = QuestQuestion(
      id: 'api:1',
      statement: 'Questão externa de teste',
      options: ['A', 'B'],
      answer: 1,
      subject: 'Redes',
      topic: 'TCP',
      bank: '',
      year: '',
      organization: '',
      role: '',
      attribution: 'Teste',
    );
    await store.save([q], {'api:1': 0}, {}, DateTime.now(), 30, 0);
    expect(await store.read(), isNull);
    await store.saveCompleted([q], {'api:1': 0}, DateTime.now(), 10);
    final row = (await store.history()).single;
    final saved = QuestQuestion.fromSnapshot(
      Map<String, dynamic>.from((row['questions'] as List).single as Map),
    );
    expect(saved.statement, q.statement);
    expect(row['answers'], {'api:1': 0});
  });
  test(
    'falha ao gravar a chave preserva credencial e progresso anteriores',
    () async {
      final storage = FailingKeyStorage();
      storage.values.addAll({
        'quest_api_key': 'qk_old_test_key',
        'quest_active_exam_v1': 'rascunho',
        'quest_exam_history_v1': 'historico',
      });
      final api = QuestApiClient(
        storage: storage,
        client: MockClient(
          (_) async => http.Response('{"data":{"remaining":10}}', 200),
        ),
      );
      await expectLater(api.saveKey('qk_new_test_key'), throwsStateError);
      expect(storage.values['quest_api_key'], 'qk_old_test_key');
      expect(storage.values['quest_active_exam_v1'], 'rascunho');
      expect(storage.values['quest_exam_history_v1'], 'historico');
      api.close();
    },
  );
  testWidgets('correções online exigem autenticação antes de exibir questões', (
    tester,
  ) async {
    final store = QuestDraftStore(storage: MemoryStorage());
    const q = QuestQuestion(
      id: 'q',
      statement: 'Pergunta histórica',
      options: ['A', 'B'],
      answer: 1,
      subject: 'Banco',
      topic: 'SQL',
      bank: '',
      year: '',
      organization: '',
      role: '',
      attribution: 'Fonte',
      local: true,
    );
    await store.saveCompleted([q], {'q': 0}, DateTime.now(), 20);
    var authorized = false;
    final api = QuestApiClient(
      readKey: () async => 'qk_test_user_key',
      client: MockClient((request) async {
        expect(request.url.path, '/quota');
        return authorized
            ? http.Response(
                '{"data":{"remaining":10,"used":0,"unlimited":false}}',
                200,
              )
            : http.Response('', 401);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: QuestHistoryScreen(store: store, client: api),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.text('Pergunta histórica'), findsNothing);
    authorized = true;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.text('Pergunta histórica'), findsOneWidget);
    expect(find.text('Gabarito: B'), findsOneWidget);
  });
  testWidgets('recupera simulado após autenticar sem comprar questões', (
    tester,
  ) async {
    final store = QuestDraftStore(storage: MemoryStorage());
    const q = QuestQuestion(
      id: 'q',
      statement: 'Pergunta recuperada',
      options: ['A', 'B'],
      answer: 1,
      subject: 'Banco',
      topic: 'SQL',
      bank: '',
      year: '',
      organization: '',
      role: '',
      attribution: 'Fonte',
      local: true,
    );
    final storage = store.storage as MemoryStorage;
    storage.values['quest_active_exam_v1'] = jsonEncode({
      'version': 1,
      'questions': [q.toSnapshot()],
      'answers': {'q': 1},
      'marked': ['q'],
      'started': DateTime.now().toIso8601String(),
      'minutes': 60,
      'index': 0,
    });
    final paths = <String>[];
    final api = QuestApiClient(
      readKey: () async => 'qk_test_user_key',
      client: MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(
          '{"data":{"remaining":10,"used":0,"unlimited":false}}',
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuestScreen(client: api, draftStore: store, examMode: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pergunta recuperada'), findsOneWidget);
    expect(paths, isEmpty);
    expect(find.text('Marcada'), findsOneWidget);
    expect(find.textContaining('Tempo restante:'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'progresso online preserva respostas e limpeza vence gravações pendentes',
    () async {
      final storage = MemoryStorage(), now = DateTime.now();
      final store = QuestDraftStore(storage: storage);
      const q = QuestQuestion(
        id: 'q',
        statement: 'Pergunta',
        options: ['A', 'B'],
        answer: 1,
        subject: 'Banco',
        topic: 'SQL',
        bank: '',
        year: '',
        organization: '',
        role: '',
        attribution: 'Fonte',
        local: true,
      );
      final save = store.save([q], {'q': 1}, {'q'}, now, 60, 0);
      await save;
      final data = (await store.read())!;
      expect(
        QuestQuestion.fromSnapshot(
          Map<String, dynamic>.from((data['questions'] as List).first),
        ).answer,
        1,
      );
      expect(data['answers'], {'q': 1});
      expect(jsonEncode(data['marked']), '["q"]');
      final pending = store.save([q], {}, {}, now, 60, 0);
      await store.clear();
      await pending;
      expect(await store.read(), isNull);
      await store.saveCompleted([q], {'q': 0}, now, 10);
      await store.saveCompleted([q], {'q': 1}, now, 12);
      final history = await store.history();
      expect(history, hasLength(1));
      expect(history.first['answers'], {'q': 1});
    },
  );
}
