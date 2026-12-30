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
      url = url ?? const String.fromEnvironment('JV_BETA_URL', defaultValue: 'https://kcpejfuprqksqliijhot.supabase.co'),
      publicKey =
          publicKey ?? const String.fromEnvironment('JV_BETA_PUBLIC_KEY', defaultValue: 'sb_publishable_A-6rnhJDElrSno24ebF4Ew_X_aJueVD');
  final http.Client _client;
  String url, publicKey;
  Future<void> loadConfiguration() async {
    if (url.isNotEmpty && publicKey.isNotEmpty) return;
    final raw = await _secure.read(key: 'jv_beta_config_v1');
    if (raw == null) return;
    final data = jsonDecode(raw) as Map<String,dynamic>;
    url = data['url'] as String;
    publicKey = data['publicKey'] as String;
  }
  Future<void> configure(String projectUrl, String key) async {
    final candidate = BetaClient(url: projectUrl.trim(), publicKey: key.trim());
    final valid = candidate.configured;
    candidate.close();
    if (!valid) throw StateError('Informe uma URL HTTPS e uma chave publicável do projeto.');
    await logout();
    url = projectUrl.trim(); publicKey = key.trim();
    await _secure.write(key: 'jv_beta_config_v1', value: jsonEncode({'url':url,'publicKey':publicKey}));
  }
  String? _token;
  String? _refresh;
  DateTime? _expires;
  bool get signedIn => _token != null;
  Future<void> _remember(Map<String, dynamic> data) async {
    final token = data['access_token'], refresh = data['refresh_token'];
    if (token is! String ||
        token.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw StateError('Sessão inválida.');
    }
    _token = token;
    _refresh = refresh;
    _expires = DateTime.now().add(
      Duration(seconds: (data['expires_in'] as num?)?.toInt() ?? 3600),
    );
    await _secure.write(
      key: 'jv_beta_session_v1',
      value: jsonEncode({
        'access_token': token,
        'refresh_token': refresh,
        'expires_at': _expires!.millisecondsSinceEpoch,
      }),
    );
  }

  Future<bool> restore() async {
    await loadConfiguration();
    if (!configured) return false;
    final raw = await _secure.read(key: 'jv_beta_session_v1');
    if (raw == null) return false;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _token = data['access_token'] as String?;
      _refresh = data['refresh_token'] as String?;
      _expires = DateTime.fromMillisecondsSinceEpoch(data['expires_at'] as int);
      if (_token == null || _refresh == null) throw const FormatException();
      await ensureSession();
      return true;
    } catch (_) {
      _token = null;
      _refresh = null;
      rethrow; // Keep the protected session for retry after network failure.
    }
  }

  Future<void> ensureSession() async {
    if (_refresh == null) throw StateError('Entre na conta beta.');
    if (_expires != null &&
        _expires!.isAfter(DateTime.now().add(const Duration(seconds: 60)))) {
      return;
    }
    final data = await _post('/auth/v1/token?grant_type=refresh_token', {
      'refresh_token': _refresh,
    });
    await _remember(data);
  }

  Future<void> recover(String email, String redirect) async {
    final random = Random.secure();
    final verifier = base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    await _secure.write(key: 'beta_pkce_verifier', value: verifier);
    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    await _post(
      '/auth/v1/recover?redirect_to=${Uri.encodeComponent(redirect)}',
      {
        'email': email,
        'code_challenge': challenge,
        'code_challenge_method': 's256',
      },
    );
  }

  Future<void> setPassword(String password) async {
    await ensureSession();
    final request =
        http.Request(
            'PUT',
            Uri.parse('${url.replaceFirst(RegExp(r'/$'), '')}/auth/v1/user'),
          )
          ..followRedirects = false
          ..headers.addAll({
            'apikey': publicKey,
            'authorization': 'Bearer $_token',
            'content-type': 'application/json',
          })
          ..body = jsonEncode({'password': password});
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Não foi possível alterar a senha.');
    }
  }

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
    await _remember(data);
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

  Future<Map<String,dynamic>> authSettings() async {
    if (!configured) throw StateError('Servidor beta não configurado.');
    final response = await _client.get(
      Uri.parse('${url.replaceFirst(RegExp(r'/$'), '')}/auth/v1/settings'),
      headers: {'apikey': publicKey},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw StateError('Não foi possível consultar o login.');
    return jsonDecode(response.body) as Map<String,dynamic>;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    bool auth = false,
  }) async {
    if (!configured) throw StateError('Beta privada ainda não configurada.');
    if (auth) await ensureSession();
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
    await _remember(data);
  }

  Future<void> logout() async {
    _token = null;
    _refresh = null;
    _expires = null;
    await _secure.delete(key: 'jv_beta_session_v1');
    await _secure.delete(key: 'beta_pkce_verifier');
  }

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
