import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/app_update.dart';

void main() {
  final release = <String, dynamic>{
    'tag_name': 'v0.5.44-pc0.1.48',
    'draft': false,
    'prerelease': false,
    'assets': [
      {
        'name': 'Simulados-v0.5.44.apk',
        'size': 123,
        'browser_download_url':
            'https://github.com/Jvtopsilva090/jv-simulados/releases/download/v0.5.44-pc0.1.48/Simulados-v0.5.44.apk',
        'digest': 'sha256:${'a' * 64}',
      },
      {'name': 'JVSimulados-0.1.48.exe', 'size': 456},
    ],
  };
  test('detects newer complete stable release numerically', () {
    expect(availableAndroidRelease(release, '0.5.43'), '0.5.44');
    expect(compareReleaseVersions('0.10.0', '0.9.9'), greaterThan(0));
    expect(availableAndroidRelease(release, '0.5.44'), isNull);
    expect(availableAndroidRelease(release, '0.6.0'), isNull);
  });
  test('selects beta independently of stable and rejects invalid assets', () {
    final beta = {...release, 'prerelease': true};
    expect(
      selectAndroidRelease([release, beta], '0.5.43', UpdateChannel.beta),
      beta,
    );
    expect(
      selectAndroidRelease([release, beta], '0.5.43', UpdateChannel.stable),
      release,
    );
    expect(
      selectAndroidRelease(
        [
          {...beta, 'assets': []},
        ],
        '0.5.43',
        UpdateChannel.beta,
      ),
      isNull,
    );
  });
  test('ignores drafts, prereleases and incomplete packages', () {
    expect(
      availableAndroidRelease({...release, 'draft': true}, '0.5.43'),
      isNull,
    );
    expect(
      availableAndroidRelease({...release, 'prerelease': true}, '0.5.43'),
      isNull,
    );
    expect(
      availableAndroidRelease({...release, 'assets': []}, '0.5.43'),
      isNull,
    );
    expect(
      availableAndroidRelease({...release, 'tag_name': 'invalid'}, '0.5.43'),
      isNull,
    );
  });
}
