import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

bool isPublicBetaKey(String key) {
  if (key.startsWith('sb_publishable_')) return true;
  try {
    final parts = key.split('.');
    if (parts.length != 3) return false;
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map && payload['role'] == 'anon';
  } catch (_) {
    return false;
  }
}

/// Optional private beta. Only public project configuration belongs in the build.
class BetaClient {
  BetaClient({http.Client? client, String? url, String? publicKey})
    : _client = client ?? http.Client(),
      url = url ?? const String.fromEnvironment('JV_BETA_URL'),
      publicKey =
          publicKey ?? const String.fromEnvironment('JV_BETA_PUBLIC_KEY');
  final http.Client _client;
  final String url, publicKey;
  String? _token;
  String? _verifier;
  final _secure = const FlutterSecureStorage();
  Future<Uri> googleAuthorization(String redirect) async {
    if (!configured) throw StateError('Servidor beta não configurado.');
    final random = Random.secure();
    _verifier = base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    await _secure.write(key: 'beta_pkce_verifier', value: _verifier);
    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(_verifier!)).bytes)
        .replaceAll('=', '');
    return Uri.parse(
      '${url.replaceFirst(RegExp(r'/$'), '')}/auth/v1/authorize',
    ).replace(
      queryParameters: {
        'provider': 'google',
        'redirect_to': redirect,
        'code_challenge': challenge,
        'code_challenge_method': 's256',
      },
    );
  }

  Future<void> completeGoogle(Uri callback) async {
    final code = callback.queryParameters['code'];
    _verifier ??= await _secure.read(key: 'beta_pkce_verifier');
    if (code == null || _verifier == null) {
      throw StateError('Retorno de login inválido. Inicie novamente.');
    }
    final data = await _post('/auth/v1/token?grant_type=pkce', {
      'auth_code': code,
      'code_verifier': _verifier,
    });
    _verifier = null;
    await _secure.delete(key: 'beta_pkce_verifier');
    final token = data['access_token'];
    if (token is! String || token.isEmpty) throw StateError('Sessão inválida.');
    _token = token;
  }

  bool get configured {
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'https' ||
            (uri.scheme == 'http' &&
                ['localhost', '127.0.0.1', '10.0.2.2'].contains(uri.host))) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        uri.query.isEmpty &&
        uri.fragment.isEmpty &&
        publicKey.isNotEmpty &&
        isPublicBetaKey(publicKey);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool auth = false,
  }) async {
    if (!configured) throw StateError('Beta privada ainda não configurada.');
    if (auth && _token == null) throw StateError('Entre na conta beta.');
    final request =
        http.Request(
            'POST',
            Uri.parse('${url.replaceFirst(RegExp(r'/$'), '')}$path'),
          )
          ..followRedirects = false
          ..headers.addAll({
            'apikey': publicKey,
            'content-type': 'application/json',
            if (auth) 'authorization': 'Bearer $_token',
          })
          ..body = jsonEncode(body);
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      final response = await http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(switch (response.statusCode) {
          401 => 'Sessão inválida. Entre novamente.',
          403 => 'Conta sem acesso à beta.',
          429 => 'Limite de uso atingido.',
          _ =>
            'Beta indisponível (HTTP ${response.statusCode}). O treino offline continua disponível.',
        });
      }
      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) {
        throw const FormatException('Resposta inválida.');
      }
      return data;
    } on StateError {
      rethrow;
    } catch (_) {
      throw StateError(
        'Não foi possível conectar à beta. O treino offline continua disponível.',
      );
    }
  }

  Future<void> login(String email, String password) async {
    _token = null;
    final data = await _post('/auth/v1/token?grant_type=password', {
      'email': email,
      'password': password,
    });
    final token = data['access_token'];
    if (token is! String || token.isEmpty) throw StateError('Sessão inválida.');
    _token = token;
  }

  void logout() => _token = null;
  Future<Map<String, dynamic>> start(String topic, int count) => _post(
    '/functions/v1/beta-exam',
    {'action': 'start', 'topic': topic, 'count': count},
    auth: true,
  );
  Future<Map<String, dynamic>> finish(String id, List<int> answers) => _post(
    '/functions/v1/beta-exam',
    {'action': 'finish', 'id': id, 'answers': answers},
    auth: true,
  );
  Future<List<dynamic>> history() async {
    final data = await _post('/functions/v1/beta-exam', {
      'action': 'history',
    }, auth: true);
    // Edge responses wrap history as an object for a consistent client contract.
    return data['sessions'] as List<dynamic>;
  }

  void close() => _client.close();
}
