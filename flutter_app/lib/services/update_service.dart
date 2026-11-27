import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants.dart';

class UpdateResult {
  final String latest;
  final String url;
  final bool available;

  const UpdateResult({
    required this.latest,
    required this.url,
    required this.available,
  });
}

class UpdateService {
  static Future<UpdateResult> check() async {
    // The fork ships with a placeholder repository URL until the user
    // publishes the fork and replaces YOUR-GITHUB-USER in constants.dart.
    // Fail fast with a clear message instead of hitting the GitHub API
    // with a URL that can only 404. The caller shows the message.
    if (AppConstants.githubApiLatestRelease.contains('YOUR-GITHUB-USER')) {
      throw Exception(
        'Update check is not configured yet: replace YOUR-GITHUB-USER '
        'in constants.dart with your GitHub username after publishing '
        'the fork (see docs/BUILD-GUIDE.md).',
      );
    }
    final response = await http.get(
      Uri.parse(AppConstants.githubApiLatestRelease),
      headers: {'Accept': 'application/vnd.github.v3+json'},
    );

    if (response.statusCode != 200) {
      throw Exception('GitHub API returned ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final tagName = data['tag_name'] as String;
    final htmlUrl = data['html_url'] as String;

    // Strip leading 'v' if present
    final latest = tagName.startsWith('v') ? tagName.substring(1) : tagName;
    final available = _isNewer(latest, AppConstants.version);

    return UpdateResult(latest: latest, url: htmlUrl, available: available);
  }

  /// Returns true if [remote] is newer than [local] by semver comparison.
  /// Non-numeric segments (for example a pre-release suffix) count as 0
  /// instead of throwing, so a oddly-shaped tag never breaks the check.
  static bool _isNewer(String remote, String local) {
    final r = remote.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final l = local.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }
}
