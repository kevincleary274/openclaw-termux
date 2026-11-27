// Opt-in all-files access, with the safety this project learned the
// hard way.
//
// Background: upstream BootstrapManager once followed a symlink during
// a delete and destroyed user photos (#67, #63). The rules below exist
// because of that incident and must not be weakened:
//   1. Nothing is read, written or deleted outside a user-approved root.
//   2. Every path is canonicalized and boundary-checked against its root.
//   3. Deletes REFUSE to follow symlinks: if the target or any path
//      component is a symlink, the delete is refused outright.
//   4. Path traversal (`..` escaping the root) is rejected.
//   5. System roots (/, /system, /data, /proc, /sys, /dev, ...) can
//      never be approved as roots.
//
// All-files access itself (MANAGE_EXTERNAL_STORAGE) is opt-in and
// default-off: the user grants it from Android Settings, and can revoke
// it there at any time. Without it, this service still works inside the
// app's own directories and any root the OS lets it reach.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when a path fails a safety check.
class SafePathException implements Exception {
  const SafePathException(this.message);

  final String message;

  @override
  String toString() => 'SafePathException: $message';
}

/// One directory entry returned by [SafeStorageService.listDirectory].
class SafeEntry {
  const SafeEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.isSymlink,
    this.size,
  });

  final String path;
  final String name;
  final bool isDirectory;
  final bool isSymlink;

  /// File size in bytes, null for directories.
  final int? size;
}

/// Pure path safety helpers. The string-only methods are unit tested
/// without touching the filesystem; the on-disk methods use dart:io.
class SafePath {
  SafePath._();

  /// Lexically normalize an absolute path: collapse `.` and `..`,
  /// remove duplicate separators, drop a trailing slash (except root).
  /// Does NOT touch the filesystem, so it cannot resolve symlinks.
  /// Throws [SafePathException] for relative paths and for `..`
  /// escaping the filesystem root.
  static String canonicalize(String path) {
    final normalized = path.replaceAll('\\', '/');
    if (!normalized.startsWith('/')) {
      throw const SafePathException(
        'Only absolute paths are allowed.',
      );
    }
    final parts = <String>[];
    for (final part in normalized.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isEmpty) {
          throw const SafePathException(
            'Path traversal escapes the filesystem root.',
          );
        }
        parts.removeLast();
        continue;
      }
      parts.add(part);
    }
    return '/${parts.join('/')}';
  }

  /// True when [path] is [root] itself or lives under it, after both
  /// are canonicalized. Lexical only; use [canonicalizeOnDisk] first
  /// when symlinks may be involved.
  static bool isWithin(String root, String path) {
    final cleanRoot = canonicalize(root);
    final cleanPath = canonicalize(path);
    if (cleanRoot == '/') return true;
    return cleanPath == cleanRoot ||
        cleanPath.startsWith('$cleanRoot/');
  }

  /// Resolve [path] against [root] and verify it stays inside [root].
  /// [path] may be absolute or relative to [root]. Returns the
  /// canonicalized absolute path. Throws [SafePathException] on escape.
  static String resolveWithinRoot(String root, String path) {
    final cleanRoot = canonicalize(root);
    final absolute = path.startsWith('/')
        ? canonicalize(path)
        : canonicalize(p.join(cleanRoot, path));
    if (!isWithin(cleanRoot, absolute)) {
      throw SafePathException(
        'Path $path escapes approved root $cleanRoot.',
      );
    }
    return absolute;
  }

  /// True when [path] itself is a symlink. Uses the filesystem.
  /// (FileSystemEntity.isLink is async; typeSync with followLinks false
  /// is the sync equivalent.)
  static bool isSymlink(String path) {
    try {
      return FileSystemEntity.typeSync(path, followLinks: false) ==
          FileSystemEntityType.link;
    } catch (_) {
      return false;
    }
  }

  /// True when [path] or any of its parent components (below /) is a
  /// symlink. Used before deletes and writes.
  static bool containsSymlink(String path) {
    var current = canonicalize(path);
    while (true) {
      if (isSymlink(current)) return true;
      final parent = p.dirname(current);
      if (parent == current) return false;
      current = parent;
    }
  }

  /// Canonicalize [path] resolving symlinks on disk: the existing
  /// ancestor chain is resolved with resolveSymbolicLinks, then the
  /// remaining (not yet existing) tail is appended lexically.
  /// The result is the REAL location the OS would reach.
  static Future<String> canonicalizeOnDisk(String path) async {
    final clean = canonicalize(path);
    // Walk up to the nearest existing ancestor.
    var existing = clean;
    final tail = <String>[];
    while (!_entityExists(existing) && existing != '/') {
      tail.insert(0, p.basename(existing));
      existing = p.dirname(existing);
    }
    String resolved;
    if (existing == '/') {
      resolved = '/';
    } else {
      resolved = await File(existing).resolveSymbolicLinks().catchError(
            (_) => existing,
          );
      // resolveSymbolicLinks on a directory works through Link too;
      // fall back to the lexical path when the entity type differs.
      if (resolved == existing) {
        final type = FileSystemEntity.typeSync(existing);
        if (type == FileSystemEntityType.directory) {
          resolved =
              await Directory(existing).resolveSymbolicLinks().catchError(
                    (_) => existing,
                  );
        }
      }
    }
    var result = resolved;
    for (final part in tail) {
      result = p.join(result, part);
    }
    return canonicalize(result);
  }

  static bool _entityExists(String path) {
    try {
      return FileSystemEntity.typeSync(path) !=
          FileSystemEntityType.notFound;
    } catch (_) {
      return false;
    }
  }
}

