import 'dart:convert';
import 'package:flutter/services.dart';

import 'package:http/http.dart' as http;

const androidAppVersion = '0.5.57';
const releasePage = 'https://github.com/Jvtopsilva090/jv-simulados/releases';

enum UpdateChannel { beta, stable }

int compareReleaseVersions(String a, String b) {
  final left = a.split('.').map(BigInt.parse).toList();
  final right = b.split('.').map(BigInt.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (left[i] != right[i]) return left[i].compareTo(right[i]);
  }
  return 0;
}

Map<String, dynamic>? selectAndroidRelease(
  List<dynamic> releases,
  String installed,
  UpdateChannel channel,
) {
  Map<String, dynamic>? best;
  String? bestVersion;
  for (final raw in releases) {
    if (raw is! Map<String, dynamic> ||
        raw['draft'] != false ||
        raw['prerelease'] != (channel == UpdateChannel.beta)) {
      continue;
    }
    final tag = RegExp(
      r'^v(\d+\.\d+\.\d+)-pc(\d+\.\d+\.\d+)$',
    ).firstMatch(raw['tag_name']?.toString() ?? '');
    if (tag == null || compareReleaseVersions(tag.group(1)!, installed) <= 0) {
      continue;
    }
    final assets = raw['assets'];
    if (assets is! List) continue;
    final name = 'Simulados-v${tag.group(1)}.apk';
    final expected =
        'https://github.com/Jvtopsilva090/jv-simulados/releases/download/${raw['tag_name']}/$name';
    final valid = assets.any(
      (a) =>
          a is Map &&
          a['name'] == name &&
          a['size'] is num &&
          a['size'] > 0 &&
          a['browser_download_url'] == expected &&
          RegExp(
            r'^sha256:[0-9a-fA-F]{64}$',
          ).hasMatch(a['digest']?.toString() ?? ''),
    );
    if (!valid) continue;
    if (bestVersion == null ||
        compareReleaseVersions(tag.group(1)!, bestVersion) > 0) {
      best = raw;
      bestVersion = tag.group(1);
    }
  }
  return best;
}

String? availableAndroidRelease(Map<String, dynamic> data, String installed) {
  final release = selectAndroidRelease([data], installed, UpdateChannel.stable);
  return release == null
      ? null
      : (release['tag_name'] as String).split('-pc').first.substring(1);
}

class UpdateFailure implements Exception {
  final String message;
  const UpdateFailure(this.message);
  @override
  String toString() => message;
}

class AppUpdateService {
  const AppUpdateService();

  Future<Map<String, dynamic>?> checkRelease(UpdateChannel channel) async {
    try {
      final response = await http
          .get(
            Uri.parse(
              'https://api.github.com/repos/Jvtopsilva090/jv-simulados/releases?per_page=100',
            ),
            headers: {
              'Accept': 'application/vnd.github+json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 403 || response.statusCode == 429) {
        throw const UpdateFailure(
          'GitHub recusou a consulta ou atingiu o limite de acessos. Tente mais tarde.',
        );
      }
      if (response.statusCode == 401 || response.statusCode == 404) {
        throw const UpdateFailure(
          'Repositório indisponível ou acesso não autorizado.',
        );
      }
      if (response.statusCode != 200) {
        throw const UpdateFailure('GitHub indisponível no momento.');
      }
      final data = jsonDecode(response.body);
      if (data is! List) {
        throw const UpdateFailure('Resposta de releases inválida.');
      }
      return selectAndroidRelease(data, androidAppVersion, channel);
    } on UpdateFailure {
      rethrow;
    } catch (_) {
      throw const UpdateFailure(
        'Falha de rede ao consultar o GitHub. Confira sua conexão.',
      );
    }
  }

  Future<String?> check({UpdateChannel channel = UpdateChannel.beta}) async {
    final release = await checkRelease(channel);
    return release == null
        ? null
        : (release['tag_name'] as String).split('-pc').first.substring(1);
  }

  Future<void> downloadAndInstall({
    UpdateChannel channel = UpdateChannel.beta,
  }) async {
    final data = await checkRelease(channel);
    if (data == null) {
      throw const UpdateFailure('Nenhuma versão mais recente neste canal.');
    }
    final version = (data['tag_name'] as String)
        .split('-pc')
        .first
        .substring(1);
    final name = 'Simulados-v$version.apk';
    final asset = (data['assets'] as List).cast<Map>().firstWhere(
      (a) => a['name'] == name,
    );
    await const MethodChannel(
      'br.com.jvsimulados/update',
    ).invokeMethod<void>('install', {
      'url': asset['browser_download_url'],
      'sha256': (asset['digest'] as String).substring(7),
      'size': asset['size'],
      'name': name,
    });
  }
}
