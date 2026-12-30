import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/quest_api.dart';
import 'package:jv_simulados_flutter/quest_draft.dart';
import 'package:jv_simulados_flutter/beta_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('dedicated public project configuration and provider status', () async {
    final client = BetaClient(client: MockClient((request) async {
      expect(request.url.host, 'kcpejfuprqksqliijhot.supabase.co');
      expect(request.url.path, '/auth/v1/settings');
      expect(request.headers['apikey'], startsWith('sb_publishable_'));
      expect(request.headers.containsKey('authorization'), isFalse);
      return http.Response('{"external":{"email":true,"google":false}}', 200);
    }));
    expect(client.configured, isTrue);
    final settings = await client.authSettings();
    expect(settings['external']['email'], isTrue);
    expect(settings['external']['google'], isFalse);
    client.close();
  });
  test('pending external correction stores identifiers and selections only', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = QuestDraftStore();
    const q = QuestQuestion(id:'123',statement:'PROTECTED STATEMENT',
      options:['PROTECTED OPTION','SECOND OPTION'],answer:-1,subject:'SUBJECT',
      topic:'TOPIC',bank:'BANK',year:'2025',organization:'ORG',role:'ROLE',attribution:'SOURCE');
    await store.savePending([q],{'123':1},{'123'},DateTime.now(),60);
    final raw = jsonEncode(await store.pending());
    expect(raw, isNot(contains('PROTECTED')));
    expect(raw, isNot(contains('SUBJECT')));
    expect(raw, contains('123'));
    await expectLater(store.savePending([q],{}, {},DateTime.now().add(const Duration(seconds:1)),60),throwsStateError);
    await store.clearPending();
    expect(await store.pending(),isNull);
  });
  test('expired session refreshes before authenticated request and survives restart', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final calls=<String>[];
    final client=BetaClient(url:'https://example.supabase.co',publicKey:'sb_publishable_test',
      client:MockClient((request) async {
        calls.add(request.url.query);
        if(request.url.path.contains('/auth/')) {
          final refresh=request.url.query.contains('refresh_token');
          return http.Response(jsonEncode({'access_token':refresh?'new':'old','refresh_token':'refresh',
            'expires_in':refresh?3600:0}),200);
        }
        expect(request.headers['authorization'],'Bearer new');
        return http.Response('{"sessions":[]}',200);
      }));
    await client.login('test@example.test','not-a-real-password');
    expect(await client.restore(),isTrue);
    expect(await client.history(),isEmpty);
    expect(calls.any((q)=>q.contains('refresh_token')),isTrue);
    await client.logout();
    expect(await client.restore(),isFalse);
    client.close();
  });
}
