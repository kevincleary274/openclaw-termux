// Root mode: detection and run-as-root through `su -c`.
//
// This code NEVER attempts to root the device. It only detects whether
// a `su` binary is already present (Magisk or similar, installed by the
// user following docs/ROOTING-ONEPLUS-10R.md) and, when it is, runs
// commands through it.
//
// Safety: the danger check and the approval gate still apply. A blocked
// command never runs as root, and a caution command needs approval.
// `detect()` is passive (no root prompt); only `verifyRootAccess()`
// actually invokes `su`, which shows the Magisk prompt to the user.

import 'dart:io';

import 'danger_check.dart';
import 'privilege_types.dart';

/// Runs one shell command and returns its result. Injected so tests can
/// use a fake shell instead of the real device shell.
typedef ShellRunner = Future<CommandResult> Function(String command);

/// What root detection found.
class RootDetectionResult {
  const RootDetectionResult({
    required this.isRooted,
    required this.signals,
    required this.testKeysBuild,
  });

  /// True when a working `su` was found (which su, a known su path, or
  /// `su -c id` reporting uid 0). A test-keys build alone is NOT enough.
  final bool isRooted;

  /// Human-readable list of the signals that matched.
  final List<String> signals;

  /// True when the build tags contain test-keys (an engineering build).
  /// Only a hint; many rooted retail phones report release-keys.
  final bool testKeysBuild;
}

/// Pure parsing for root detection. No shell calls, fully unit tested.
class RootDetection {
  RootDetection._();

  /// Well-known locations of `su` binaries, including Magisk paths.
  static const List<String> suPaths = [
    '/system/bin/su',
    '/system/xbin/su',
    '/sbin/su',
    '/system/su',
    '/su/bin/su',
    '/su/bin/',
    '/data/local/xbin/su',
    '/data/local/bin/su',
    '/data/local/su',
    '/sbin/.magisk/busybox',
    '/magisk/.core/bin/su',
  ];

  /// `which su` output counts when it names a path ending in su.
  static bool parseWhichSu(String output) {
    final trimmed = output.trim();
    if (trimmed.isEmpty) return false;
    return trimmed
        .split('\n')
        .map((line) => line.trim())
        .any((line) => line.endsWith('/su') || line == 'su');
  }

  /// Build tags from `getprop ro.build.tags`.
  static bool parseBuildTags(String tags) {
    return tags.contains('test-keys');
  }

  /// Map of su path -> exists, from an `ls` probe.
  static bool parseSuPaths(Map<String, bool> existsByPath) {
    return existsByPath.values.any((exists) => exists);
  }

  /// Output of `su -c id` counts only when it reports uid 0.
  static bool parseIdOutput(String output) {
    return RegExp(r'uid=0\b').hasMatch(output);
  }

  /// Combine the signals into one verdict.
  static RootDetectionResult evaluate({
    required bool whichSuFound,
    required bool suPathFound,
    required bool testKeys,
    required bool idIsRoot,
  }) {
    final signals = <String>[];
    if (whichSuFound) signals.add('`which su` found a su binary');
    if (suPathFound) signals.add('a known su path exists');
    if (idIsRoot) signals.add('`su -c id` reports uid 0');
    if (testKeys) signals.add('build tags contain test-keys');
    return RootDetectionResult(
      isRooted: whichSuFound || suPathFound || idIsRoot,
      signals: signals,
      testKeysBuild: testKeys,
    );
  }
}

class RootService {
  RootService({ShellRunner? shellRunner})
      : _runShell = shellRunner ?? _defaultShellRunner;

  final ShellRunner _runShell;

  /// Default runner: the device shell via dart:io. Works in Flutter on
  /// Android; never used in tests.
  static Future<CommandResult> _defaultShellRunner(String command) async {
    final result = await Process.run('sh', ['-c', command]);
    return CommandResult(
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
      exitCode: result.exitCode,
      levelLabel: PrivilegeLevel.none.label,
    );
  }

  /// Passive detection: `which su`, known su paths, build tags.
  /// Never invokes `su`, so it never shows a root prompt.
  Future<RootDetectionResult> detect() async {
    var whichSuFound = false;
    var suPathFound = false;
    var testKeys = false;

    try {
      final which = await _runShell('which su');
      whichSuFound = RootDetection.parseWhichSu(which.stdout);
    } catch (_) {
      whichSuFound = false;
    }

    try {
      final quoted =
          RootDetection.suPaths.map((p) => "'$p'").join(' ');
      final ls = await _runShell('ls -d $quoted 2>/dev/null');
      final found = ls.stdout
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toSet();
      suPathFound =
          RootDetection.suPaths.any((p) => found.contains(p));
    } catch (_) {
      suPathFound = false;
    }

    try {
      final tags = await _runShell('getprop ro.build.tags');
      testKeys = RootDetection.parseBuildTags(tags.stdout);
    } catch (_) {
      testKeys = false;
    }

    return RootDetection.evaluate(
      whichSuFound: whichSuFound,
      suPathFound: suPathFound,
      testKeys: testKeys,
      idIsRoot: false,
    );
  }

  /// Active check: actually run `su -c id`. Shows the Magisk/root prompt
  /// to the user on first use. Call only from an explicit user action.
  /// This is a caution-rated command, so approval is required unless
  /// [approvalAlreadyGranted] is true.
  Future<bool> verifyRootAccess({bool approvalAlreadyGranted = false}) async {
    if (!approvalAlreadyGranted) {
      throw const ApprovalDeniedException(
        'Verifying root access shows a root prompt; it needs approval.',
      );
    }
    final result = await _runShell(buildSuCommand('id'));
    return RootDetection.parseIdOutput(result.stdout);
  }

  /// Run [command] as root through `su -c`.
  ///
  /// The danger check runs first: blocked commands throw
  /// [BlockedCommandException]. Caution commands need approval: either
  /// pass [approvalAlreadyGranted] (only PrivilegeService may do that,
  /// after it obtained approval itself) or the call throws
  /// [ApprovalDeniedException]. Direct callers must route through
  /// PrivilegeService instead.
  Future<CommandResult> runAsRoot(
    String command, {
    bool approvalAlreadyGranted = false,
  }) async {
    final check = DangerCheck.check(command);
    if (check.isBlocked) {
      throw BlockedCommandException(
        check.reason,
        matchedRule: check.matchedRule ?? 'unknown',
      );
    }
    if (check.needsApproval && !approvalAlreadyGranted) {
      throw const ApprovalDeniedException(
        'This command needs approval. Run it through PrivilegeService.',
      );
    }
    final result = await _runShell(buildSuCommand(command.trim()));
    return CommandResult(
      stdout: result.stdout,
      stderr: result.stderr,
      exitCode: result.exitCode,
      levelLabel: PrivilegeLevel.root.label,
    );
  }

  /// Escape a command for safe embedding in `su -c '...'`:
  /// wrap in single quotes, escaping embedded single quotes.
  static String shellEscape(String command) {
    return "'${command.replaceAll("'", "'\\''")}'";
  }

  /// Build the full `su -c '...'` invocation for [command].
  static String buildSuCommand(String command) {
    return 'su -c ${shellEscape(command.trim())}';
  }
}
