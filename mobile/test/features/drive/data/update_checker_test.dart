import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/features/drive/data/update_checker.dart';

const _manifest = '''
{
  "version": "1.2.0",
  "build": "abc1234",
  "publishedAt": "2026-12-08T00:00:00Z",
  "androidApkUrl": "https://example.com/ApexLink-android.apk",
  "windowsSetupUrl": "https://example.com/ApexLink-Setup-win-x64.exe",
  "windowsPortableUrl": "https://example.com/ApexLink-Bridge-win-x64.exe",
  "releaseUrl": "https://example.com/releases/tag/latest"
}
''';

void main() {
  test('parses release manifest fields', () {
    final info = parseUpdateManifest(_manifest);

    expect(info, isNotNull);
    expect(info!.version, '1.2.0');
    expect(info.build, 'abc1234');
    expect(info.androidApkUrl, contains('ApexLink-android.apk'));
    expect(info.windowsSetupUrl, contains('Setup'));
    expect(info.releaseUrl, contains('/releases/tag/latest'));
  });

  test('malformed or empty manifests parse to null', () {
    expect(parseUpdateManifest('not json'), isNull);
    expect(parseUpdateManifest('{}'), isNull);
    expect(parseUpdateManifest('{"version":"1.2.0"}'), isNull);
  });

  test('ignores manifest when running a newer version than manifest', () {
    final info = parseUpdateManifest(_manifest)!;
    expect(
      isUpdateAvailable(info, currentBuild: 'def5678', currentVersion: '1.3.0'),
      isFalse,
    );
  });

  test('update available when build differs (short vs full sha)', () {
    final info = parseUpdateManifest(_manifest)!;
    expect(
      isUpdateAvailable(info, currentBuild: 'def5678', currentVersion: '1.2.0'),
      isTrue,
    );
    expect(
      isUpdateAvailable(
        info,
        currentBuild: 'abc1234deadbeef',
        currentVersion: '1.0.0',
      ),
      isFalse,
    );
    expect(
      isUpdateAvailable(info, currentBuild: 'ABC1234', currentVersion: '1.0.0'),
      isFalse,
    );
  });

  test('falls back to version compare when build ids are missing', () {
    const info = UpdateInfo(
      version: '1.2.0',
      build: '',
      androidApkUrl: 'https://example.com/app.apk',
      releaseUrl: '',
    );
    expect(
      isUpdateAvailable(info, currentBuild: '', currentVersion: '1.1.9'),
      isTrue,
    );
    expect(
      isUpdateAvailable(info, currentBuild: '', currentVersion: '1.2.0'),
      isFalse,
    );
    expect(
      isUpdateAvailable(info, currentBuild: '', currentVersion: '2.0.0'),
      isFalse,
    );
  });

  test(
    'fetchLatestUpdate uses injected fetcher and swallows failures',
    () async {
      final info = await fetchLatestUpdate(fetcher: (_) async => _manifest);
      expect(info?.build, 'abc1234');

      final failed = await fetchLatestUpdate(
        fetcher: (_) async => throw const SocketException('offline'),
      );
      expect(failed, isNull);
    },
  );
}
