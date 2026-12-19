import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jv_simulados_flutter/quest_api.dart';
import 'package:jv_simulados_flutter/quest_draft.dart';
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

void main() {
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
    );
    await store.save([q], {'q': 1}, {'q'}, DateTime.now(), 60, 0);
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
    expect(paths, ['/quota']);
    expect(find.text('Marcada'), findsOneWidget);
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
    },
  );
}
