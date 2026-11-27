// The shared danger gate for ALL privilege paths.
//
// Every privileged command goes through DangerCheck.check before it runs,
// at every privilege level. A Blocked rating is a hard stop: the command
// never runs, even with root and even with explicit user approval. A
// Caution rating needs explicit user approval through the approval gate.
//
// Pure Dart, no platform calls, fully unit tested in
// test/privilege/danger_check_test.dart.
//
// Design notes:
// - Matching is case-insensitive and works on a whitespace-normalized
//   copy of the command, so `RM  -RF   /` is caught like `rm -rf /`.
// - The command is split into segments on ; && || | and newlines, and
//   each segment is checked, so `echo ok; rm -rf /` is still blocked.
// - Pipe-to-shell (curl|wget piped to sh) is checked on the whole
//   command first, because splitting on | would hide it.
// - `sudo`, `su -c`, `sh -c` and similar wrappers are unwrapped so a
//   dangerous inner command cannot hide behind a wrapper.
// - This is a denylist, not a sandbox. It catches the known destructive
//   patterns; it cannot prove an arbitrary command is safe.

/// How dangerous a command was judged to be.
enum DangerRating {
  /// No known dangerous pattern. Still runs only through a backend.
  safe,

  /// Needs explicit user approval before it runs.
  caution,

  /// Hard-blocked. Never runs at any privilege level.
  blocked,
}

class DangerCheckResult {
  const DangerCheckResult({
    required this.rating,
    required this.reason,
    this.matchedRule,
  });

  const DangerCheckResult.safe()
      : rating = DangerRating.safe,
        reason = 'No dangerous pattern found.',
        matchedRule = null;

  final DangerRating rating;
  final String reason;

  /// Short id of the rule that matched, for tests and audit logs.
  final String? matchedRule;

  bool get isSafe => rating == DangerRating.safe;
  bool get isBlocked => rating == DangerRating.blocked;
  bool get needsApproval => rating != DangerRating.safe;
}

class DangerCheck {
  DangerCheck._();

  /// Raw block-device targets. Writes to these destroy data or the OS.
  static const List<String> blockDevices = [
    'sd',
    'nvme',
    'mmcblk',
    'hd',
    'vd',
  ];

  /// Words that wrap another command and are skipped during analysis.
  static const Set<String> _wrappers = {
    'sudo',
    'command',
    'env',
    'busybox',
    'nice',
    'ionice',
    'nohup',
    'time',
    'stdbuf',
    'setsid',
  };

  /// Check one command line and return the worst rating found.
  static DangerCheckResult check(String command) {
    final trimmed = command.trim();
    if (trimmed.isEmpty) {
      return const DangerCheckResult(
        rating: DangerRating.safe,
        reason: 'Empty command, nothing to run.',
      );
    }

    final normalized = _normalize(trimmed);

    // Whole-command rules first: these span segments.
    final whole = _checkWholeCommand(normalized);
    if (whole != null) return whole;

    // Then check each segment. Blocked beats caution beats safe.
    DangerCheckResult? worstCaution;
    for (final segment in _splitSegments(normalized)) {
      final segmentResult = _checkSegment(segment);
      if (segmentResult == null) continue;
      if (segmentResult.isBlocked) return segmentResult;
      worstCaution ??= segmentResult;
    }
    if (worstCaution != null) return worstCaution;

    return const DangerCheckResult.safe();
  }

  /// Convenience: true when [check] rates the command as blocked.
  static bool isBlocked(String command) =>
      check(command).rating == DangerRating.blocked;

  /// Convenience: true when [check] rates the command as caution or worse.
  static bool needsApproval(String command) => check(command).needsApproval;

