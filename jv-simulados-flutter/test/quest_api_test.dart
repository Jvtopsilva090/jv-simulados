import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jv_simulados_flutter/quest_api.dart';

Map<String, dynamic> sampleQuestion() => {
  'id': '2511300125',
  'enunciado': '<p>O <strong>controle</strong> é importante?</p>',
  'alternativas': [
    {'letra': 'C', 'texto': '<p>Certo</p>', 'imagens': []},
    {'letra': 'E', 'texto': '<p>Errado</p>', 'imagens': []},
  ],
  'gabarito': 'C',
  'fonte': 'Prova original',
  'anulada': false,
  'anexos': [],
  'textos_associados': ['<p>Julgue o item.</p>'],
  'classificacao': {'materia': 'Direito Constitucional', 'assunto': 'Controle'},
  'provas': [
    {'banca': 'CEBRASPE', 'ano': '2025', 'orgao': 'TCE', 'cargo': 'Analista'},
  ],
};

void main() {
  test('contrato novo aceita questão sem gabarito e consulta resposta por ID', () async {
    final raw = sampleQuestion()..remove('gabarito')..remove('anexos');
    final question = QuestQuestion.fromJson(raw);
    expect(question.answer, -1);
    final api = QuestApiClient(
      readKey: () async => 'qk_test_local_only',
      client: MockClient((request) async {
        expect(request.url.path, '/v2/questoes/2511300125/gabarito');
        return http.Response(jsonEncode({'data': {
          'questao_id': '2511300125', 'gabarito': 'E',
        }}), 200);
      }),
    );
    expect((await api.withAnswer(question)).answer, 1);
    api.close();
  });
  test('filtros novos usam nomes e paginação sem limit', () async {
    final api = QuestApiClient(
      readKey: () async => 'qk_test_local_only',
      client: MockClient((request) async {
        expect(request.url.path, '/v2/filtros/questoes/materias');
        expect(request.url.queryParameters['limit'], isNull);
        return http.Response.bytes(utf8.encode(jsonEncode({'data': {'items': [
          {'value': 'Matemática', 'count': null, 'degraded': true},
          'Direito',
        ]}})), 200);
      }),
    );
    expect(await api.matters(''), ['Matemática', 'Direito']);
    api.close();
  });
  test(
    'distingue bloqueio de rede, plano e assinatura na consulta de cota',
    () async {
      for (final (status, body, expected) in [
        (403, 'Forbidden', 'servidor ou pela rede'),
        (403, '{"message":"Forbidden"}', 'plano'),
        (402, '{}', 'assinatura'),
      ]) {
        final api = QuestApiClient(
          readKey: () async => 'qk_test_user_key',
          client: MockClient((_) async => http.Response(body, status)),
        );
        await expectLater(
          api.quota(),
          throwsA(predicate((e) => e.toString().contains(expected))),
        );
        api.close();
      }
    },
  );
  test(
    'validar chave rejeitada não substitui a credencial armazenada',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/quota');
        expect(request.headers['X-API-Key'], 'qk_candidate_test_key');
        return http.Response('', 401);
      });
      final api = QuestApiClient(client: client);
      await expectLater(api.saveKey('qk_candidate_test_key'), throwsStateError);
      api.close();
    },
  );
  test(
    'simulado paginado limita cada página e preserva filtros e cursor',
    () async {
      final pages = <Uri>[];
      final client = MockClient((request) async {
        final uri = request.url;
        Object data;
        if (uri.path == '/quota') {
          data = {'remaining': 1000, 'used': 0, 'unlimited': false};
        } else if (uri.path == '/billing/pricing') {
          data = {'questionCredits': 3, 'answerMultiplier': 2};
        } else {
          pages.add(uri);
          final cursor = uri.queryParameters['after_id'];
          final count = int.parse(uri.queryParameters['per_page']!);
          data = {
            'items': List.generate(
              count,
              (i) => sampleQuestion()..['id'] = '${cursor ?? 'first'}-$i',
            ),
            'has_more': true,
            'next_cursor': cursor == null
                ? 'next'
                : cursor == 'next'
                ? 'next2'
                : 'next3',
          };
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode({'data': data})),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final api = QuestApiClient(
        client: client,
        readKey: () async => 'test-key',
      );
      final quote = await api.quote(30);
      final result = await api.searchExam(
        matter: 'Direito Constitucional',
        quote: quote,
        difficulty: 3,
      );
      expect(result.questions, hasLength(30));
      expect(pages.map((u) => u.queryParameters['per_page']).toList(), [
        '20',
        '10',
      ]);
      expect(pages.last.queryParameters['after_id'], 'next');
      expect(
        pages.every(
          (u) =>
              u.queryParameters['materia'] == 'Direito Constitucional' &&
              u.queryParameters['dificuldade'] == '3',
        ),
        isTrue,
      );
      await api.searchExam(
        matter: 'Direito Constitucional',
        quote: await api.quote(10),
        difficulty: 3,
      );
      expect(pages.last.queryParameters['after_id'], 'next2');
      api.close();
    },
  );
  test('converte HTML em texto e associa gabarito à alternativa correta', () {
    final question = QuestQuestion.fromJson(sampleQuestion());
    expect(question.statement, 'Julgue o item.\n\nO controle é importante?');
    expect(question.options, ['Certo', 'Errado']);
    expect(question.answer, 0);
    expect(question.bank, 'CEBRASPE');
    expect(question.attribution, 'Prova original');
  });

  test('recusa gabarito incompatível e mídia que não pode ser exibida', () {
    final wrong = sampleQuestion()..['gabarito'] = 'A';
    expect(() => QuestQuestion.fromJson(wrong), throwsFormatException);
    final image = sampleQuestion()
      ..['anexos'] = ['https://example.com/image.png'];
    expect(() => QuestQuestion.fromJson(image), throwsFormatException);
    final associated = sampleQuestion()
      ..['textos_associados'] = ['<p>Observe <img src="x"></p>'];
    expect(() => QuestQuestion.fromJson(associated), throwsFormatException);
    final inline = sampleQuestion()
      ..['enunciado'] = '<p>Veja <math>x</math></p>';
    expect(() => QuestQuestion.fromJson(inline), throwsFormatException);
  });

  test('confere cota e preço antes de consultar questões pagas', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      expect(request.headers['X-API-Key'], 'qk_test_user_key');
      final path = request.url.path;
      final data = switch (path) {
        '/quota' => {'remaining': 18, 'used': 6, 'unlimited': false},
        '/billing/pricing' => {'questionCredits': 3, 'answerMultiplier': 2},
        '/v2/questoes' => {
          'items': [sampleQuestion()],
          'has_more': false,
          'next_cursor': null,
        },
        _ => throw StateError('Endpoint inesperado: $path'),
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
    final quote = await api.quote(10);
    expect(quote.count, 3);
    expect(quote.maximumCost, 18);
    expect(requests.any((uri) => uri.path == '/v2/questoes'), false);
    final page = await api.search(bank: 'CEBRASPE', quote: quote);
    expect(page.questions.single.answer, 0);
    expect(requests.last.queryParameters['per_page'], '3');
    expect(requests.last.queryParameters['include_gabarito'], 'false');
    expect(requests.last.queryParameters.containsKey('tem_anexos'), isFalse);
    api.close();
  });
}
