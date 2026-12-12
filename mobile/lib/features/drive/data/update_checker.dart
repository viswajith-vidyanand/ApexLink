import 'dart:convert';
import 'dart:io';

/// Short git hash baked in by CI (`--dart-define=APP_BUILD=...`) so support
/// can confirm exactly which build is installed, and update checks can
/// compare against the published manifest build.
const String appBuildLabel = String.fromEnvironment('APP_BUILD');

/// Release version shown to users. Keep in sync with `version:` in
/// `mobile/pubspec.yaml` (the release workflow reads the manifest version
/// from pubspec) and `<Version>` in the desktop project.
const String currentAppVersion = '1.2.0';

/// Optional GitHub token for checks against the private repo. Injected by
/// CI from the `UPDATE_CHECK_TOKEN` secret; empty when unset (checks then
/// silently find nothing while the repo stays private).
const String _githubUpdateToken = String.fromEnvironment('GITHUB_UPDATE_TOKEN');

/// Stable URL of the `version.json` asset published with every release
/// (rolling `latest` tag). Override at build time with
/// `--dart-define=UPDATE_MANIFEST_URL=...` to self‑host the manifest.
const String defaultUpdateManifestUrl =
    'https://github.com/viswajith-vidyanand/ApexLink/releases/download/latest/version.json';

final class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.androidApkUrl,
    required this.releaseUrl,
    this.windowsSetupUrl = '',
    this.windowsPortableUrl = '',
    this.publishedAt = '',
  });

  final String version;
  final String build;
  final String androidApkUrl;
  final String windowsSetupUrl;
  final String windowsPortableUrl;
  final String releaseUrl;
  final String publishedAt;
}

typedef UpdateManifestFetcher = Future<String> Function(Uri uri);

UpdateInfo? parseUpdateManifest(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    String field(String name) {
      final value = decoded[name];
      return value is String ? value : '';
    }

    final info = UpdateInfo(
      version: field('version'),
      build: field('build'),
      androidApkUrl: field('androidApkUrl'),
      windowsSetupUrl: field('windowsSetupUrl'),
      windowsPortableUrl: field('windowsPortableUrl'),
      releaseUrl: field('releaseUrl'),
      publishedAt: field('publishedAt'),
    );
    if (info.androidApkUrl.isEmpty &&
        info.windowsSetupUrl.isEmpty &&
        info.releaseUrl.isEmpty) {
      return null;
    }
    return info;
  } on FormatException {
    return null;
  }
}

/// Compares dotted numeric versions (`1.2.3`); missing parts count as 0 and
/// any `+build`/`-suffix` is ignored. Returns >0 when [a] is newer.
int compareVersions(String a, String b) {
  List<int> parts(String value) {
    final core = value.split('+').first.split('-').first;
    return core
        .split('.')
        .where((part) => part.isNotEmpty)
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
  }

  final left = parts(a);
  final right = parts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l - r;
  }
  return 0;
}

bool isUpdateAvailable(
  UpdateInfo info, {
  required String currentBuild,
  required String currentVersion,
}) {
  if (compareVersions(info.version, currentVersion) < 0) {
    return false;
  }
  final manifestBuild = info.build.trim().toLowerCase();
  final build = currentBuild.trim().toLowerCase();
  if (manifestBuild.isNotEmpty && build.isNotEmpty) {
    final same =
        manifestBuild == build ||
        manifestBuild.startsWith(build) ||
        build.startsWith(manifestBuild);
    return !same;
  }
  return compareVersions(info.version, currentVersion) > 0;
}

/// Fetches and parses the latest update manifest. Returns null on any
/// network/parse failure — update checks must never crash or block the app.
Future<UpdateInfo?> fetchLatestUpdate({
  String? manifestUrl,
  String? token,
  UpdateManifestFetcher? fetcher,
}) async {
  try {
    final uri = Uri.parse(manifestUrl ?? defaultUpdateManifestUrl);
    final String body;
    if (fetcher != null) {
      body = await fetcher(uri);
    } else {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        request.headers.set(HttpHeaders.userAgentHeader, 'ApexLink-Updater');
        final effectiveToken = token ?? _githubUpdateToken;
        if (effectiveToken.isNotEmpty) {
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $effectiveToken',
          );
        }
        final response = await request.close().timeout(
          const Duration(seconds: 8),
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>();
          return null;
        }
        body = await response.transform(utf8.decoder).join();
      } finally {
        client.close(force: true);
      }
    }
    return parseUpdateManifest(body);
  } on Object {
    return null;
  }
}
