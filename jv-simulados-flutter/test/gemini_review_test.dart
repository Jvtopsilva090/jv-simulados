import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:jv_simulados_flutter/gemini_review.dart';
import 'package:jv_simulados_flutter/quest_api.dart';

void main() {
  test('Gemini envia uma questão e preserva o gabarito', () async {
    const q = QuestQuestion(
      id: 'test',
      statement: 'O que é confiabilidade?',
      options: ['Ação', 'Qualidade'],
      answer: 1,
      subject: 'TI',
      topic: 'Requisitos',
      bank: '',
      year: '',
      organization: '',
      role: '',
      attribution: '',
    );
    final client = MockClient((request) async {
      expect(request.url.host, 'generativelanguage.googleapis.com');
      expect(request.headers['x-goog-api-key'], 'synthetic-key');
      final body = jsonDecode(request.body) as Map;
      expect(body['contents'].toString(), contains('confiabilidade'));
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Explicação sintética'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });
    expect(
      await geminiExplain(client, 'synthetic-key', q, 0),
      'Explicação sintética',
    );
    expect(q.answer, 1);
  });
  test('Gemini rejeita falhas sem alterar resposta', () async {
    const q = QuestQuestion(
      id: 't',
      statement: 'Teste',
      options: ['A', 'B'],
      answer: 0,
      subject: '',
      topic: '',
      bank: '',
      year: '',
      organization: '',
      role: '',
      attribution: '',
    );
    await expectLater(
      geminiExplain(
        MockClient((_) async => http.Response('', 429)),
        'test',
        q,
        1,
      ),
      throwsStateError,
    );
  });
}
