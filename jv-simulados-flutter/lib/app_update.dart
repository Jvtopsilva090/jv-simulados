import 'dart:convert';
import 'package:flutter/services.dart';

import 'package:http/http.dart' as http;

const androidAppVersion = '0.5.50';
const releasePage =
    'https://github.com/Jvtopsilva090/jv-simulados/releases/latest';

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

  Future<void> downloadAndInstall() async {
    final response = await http
        .get(
          Uri.parse(
            'https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases/latest',
          ),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw StateError('GitHub indisponível.');
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final version = availableAndroidRelease(data, androidAppVersion);
    if (version == null) {
      throw StateError('Nenhuma versão estável mais recente.');
    }
    final name = 'Simulados-v$version.apk';
    final asset = (data['assets'] as List).cast<Map>().firstWhere(
      (a) => a['name'] == name,
    );
    final expected =
        'https://github.com/Jvtopsilva090/jv-simulados/releases/download/${data['tag_name']}/$name';
    final digest = asset['digest']?.toString() ?? '';
    if (asset['browser_download_url'] != expected ||
        !RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)) {
      throw StateError('APK sem endereço ou SHA-256 verificável.');
    }
    await const MethodChannel('br.com.jvsimulados/update').invokeMethod<void>(
      'install',
      {
        'url': expected,
        'sha256': digest.substring(7),
        'size': asset['size'],
        'name': name,
      },
    );
  }

  Future<String?> check() async {
    final response = await http
        .get(
          Uri.parse(
            'https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases/latest',
          ),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 401 ||
        response.statusCode == 404 ||
        response.statusCode == 403) {
      throw const FormatException(
        'Confira a conexão ou o limite de consultas ao GitHub.',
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
}
