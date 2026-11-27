// Unified facade over the privilege paths.
//
// PrivilegeService is the ONLY entry point the agent and the UI should
// use to run a privileged command. It enforces, in order:
//   1. The danger check (DangerCheck). Blocked commands never run.
//   2. The approval gate for anything rated Caution or above. No approval
//      handler means no run: the gate fails closed.
//   3. Least privilege: when several backends are available, Shizuku is
//      preferred over root.
//
// Backends are injected through the [PrivilegeBackend] interface so the
// orchestration is unit testable with fakes.

import 'adb_service.dart';
import 'danger_check.dart';
import 'privilege_types.dart';
import 'root_service.dart';
import 'shizuku_service.dart';

/// One approval question shown to the user before a privileged action.
class PrivilegeApprovalRequest {
  const PrivilegeApprovalRequest({
    required this.command,
    required this.rating,
    required this.reason,
    required this.level,
    this.description,
  });

  /// The exact command that would run.
  final String command;

  final DangerRating rating;

  /// Why the danger gate rated it this way.
  final String reason;

  /// The privilege level it would run at.
  final PrivilegeLevel level;

  /// Optional plain-language description of what the command does.
  final String? description;
}

/// Ask the user whether a privileged action may run.
/// Return true to allow, false to deny.
typedef PrivilegeApprovalHandler = Future<bool> Function(
  PrivilegeApprovalRequest request,
);

/// One way to run a privileged command (Shizuku, root, ...).
abstract class PrivilegeBackend {
  PrivilegeLevel get level;

  /// True when this backend can run a command right now.
  Future<bool> isAvailable();

  /// Run [command] and return its result. Implementations must run the
  /// danger check again themselves (defense in depth); the facade has
  /// already obtained approval, so [approvalAlreadyGranted] tells the
  /// backend not to ask a second time.
  Future<CommandResult> run(
    String command, {
    bool approvalAlreadyGranted = false,
  });
}

/// Shizuku backend: shell-level commands through the Shizuku binder.
class ShizukuBackend implements PrivilegeBackend {
  ShizukuBackend([ShizukuService? service])
      : _service = service ?? ShizukuService();

  final ShizukuService _service;

  @override
  PrivilegeLevel get level => PrivilegeLevel.shizuku;

  @override
  Future<bool> isAvailable() async {
    try {
      return await _service.isReady();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<CommandResult> run(
    String command, {
    bool approvalAlreadyGranted = false,
  }) {
    return _service.executeCommand(
      command,
      approvalAlreadyGranted: approvalAlreadyGranted,
    );
  }
}

/// Root backend: commands through `su -c`.
class RootBackend implements PrivilegeBackend {
  RootBackend([RootService? service]) : _service = service ?? RootService();

  final RootService _service;

  @override
  PrivilegeLevel get level => PrivilegeLevel.root;

  @override
  Future<bool> isAvailable() async {
    try {
      final detection = await _service.detect();
      return detection.isRooted;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<CommandResult> run(
    String command, {
    bool approvalAlreadyGranted = false,
  }) {
    return _service.runAsRoot(
      command,
      approvalAlreadyGranted: approvalAlreadyGranted,
    );
  }
}

/// Pure resolver for the privilege level state machine.
///
/// Precedence is root > shizuku > adb > none. Separated from the service
/// so the state machine is unit testable without any platform calls.
class PrivilegeLevelResolver {
  PrivilegeLevelResolver._();

  static PrivilegeLevel resolve({
    required bool isRooted,
    required bool shizukuReady,
    required bool adbReady,
  }) {
    if (isRooted) return PrivilegeLevel.root;
    if (shizukuReady) return PrivilegeLevel.shizuku;
    if (adbReady) return PrivilegeLevel.adb;
    return PrivilegeLevel.none;
  }
}

class PrivilegeService {
  PrivilegeService({
    List<PrivilegeBackend>? backends,
    AdbService? adbService,
    this.approvalHandler,
  })  : _backends = backends ?? [ShizukuBackend(), RootBackend()],
        _adbService = adbService ?? AdbService();

  final List<PrivilegeBackend> _backends;
  final AdbService _adbService;

  /// Handler asked before any Caution-or-above action runs. Null means
  /// the gate fails closed: nothing rated Caution or above runs.
  PrivilegeApprovalHandler? approvalHandler;

  /// Detect the highest privilege level available right now.
  Future<PrivilegeLevel> detectLevel() async {
    var rooted = false;
    var shizukuReady = false;
    for (final backend in _backends) {
      bool available = false;
      try {
        available = await backend.isAvailable();
      } catch (_) {
        available = false;
      }
      if (!available) continue;
      if (backend.level == PrivilegeLevel.root) rooted = true;
      if (backend.level == PrivilegeLevel.shizuku) shizukuReady = true;
    }
    final adbReady = await _adbService.isWirelessDebuggingEnabled().catchError(
          (_) => false,
        );
    return PrivilegeLevelResolver.resolve(
      isRooted: rooted,
      shizukuReady: shizukuReady,
      adbReady: adbReady,
    );
  }

  /// Backends that can run a command right now, least privilege first.
  Future<List<PrivilegeBackend>> availableBackends() async {
    final available = <PrivilegeBackend>[];
    for (final backend in _backends) {
      try {
        if (await backend.isAvailable()) available.add(backend);
      } catch (_) {
        // An unhealthy backend is simply not available.
      }
    }
    available.sort((a, b) => a.level.rank.compareTo(b.level.rank));
    return available;
  }

  /// Run [command] through the best available privileged backend.
  ///
  /// Always runs the danger check first. Blocked commands throw
  /// [BlockedCommandException] and never run. Caution commands need the
  /// approval handler to allow them, or [ApprovalDeniedException] is
  /// thrown. With no backend available, [NoPrivilegeBackendException]
  /// is thrown.
  ///
  /// When [preferLevel] is given, only a backend at that level is used.
  Future<CommandResult> runPrivilegedCommand(
    String command, {
    String? description,
    PrivilegeLevel? preferLevel,
  }) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) {
      throw const PrivilegeException('Refusing to run an empty command.');
    }

    // Step 1: danger check. This is a hard gate, not a warning.
    final check = DangerCheck.check(trimmed);
    if (check.isBlocked) {
      throw BlockedCommandException(
        check.reason,
        matchedRule: check.matchedRule ?? 'unknown',
      );
    }

    // Step 2: pick the backend (least privilege first).
    final available = await availableBackends();
    final candidates = preferLevel == null
        ? available
        : available.where((b) => b.level == preferLevel).toList();
    if (candidates.isEmpty) {
      throw NoPrivilegeBackendException(
        preferLevel == null
            ? 'No privileged backend is available. Enable Shizuku or root '
                'first.'
            : 'No ${preferLevel.label} backend is available.',
      );
    }
    final backend = candidates.first;

    // Step 3: approval gate for anything rated Caution or above.
    if (check.needsApproval) {
      final handler = approvalHandler;
      if (handler == null) {
        throw const ApprovalDeniedException(
          'This command needs approval, but no approval handler is set.',
        );
      }
      final allowed = await handler(
        PrivilegeApprovalRequest(
          command: trimmed,
          rating: check.rating,
          reason: check.reason,
          level: backend.level,
          description: description,
        ),
      );
      if (!allowed) {
        throw const ApprovalDeniedException(
          'The user declined to run this command.',
        );
      }
    }

    // Step 4: run. The backend re-checks the danger list itself.
    return backend.run(trimmed, approvalAlreadyGranted: true);
  }
}