class SafeStorageService {
  SafeStorageService({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _rootsPrefsKey = 'safe_storage_roots_v1';

  /// Roots that can never be approved. Approving any of these (or
  /// anything under the directory ones) would expose the OS itself.
  static const List<String> forbiddenRoots = [
    '/',
    '/system',
    '/vendor',
    '/product',
    '/apex',
    '/odm',
    '/oem',
    '/data',
    '/proc',
    '/sys',
    '/dev',
  ];

  /// Safety cap for recursive deletes: refuse to delete a tree with
  /// more entries than this, so a wrong root cannot wipe a whole disk.
  static const int maxRecursiveDeleteEntries = 5000;

  final SharedPreferences? _prefs;

  Future<SharedPreferences> _preferences() async {
    return _prefs ?? await SharedPreferences.getInstance();
  }

  /// True when the app holds MANAGE_EXTERNAL_STORAGE (Android 11+).
  /// On older Android this checks the legacy storage permission.
  Future<bool> hasAllFilesAccess() async {
    if (!Platform.isAndroid) return false;
    final status = await Permission.manageExternalStorage.status;
    if (status.isGranted) return true;
    // On Android 10 and below the legacy permission is the real gate.
    if (await _isLegacyAndroid()) {
      return Permission.storage.status.isGranted;
    }
    return false;
  }

  /// Ask for all-files access. On Android 11+ this opens the system
  /// Settings page (MANAGE_EXTERNAL_STORAGE cannot be requested with a
  /// normal permission dialog); the user grants it there. Returns true
  /// only when access is actually held afterwards.
  Future<bool> requestAllFilesAccess() async {
    if (!Platform.isAndroid) return false;
    if (await _isLegacyAndroid()) {
      final status = await Permission.storage.request();
      return status.isGranted;
    }
    var status = await Permission.manageExternalStorage.status;
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return hasAllFilesAccess();
    }
    status = await Permission.manageExternalStorage.request();
    return status.isGranted;
  }

  /// True on Android 10 and below, where MANAGE_EXTERNAL_STORAGE does
  /// not exist. Parsed from Platform.version defensively.
  Future<bool> _isLegacyAndroid() async {
    try {
      final version = Platform.version;
      final match = RegExp(r'android (\d+)').firstMatch(version);
      if (match == null) return false;
      final sdk = int.tryParse(match.group(1) ?? '') ?? 99;
      return sdk <= 29;
    } catch (_) {
      return false;
    }
  }

  /// Approved roots, canonicalized. Empty by default: nothing is
  /// accessible until the user approves a root.
  Future<List<String>> approvedRoots() async {
    final prefs = await _preferences();
    final raw = prefs.getStringList(_rootsPrefsKey) ?? [];
    return raw;
  }

  /// Approve [path] as a root the agent may work under. The path must
  /// exist, be a directory, and not be (or be under) a forbidden root.
  /// Returns the canonicalized root. Throws [SafePathException] when
  /// the path is not approvable.
  Future<String> addApprovedRoot(String path) async {
    final resolved = await SafePath.canonicalizeOnDisk(path);
    // Note: '/' is checked by equality, not isWithin: isWithin treats
    // '/' as containing everything, which would forbid every path.
    final isForbidden = resolved == '/' ||
        forbiddenRoots.any(
          (f) => f != '/' && SafePath.isWithin(f, resolved),
        );
    if (isForbidden) {
      throw SafePathException(
        'Refusing to approve system path $resolved as a root.',
      );
    }
    final type = FileSystemEntity.typeSync(resolved);
    if (type != FileSystemEntityType.directory) {
      throw SafePathException(
        'Approved roots must be existing directories: $resolved.',
      );
    }
    if (SafePath.isSymlink(resolved)) {
      throw const SafePathException(
        'Approved roots must not be symlinks.',
      );
    }
    final prefs = await _preferences();
    final roots = prefs.getStringList(_rootsPrefsKey) ?? [];
    if (!roots.contains(resolved)) {
      roots.add(resolved);
      await prefs.setStringList(_rootsPrefsKey, roots);
    }
    return resolved;
  }

  /// Remove an approved root. Files under it are untouched.
  Future<void> removeApprovedRoot(String path) async {
    final clean = SafePath.canonicalize(path);
    final prefs = await _preferences();
    final roots = prefs.getStringList(_rootsPrefsKey) ?? [];
    roots.remove(clean);
    await prefs.setStringList(_rootsPrefsKey, roots);
  }

  /// Resolve [path] to its real on-disk location and verify it sits
  /// under an approved root. Throws [SafePathException] otherwise.
  /// This is the single choke point for all file operations.
  /// [path] must be absolute; relative paths are rejected.
  Future<String> resolveApproved(String path) async {
    final roots = await approvedRoots();
    if (roots.isEmpty) {
      throw const SafePathException(
        'No approved storage roots. Approve a folder in Settings first.',
      );
    }
    final resolved = await SafePath.canonicalizeOnDisk(path);
    for (final root in roots) {
      if (SafePath.isWithin(root, resolved)) return resolved;
    }
    throw SafePathException(
      'Path $path is outside every approved root.',
    );
  }

  /// List a directory under an approved root. Symlink entries are
  /// reported as such and never followed.
  Future<List<SafeEntry>> listDirectory(String path) async {
    final resolved = await resolveApproved(path);
    final dir = Directory(resolved);
    if (!await dir.exists()) {
      throw SafePathException('Directory does not exist: $resolved.');
    }
    final entries = <SafeEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      final isLink = entity is Link;
      final isDir = entity is Directory;
      int? size;
      if (entity is File && !isLink) {
        try {
          size = await entity.length();
        } catch (_) {
          size = null;
        }
      }
      entries.add(
        SafeEntry(
          path: entity.path,
          name: p.basename(entity.path),
          isDirectory: isDir,
          isSymlink: isLink,
          size: size,
        ),
      );
    }
    entries.sort((a, b) => a.name.compareTo(b.name));
    return entries;
  }

