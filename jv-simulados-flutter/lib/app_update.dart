import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

const androidAppVersion = '0.5.43';
const releasePage =
    'https://github.com/Jvtopsilva090/jv-simulados/releases/latest';
const githubTokenStorageKey = 'github_update_token_v1';

int compareReleaseVersions(String a, String b) {
  final left = a.split('.').map(int.parse).toList();
  final right = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (left[i] != right[i]) return left[i].compareTo(right[i]);
  }
  return 0;
}

String? availableAndroidRelease(Map<String, dynamic> data, String installed) {
  if (data['draft'] != false || data['prerelease'] != false) return null;
  final match = RegExp(
    r'^v(\d+\.\d+\.\d+)-pc(\d+\.\d+\.\d+)$',
  ).firstMatch(data['tag_name']?.toString() ?? '');
  if (match == null ||
      compareReleaseVersions(match.group(1)!, installed) <= 0) {
    return null;
  }
  final assets = data['assets'];
  if (assets is! List) return null;
  bool hasAsset(String name) => assets.any(
    (a) => a is Map && a['name'] == name && a['size'] is num && a['size'] > 0,
  );
  if (!hasAsset('Simulados-v${match.group(1)}.apk') ||
      !hasAsset('JVSimulados-${match.group(2)}.exe')) {
    return null;
  }
  return match.group(1);
}

class AppUpdateService {
  const AppUpdateService();
  static const storage = FlutterSecureStorage();

  Future<String?> check() async {
    final token = await storage.read(key: githubTokenStorageKey);
    final response = await http
        .get(
          Uri.parse(
            'https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases/latest',
          ),
          headers: {
            'Accept': 'application/vnd.github+json',
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 401 ||
        response.statusCode == 404 ||
        response.statusCode == 403) {
      throw const FormatException(
        'Confira o acesso ao repositório GitHub e o limite da API.',
      );
    }
    if (response.statusCode != 200) {
      throw const FormatException('GitHub indisponível no momento.');
    }
    return availableAndroidRelease(
      jsonDecode(response.body) as Map<String, dynamic>,
      androidAppVersion,
    );
  }

  Future<void> saveToken(String token) async {
    if (token.trim().isEmpty) {
      await storage.delete(key: githubTokenStorageKey);
    } else {
      await storage.write(key: githubTokenStorageKey, value: token.trim());
    }
  }
}
