import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jv_simulados_flutter/beta_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});
  test('Google authorization uses PKCE and a fixed callback', () async {
    final client = BetaClient(
      url: 'https://example.supabase.co',
      publicKey: 'sb_publishable_test',
    );
    final uri = await client.googleAuthorization(
      'br.com.jvsimulados.beta://login',
    );
    expect(uri.queryParameters['provider'], 'google');
    expect(uri.queryParameters['code_challenge_method'], 's256');
    expect(uri.queryParameters['code_challenge'], isNotEmpty);
    expect(
      uri.queryParameters['redirect_to'],
      'br.com.jvsimulados.beta://login',
    );
    client.close();
  });
  test('login, start, finish and history use individual bearer only', () async {
    final requests = <http.Request>[];
    final client = BetaClient(
      url: 'https://example.supabase.co',
      publicKey: 'sb_publishable_test',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.contains('/auth/')) {
          return http.Response(
            jsonEncode({
              'access_token': 'test.jwt.value',
              'refresh_token': 'test-refresh',
              'expires_in': 3600,
            }),
            200,
          );
        }
        final action = jsonDecode(request.body)['action'];
        return http.Response(
          jsonEncode(
            action == 'history'
                ? {'sessions': []}
                : {'id': 'test', 'questions': []},
          ),
          200,
        );
      }),
    );
    await client.login('invited@example.test', 'test-password');
    await client.start('Redes', 2);
    await client.finish('test', [0, 1]);
    expect(await client.history(), isEmpty);
    expect(requests.first.headers.containsKey('authorization'), isFalse);
    expect(requests.last.headers['authorization'], 'Bearer test.jwt.value');
    await client.logout();
    await expectLater(client.history(), throwsStateError);
    client.close();
  });
  test('reject privileged keys, insecure URLs and outages', () async {
    expect(
      BetaClient(
        url: 'https://example.com',
        publicKey: 'sb_secret_test',
      ).configured,
      isFalse,
    );
    expect(
      BetaClient(
        url: 'http://example.com',
        publicKey: 'sb_publishable_test',
      ).configured,
      isFalse,
    );
    final client = BetaClient(
      url: 'https://example.com',
      publicKey: 'sb_publishable_test',
      client: MockClient((_) async => throw Exception('offline')),
    );
    await expectLater(client.login('a', 'b'), throwsStateError);
    client.close();
  });
}
