// Shared types for the privilege paths (Shizuku, root, ADB).
//
// Kept in its own file so the services can share these types without
// import cycles: privilege_service.dart imports the services, and the
// services import this file only.

/// Privilege level available on the device, lowest first.
///
/// Ordering is by power, not by preference: when several backends are
/// available, PrivilegeService prefers the least powerful one that can
/// run the command (Shizuku before root).
enum PrivilegeLevel {
  /// No privileged path available. Commands run unprivileged only.
  none,

  /// ADB (wireless or USB debugging) is on. Status only: this app never
  /// executes code over ADB itself.
  adb,

  /// Shizuku is running and this app is authorized. Shell-level (uid 2000)
  /// commands, no root needed.
  shizuku,

  /// A working `su` binary is present (Magisk or similar). Full root.
  root,
}

extension PrivilegeLevelInfo on PrivilegeLevel {
  /// Rank used to compare levels. Higher means more powerful.
  int get rank {
    switch (this) {
      case PrivilegeLevel.none:
        return 0;
      case PrivilegeLevel.adb:
        return 1;
      case PrivilegeLevel.shizuku:
        return 2;
      case PrivilegeLevel.root:
        return 3;
    }
  }

  String get label {
    switch (this) {
      case PrivilegeLevel.none:
        return 'None';
      case PrivilegeLevel.adb:
        return 'ADB';
      case PrivilegeLevel.shizuku:
        return 'Shizuku';
      case PrivilegeLevel.root:
        return 'Root';
    }
  }

  /// Plain-language explanation of what this level exposes.
  String get description {
    switch (this) {
      case PrivilegeLevel.none:
        return 'No privileged access. The agent can only do what a normal '
            'app can do.';
      case PrivilegeLevel.adb:
        return 'ADB debugging is on. The app itself runs nothing over ADB; '
            'this level only unlocks the Shizuku setup path.';
      case PrivilegeLevel.shizuku:
        return 'Shizuku grants shell-level access (uid 2000): system '
            'settings, package management and shell commands, without root.';
      case PrivilegeLevel.root:
        return 'Full root access (uid 0). The agent can read or change '
            'anything on the device. The danger blocklist still applies.';
    }
  }
}

/// Result of running one shell command through a privileged backend.
class CommandResult {
  const CommandResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
    this.levelLabel,
  });

  /// The command produced no output and exited 0. Used by fakes.
  const CommandResult.empty()
      : stdout = '',
        stderr = '',
        exitCode = 0,
        levelLabel = null;

  factory CommandResult.fromMap(Map<String, dynamic> map) {
    return CommandResult(
      stdout: map['stdout'] as String? ?? '',
      stderr: map['stderr'] as String? ?? '',
      exitCode: map['exitCode'] as int? ?? -1,
      levelLabel: map['level'] as String?,
    );
  }

  final String stdout;
  final String stderr;
  final int exitCode;

  /// Label of the backend that ran the command (for example 'Shizuku').
  final String? levelLabel;

  bool get succeeded => exitCode == 0;

  Map<String, dynamic> toMap() {
    return {
      'stdout': stdout,
      'stderr': stderr,
      'exitCode': exitCode,
      if (levelLabel != null) 'level': levelLabel,
    };
  }
}

/// Base class for privilege errors.
class PrivilegeException implements Exception {
  const PrivilegeException(this.message);

  final String message;

  @override
  String toString() => 'PrivilegeException: $message';
}

/// Thrown when a command matches the danger blocklist. Blocked commands
/// never run, at any privilege level, even with explicit approval.
class BlockedCommandException extends PrivilegeException {
  const BlockedCommandException(super.message, {required this.matchedRule});

  final String matchedRule;

  @override
  String toString() => 'BlockedCommandException: $message ($matchedRule)';
}

/// Thrown when a caution-rated command has no approval handler, or the
/// user declined approval.
class ApprovalDeniedException extends PrivilegeException {
  const ApprovalDeniedException(super.message);
}

/// Thrown when no privileged backend is available to run a command.
class NoPrivilegeBackendException extends PrivilegeException {
  const NoPrivilegeBackendException(super.message);
}