  /// Read a text file under an approved root. Refuses to read a symlink
  /// target; a symlinked parent is caught by the boundary check in
  /// [resolveApproved] when it points outside the root.
  Future<String> readFile(String path) async {
    // Check the LEXICAL path: resolveApproved resolves symlinks, which
    // would hide the link this check looks for.
    if (SafePath.isSymlink(SafePath.canonicalize(path))) {
      throw const SafePathException(
        'Refusing to read through a symlink.',
      );
    }
    final resolved = await resolveApproved(path);
    return File(resolved).readAsString();
  }

  /// Write a text file under an approved root. Parent directories are
  /// created when missing (only inside the approved root). Refuses to
  /// write through a symlink at the target or in the parent chain.
  Future<void> writeFile(String path, String content) async {
    // Check the LEXICAL path first: resolveApproved resolves symlinks,
    // which would hide the link this check looks for.
    if (SafePath.containsSymlink(SafePath.canonicalize(path))) {
      throw const SafePathException(
        'Refusing to write through a symlink.',
      );
    }
    final resolved = await resolveApproved(path);
    final file = File(resolved);
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
      // Re-verify after creating: the parent chain must still be real.
      final rechecked = await SafePath.canonicalizeOnDisk(resolved);
      final roots = await approvedRoots();
      if (!roots.any((r) => SafePath.isWithin(r, rechecked))) {
        throw const SafePathException(
          'Parent creation moved the path outside its approved root.',
        );
      }
    }
    await file.writeAsString(content);
  }

  /// Delete a file or directory under an approved root.
  ///
  /// Rules (from #67/#63, non-negotiable):
  /// - The target itself must not be a symlink, and no path component
  ///   may be a symlink.
  /// - The resolved target must be strictly inside an approved root:
  ///   deleting a root itself is refused.
  /// - Directories need [recursive] true. Recursive deletes walk the
  ///   tree first, verify every entry stays inside the root, refuse on
  ///   any symlink, and refuse trees over [maxRecursiveDeleteEntries].
  Future<void> delete(String path, {bool recursive = false}) async {
    // Check the LEXICAL path first: resolveApproved resolves symlinks,
    // which would hide the link this check looks for. Checking the
    // resolved path instead is exactly the #67 bug (a delete following
    // a symlink destroyed user photos).
    if (SafePath.containsSymlink(SafePath.canonicalize(path))) {
      throw const SafePathException(
        'Refusing to delete through a symlink.',
      );
    }
    final resolved = await resolveApproved(path);
    final roots = await approvedRoots();
    if (roots.contains(resolved)) {
      throw const SafePathException(
        'Refusing to delete an approved root itself.',
      );
    }
    final type = FileSystemEntity.typeSync(resolved);
    if (type == FileSystemEntityType.notFound) {
      throw SafePathException('Nothing exists at $resolved.');
    }
    if (type == FileSystemEntityType.directory) {
      if (!recursive) {
        final isEmpty = await Directory(resolved).list().isEmpty;
        if (!isEmpty) {
          throw const SafePathException(
            'Directory is not empty; pass recursive: true to delete it.',
          );
        }
        await Directory(resolved).delete();
        return;
      }
      await _deleteTree(resolved, roots);
      return;
    }
    await File(resolved).delete();
  }

  Future<void> _deleteTree(String root, List<String> approvedRoots) async {
    final entries = <String>[];
    await for (final entity in Directory(root).list(
      recursive: true,
      followLinks: false,
    )) {
      entries.add(entity.path);
      if (entries.length > maxRecursiveDeleteEntries) {
        throw const SafePathException(
          'Refusing recursive delete: tree is too large.',
        );
      }
    }
    // Verify the whole tree BEFORE deleting anything.
    for (final entry in entries) {
      if (SafePath.isSymlink(entry)) {
        throw SafePathException(
          'Refusing recursive delete: $entry is a symlink.',
        );
      }
      final resolved = await SafePath.canonicalizeOnDisk(entry);
      if (!approvedRoots.any((r) => SafePath.isWithin(r, resolved))) {
        throw SafePathException(
          'Refusing recursive delete: $entry escapes its approved root.',
        );
      }
    }
    await Directory(root).delete(recursive: true);
  }
}
