import 'dart:convert';

import 'package:http/http.dart' as http;

const texoChatVersion = '1.1.0';
const texoChatReleaseApiUrl =
    'https://api.github.com/repos/Rafigibran/TexoChat/releases/latest';
const texoChatReleasesUrl = 'https://github.com/Rafigibran/TexoChat/releases';

class AppUpdate {
  const AppUpdate({
    required this.tag,
    required this.version,
    required this.title,
    required this.notes,
    required this.releaseUrl,
    this.apkUrl,
    this.publishedAt,
  });

  final String tag;
  final String version;
  final String title;
  final String notes;
  final String releaseUrl;
  final String? apkUrl;
  final DateTime? publishedAt;

  String get downloadUrl => apkUrl ?? releaseUrl;
}

typedef UpdateChecker = Future<AppUpdate?> Function();

Future<AppUpdate?> fetchLatestTexoChatUpdate([http.Client? client]) async {
  final ownClient = client == null;
  final effectiveClient = client ?? http.Client();
  try {
    final response = await effectiveClient
        .get(
          Uri.parse(texoChatReleaseApiUrl),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'TexoChat',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return null;
    return parseGitHubRelease(
      decoded.map((key, value) => MapEntry(key.toString(), value)),
    );
  } catch (_) {
    return null;
  } finally {
    if (ownClient) effectiveClient.close();
  }
}

AppUpdate? parseGitHubRelease(Map<String, dynamic> json) {
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name']?.toString().trim() ?? '';
  if (tag.isEmpty) return null;
  final version = normalizeVersion(tag);
  if (version.isEmpty) return null;
  String? apkUrl;
  final assets = json['assets'];
  if (assets is List) {
    for (final asset in assets.whereType<Map>()) {
      final name = asset['name']?.toString().toLowerCase() ?? '';
      final url = asset['browser_download_url']?.toString() ?? '';
      if (name.endsWith('.apk') && url.isNotEmpty) {
        apkUrl = url;
        break;
      }
    }
  }
  final notes = json['body']?.toString().trim() ?? '';
  return AppUpdate(
    tag: tag,
    version: version,
    title: json['name']?.toString().trim().isNotEmpty == true
        ? json['name'].toString().trim()
        : 'TexoChat $version',
    notes: notes.isEmpty
        ? 'Catatan rilis belum ditulis untuk versi ini.'
        : notes,
    releaseUrl: json['html_url']?.toString() ?? texoChatReleasesUrl,
    apkUrl: apkUrl,
    publishedAt: DateTime.tryParse(json['published_at']?.toString() ?? ''),
  );
}

String normalizeVersion(String value) {
  var text = value.trim();
  if (text.toLowerCase().startsWith('v')) text = text.substring(1);
  text = text.split('+').first.split('-').first.trim();
  final parts = text.split('.');
  if (parts.isEmpty || parts.any((part) => int.tryParse(part) == null)) {
    return '';
  }
  return parts.map((part) => int.parse(part).toString()).join('.');
}

bool isNewerVersion(String latest, String current) {
  List<int> parse(String value) {
    final normalized = normalizeVersion(value);
    if (normalized.isEmpty) return const [];
    return normalized.split('.').map(int.parse).toList();
  }

  final latestParts = parse(latest);
  final currentParts = parse(current);
  if (latestParts.isEmpty || currentParts.isEmpty) return false;
  final length = latestParts.length > currentParts.length
      ? latestParts.length
      : currentParts.length;
  for (var i = 0; i < length; i++) {
    final latestPart = i < latestParts.length ? latestParts[i] : 0;
    final currentPart = i < currentParts.length ? currentParts[i] : 0;
    if (latestPart != currentPart) return latestPart > currentPart;
  }
  return false;
}
