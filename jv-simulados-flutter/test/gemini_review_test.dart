import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jv_simulados_flutter/gemini_review.dart';
import 'package:jv_simulados_flutter/quest_api.dart';

void main() {
  const q = QuestQuestion(id: 'test', statement: 'Confiabilidade é um atributo de qualidade?',
    options: ['Certo', 'Errado'], answer: 0, subject: 'Engenharia de Software',
    topic: 'Requisitos', bank: '', year: '', organization: '', role: '', attribution: '', local: true);
  test('explicações são separadas por resposta e recuperadas sem nova chamada', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await saveReview(q, 0, 'Confiabilidade é um atributo de qualidade.');
    expect(await readReview(q, 0), contains('qualidade'));
    expect(await readReview(q, 1), isNull);
  });
  test('envia contexto pedagógico e preserva gabarito em acertos e erros', () async {
    for (final selected in [0, 1]) {
      final client = MockClient((request) async {
        expect(request.body, contains('cada outra alternativa'));
        expect(request.body, contains('gabarito'));
        return http.Response('{"candidates":[{"content":{"parts":[{"text":"Explicação didática"}]}}]}', 200);
      });
      expect(await geminiExplain(client, 'test-key', q, selected), 'Explicação didática');
    }
  });
  test('falha de cota não produz explicação', () async {
    final client = MockClient((_) async => http.Response('{}', 429));
    await expectLater(geminiExplain(client, 'test-key', q, 0), throwsStateError);
  });
}