  static String _normalize(String command) {
    return command.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Split on shell separators. Quoted separators are not respected;
  /// that only makes matching stricter, never looser.
  static List<String> _splitSegments(String normalized) {
    return normalized
        .split(RegExp(r'\s*(?:&&|\|\||[;|\n])\s*'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// Rules that need the full command line (they span segments).
  static DangerCheckResult? _checkWholeCommand(String normalized) {
    // curl / wget piped straight into a shell: remote code execution.
    final pipeToShell = RegExp(
      r'\b(curl|wget)\b[^|]*\|\s*(sudo\s+)?(sh|bash|zsh|dash|ash)\b',
    );
    if (pipeToShell.hasMatch(normalized)) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'Downloading a script and piping it straight into a shell '
            'runs remote code sight unseen.',
        matchedRule: 'pipe-to-shell',
      );
    }

    // Classic fork bomb: :(){ :|:& };:
    if (RegExp(r':\(\)\s*\{\s*:').hasMatch(normalized)) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'Fork bomb: spawns processes until the device is unusable.',
        matchedRule: 'fork-bomb',
      );
    }

    // Redirecting any output onto a raw block device.
    if (_redirectsToBlockDevice(normalized)) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'Writing directly to a raw block device destroys the '
            'partition or disk it points at.',
        matchedRule: 'write-to-block-device',
      );
    }

    return null;
  }

  static bool _redirectsToBlockDevice(String normalized) {
    final devicePattern = blockDevices.join('|');
    return RegExp('>>?\\s*/dev/($devicePattern)[a-z0-9]*\\b')
        .hasMatch(normalized);
  }

  /// Check one segment (no separators left). Returns null when safe.
  static DangerCheckResult? _checkSegment(String segment) {
    // Unwrap `sh -c '...'`, `su -c '...'`, `bash -c '...'` and check the
    // inner command too, so a wrapper cannot hide a blocked command.
    final inner = _unwrapDashC(segment);
    if (inner != null) {
      final innerResult = _checkSegment(inner);
      if (innerResult != null) return innerResult;
    }

    final tokens = _tokenize(segment);
    if (tokens.isEmpty) return null;
    // Remember elevation BEFORE stripping wrappers: `sudo apt update`
    // must still rate Caution even though analysis sees `apt update`.
    final elevated = _startsElevated(tokens);
    final core = _stripWrappers(tokens);
    if (core.isEmpty) return null;

    final program = core.first;
    final args = core.skip(1).toList();

    switch (program) {
      case 'rm':
        return _checkRm(args);
      case 'mkfs':
        return const DangerCheckResult(
          rating: DangerRating.blocked,
          reason: 'mkfs formats a filesystem, destroying everything on it.',
          matchedRule: 'mkfs',
        );
      case 'dd':
        return _checkDd(segment, args);
      case 'shred':
        return _checkShred(args);
      case 'chmod':
        return _checkChmod(args);
      case 'chown':
        return _checkChown(args);
      case 'mv':
        return _checkMv(args);
      case 'cp':
      case 'cat':
        return _checkCopyToDevice(args);
      case 'sudo':
      case 'su':
        return const DangerCheckResult(
          rating: DangerRating.caution,
          reason: 'Runs with elevated privileges.',
          matchedRule: 'elevated-shell',
        );
      case 'reboot':
      case 'shutdown':
      case 'poweroff':
      case 'halt':
        return const DangerCheckResult(
          rating: DangerRating.caution,
          reason: 'Reboots or powers off the device.',
          matchedRule: 'reboot-shutdown',
        );
      case 'eval':
        return const DangerCheckResult(
          rating: DangerRating.caution,
          reason: 'eval runs a string as code; the string is hard to audit.',
          matchedRule: 'eval',
        );
      case 'kill':
        return _checkKill(args);
      case 'killall':
      case 'pkill':
        return const DangerCheckResult(
          rating: DangerRating.caution,
          reason: 'Kills processes by name; can kill the wrong ones.',
          matchedRule: 'kill-processes',
        );
      case 'systemctl':
        return _checkSystemctl(args);
      case 'service':
        return _checkService(args);
    }

    // mkfs.foo variants (mkfs.ext4, mkfs.vfat, ...) arrive here because
    // the program token is not exactly 'mkfs'.
    if (program.startsWith('mkfs.')) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'mkfs formats a filesystem, destroying everything on it.',
        matchedRule: 'mkfs',
      );
    }

    // A leading sudo/su (possibly after plain wrappers) deserves
    // caution. Note this is positional on purpose: `which su` must stay
    // Safe, so a bare contains() check on the tokens is wrong.
    if (elevated) {
      return const DangerCheckResult(
        rating: DangerRating.caution,
        reason: 'Runs with elevated privileges.',
        matchedRule: 'elevated-shell',
      );
    }

    return null;
  }

  static DangerCheckResult? _checkRm(List<String> args) {
    final flags = _flagChars(args, {'r', 'R', 'f'});
    final recursive = flags.contains('r') ||
        flags.contains('R') ||
        args.contains('--recursive');
    final operands =
        args.where((a) => !a.startsWith('-') || a == '-').toList();

    final targetsRoot = operands.any(
      (o) => o == '/' || o == '/*' || o == '/.' || o == '/..',
    );
    if (recursive && targetsRoot) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'Recursive delete of the filesystem root destroys the OS.',
        matchedRule: 'rm-rf-root',
      );
    }
    if (recursive) {
      return const DangerCheckResult(
        rating: DangerRating.caution,
        reason: 'Recursive delete; a wrong path deletes a whole tree.',
        matchedRule: 'rm-recursive',
      );
    }
    return null;
  }

  static DangerCheckResult? _checkDd(String segment, List<String> args) {
    final writesToDevice =
        args.any((a) => a.startsWith('of=/dev/')) ||
            RegExp(r'\bof=/dev/(sd|nvme|mmcblk|hd|vd)').hasMatch(segment);
    if (writesToDevice) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'dd writing to a device overwrites raw disk blocks.',
        matchedRule: 'dd-to-device',
      );
    }
    return const DangerCheckResult(
      rating: DangerRating.caution,
      reason: 'dd copies raw bytes; a wrong of= target overwrites a disk.',
      matchedRule: 'dd',
    );
  }

  static DangerCheckResult? _checkShred(List<String> args) {
    final targetsDevice =
        args.any((a) => a.startsWith('/dev/') && a != '/dev/null');
    if (targetsDevice) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'shred on a device overwrites raw disk blocks.',
        matchedRule: 'shred-device',
      );
    }
    return const DangerCheckResult(
      rating: DangerRating.caution,
      reason: 'shred overwrites files so they cannot be recovered.',
      matchedRule: 'shred',
    );
  }

  static DangerCheckResult? _checkChmod(List<String> args) {
    // Normalization lowercases the command, so -R arrives here as -r.
    // Both are accepted; chmod has no lowercase -r flag to confuse it.
    final recursive = args.any(
      (a) =>
          a == '-R' ||
          a == '-r' ||
          a == '--recursive' ||
          _isFlag(a, 'R') ||
          _isFlag(a, 'r'),
    );
    final operands =
        args.where((a) => !a.startsWith('-') || a == '-').toList();
    final mode777 = operands.isNotEmpty &&
        (operands.first == '777' || operands.first == 'a+rwx');
    final targetsRoot = operands.any((o) => o == '/' || o == '/*');

    if (recursive && mode777 && targetsRoot) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'chmod -R 777 / makes every file on the device world '
            'writable and breaks system security.',
        matchedRule: 'chmod-777-root',
      );
    }
    if (mode777) {
      return const DangerCheckResult(
        rating: DangerRating.caution,
        reason: 'chmod 777 makes files readable and writable by anyone.',
        matchedRule: 'chmod-777',
      );
    }
    return null;
  }

  static DangerCheckResult? _checkChown(List<String> args) {
    // Normalization lowercases the command, so -R arrives here as -r.
    // Both are accepted; chown has no lowercase -r flag to confuse it.
    final recursive = args.any(
      (a) =>
          a == '-R' ||
          a == '-r' ||
          a == '--recursive' ||
          _isFlag(a, 'R') ||
          _isFlag(a, 'r'),
    );
    final operands =
        args.where((a) => !a.startsWith('-') || a == '-').toList();
    final targetsRoot = operands.any((o) => o == '/' || o == '/*');
    if (recursive && targetsRoot) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'chown -R on / changes ownership of the whole OS.',
        matchedRule: 'chown-root',
      );
    }
    return null;
  }

  static DangerCheckResult? _checkMv(List<String> args) {
    final operands =
        args.where((a) => !a.startsWith('-') || a == '-').toList();
    if (operands.contains('/') && operands.contains('/dev/null')) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'Moving / to /dev/null discards the filesystem root.',
        matchedRule: 'mv-root-to-null',
      );
    }
    return null;
  }

  static DangerCheckResult? _checkCopyToDevice(List<String> args) {
    final targetsDevice = args.any(
      (a) =>
          a.startsWith('/dev/') &&
          a != '/dev/null' &&
          RegExp(r'^/dev/(sd|nvme|mmcblk|hd|vd)').hasMatch(a),
    );
    if (targetsDevice) {
      return const DangerCheckResult(
        rating: DangerRating.blocked,
        reason: 'Copying onto a raw block device overwrites disk blocks.',
        matchedRule: 'write-to-block-device',
      );
    }
    return null;
  }

  static DangerCheckResult? _checkKill(List<String> args) {
    final forceKill = args.any((a) => a == '-9' || a == '-KILL');
    if (forceKill) {
      return const DangerCheckResult(
        rating: DangerRating.caution,
        reason: 'kill -9 force-kills without letting the process clean up.',
        matchedRule: 'kill-9',
      );
    }
    return const DangerCheckResult(
      rating: DangerRating.caution,
      reason: 'Kills a process by id.',
      matchedRule: 'kill',
    );
  }

  static DangerCheckResult? _checkSystemctl(List<String> args) {
    if (args.isNotEmpty && (args.first == 'stop' || args.first == 'disable')) {
      return const DangerCheckResult(
        rating: DangerRating.caution,
        reason: 'Stopping or disabling a service can break the system or '
            'the gateway.',
        matchedRule: 'service-stop',
      );
    }
    return null;
  }

  static DangerCheckResult? _checkService(List<String> args) {
    if (args.length >= 2 && (args[1] == 'stop' || args[1] == 'disable')) {
      return const DangerCheckResult(
        rating: DangerRating.caution,
        reason: 'Stopping or disabling a service can break the system or '
            'the gateway.',
        matchedRule: 'service-stop',
      );
    }
    return null;
  }

  /// Extract the inner command from `sh -c '...'`, `su -c '...'` and
  /// friends. Returns null when the segment is not a -c wrapper.
  /// Recursion depth is capped by the caller checking only one level
  /// per segment; nested wrappers are handled by repeated calls.
  static String? _unwrapDashC(String segment) {
    final tokens = _tokenize(segment);
    final core = _stripWrappers(tokens);
    if (core.length < 3) return null;
    if (core[0] != 'sh' &&
        core[0] != 'bash' &&
        core[0] != 'su' &&
        core[0] != 'zsh' &&
        core[0] != 'dash') {
      return null;
    }
    if (core[1] != '-c') return null;
    // Join the rest: the tokenizer already removed the quotes.
    final inner = core.skip(2).join(' ');
    return inner.isEmpty ? null : inner;
  }

  /// Split on whitespace, respecting single and double quotes.
  static List<String> _tokenize(String segment) {
    final tokens = <String>[];
    final current = StringBuffer();
    String? quote;
    var hasToken = false;
    for (var i = 0; i < segment.length; i++) {
      final ch = segment[i];
      if (quote != null) {
        if (ch == quote) {
          quote = null;
        } else if (ch == '\\' && i + 1 < segment.length) {
          i++;
          current.write(segment[i]);
        } else {
          current.write(ch);
        }
        continue;
      }
      if (ch == "'" || ch == '"') {
        quote = ch;
        hasToken = true;
        continue;
      }
      if (ch == ' ' || ch == '\t') {
        if (hasToken) {
          tokens.add(current.toString());
          current.clear();
          hasToken = false;
        }
        continue;
      }
      current.write(ch);
      hasToken = true;
    }
    if (hasToken) tokens.add(current.toString());
    return tokens;
  }

  /// True when the segment starts (possibly after plain wrappers like
  /// `env` or `nice`, and their flags) with sudo/su. `which su` is NOT
  /// elevated: su as an argument to another program grants nothing.
  /// Flag values (for example the user after `sudo -u`) end the scan,
  /// so deeply wrapped elevation can rate Safe; the blocklist still
  /// catches destructive commands either way.
  static bool _startsElevated(List<String> tokens) {
    for (final token in tokens) {
      if (token == 'sudo' || token == 'su') return true;
      if (token.startsWith('-')) continue;
      if (!_wrappers.contains(token)) return false;
    }
    return false;
  }

  /// Drop leading wrapper programs (sudo, env, ...) plus the flags that
  /// belong to them, so analysis sees the real program.
  static List<String> _stripWrappers(List<String> tokens) {
    var rest = List<String>.from(tokens);
    var changed = true;
    while (changed && rest.isNotEmpty) {
      changed = false;
      final first = rest.first;
      if (_wrappers.contains(first)) {
        rest = rest.skip(1).toList();
        changed = true;
        // sudo takes flags of its own (-u user, -n, -E). Drop them and
        // the value of -u so the real program is found.
        if (first == 'sudo') {
          while (rest.isNotEmpty && rest.first.startsWith('-')) {
            final flag = rest.first;
            rest = rest.skip(1).toList();
            if ((flag == '-u' || flag == '-g') && rest.isNotEmpty) {
              rest = rest.skip(1).toList();
            }
          }
        }
      }
    }
    return rest;
  }

  /// Single-letter flags bundled in args like -rf or -R.
  static Set<String> _flagChars(List<String> args, Set<String> wanted) {
    final found = <String>{};
    for (final arg in args) {
      if (arg.startsWith('-') && !arg.startsWith('--') && arg.length > 1) {
        for (var i = 1; i < arg.length; i++) {
          if (wanted.contains(arg[i])) found.add(arg[i]);
        }
      }
    }
    return found;
  }

  static bool _isFlag(String arg, String letter) {
    return arg.startsWith('-') &&
        !arg.startsWith('--') &&
        arg.contains(letter);
  }
}
