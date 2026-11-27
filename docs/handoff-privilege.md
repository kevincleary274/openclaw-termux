# Handoff: Privilege Paths (Workstream 4, Phase 1)

Fork: OpenClaw-Termux Pro 1.0.0. This doc is for the integrator wiring
the privilege paths into the app. Phase 1 delivers code + tests + this
doc + the rooting guide. Merge, docs finalization, zips and Drive upload
are a later phase.

## Status

- `flutter analyze` on the workstream 4 scope: **0 errors, 0 warnings,
  0 infos** ("No issues found!").
- `flutter test test/privilege`: **127/127 passing**.
- Kotlin is **UNVERIFIED**: no Gradle build is possible in this sandbox
  (JVM localhost TCP is blocked), so no Kotlin file here has ever been
  compiled. Everything native needs a device/CI build pass (see below).

## Files created (phase 1)

Dart services:

| File | Lines | What it is |
|------|-------|------------|
| lib/services/privilege/danger_check.dart | 593 | Shared danger gate: blocklist (hard-block) + caution list. Pure Dart. |
| lib/services/privilege/privilege_types.dart | 149 | PrivilegeLevel, CommandResult, privilege exceptions. |
| lib/services/privilege/privilege_service.dart | 273 | Facade: detectLevel, runPrivilegedCommand (danger check + approval + least privilege). |
| lib/services/privilege/shizuku_service.dart | 210 | Shizuku Dart side + setup guides. |
| lib/services/privilege/root_service.dart | 225 | Root detection (fake-shell testable) + `su -c`. Never roots the device. |
| lib/services/privilege/adb_service.dart | 131 | ADB status + pairing guides. No code execution over ADB. |
| lib/services/privilege/app_control_service.dart | 187 | Launch/list/settings/uninstall (uninstall: approval + danger check + denylist). |
| lib/services/privilege/clipboard_service.dart | 138 | Clipboard read/write + capped on-device history. |
| lib/services/privilege/share_service.dart | 181 | ACTION_SEND intake + ShareQueue for the agent. |
| lib/services/accessibility/accessibility_service.dart | 193 | UI automation facade: opt-in + approval per action. |
| lib/services/notifications/notification_listener_service.dart | 414 | Listener facade + rules engine (match package/title/text -> log/note/workflow hook). |
| lib/services/storage/safe_storage_service.dart | 495 | All-files access + SafePath (boundary checks, symlink refusal on delete). |
| lib/providers/privilege_provider.dart | 586 | State for the privilege screen (9 paths). |
| lib/screens/privilege_screen.dart | 541 | Settings-style screen + approval dialog. |

Tests (test/privilege/, 127 tests total):

| File | Lines | Coverage |
|------|-------|----------|
| danger_check_test.dart | 229 | Every blocklist + caution pattern, wrapper bypasses, safe commands. |
| safe_path_test.dart | 297 | Boundary checks, traversal rejection, symlink refusal, recursive delete. |
| root_detection_test.dart | 295 | Detection parsing with a fake shell, su command building, approval. |
| privilege_level_test.dart | 247 | Level state machine, facade orchestration with fake backends. |
| notification_rules_test.dart | 264 | Rule matching (AND, case-insensitive), dispatch, persistence. |
| shizuku_command_test.dart | 175 | Command validation, argv building, channel contract with a mock channel. |

Kotlin (new files only, all under
android/app/src/main/kotlin/com/nxg/openclawproot/):

| File | Lines | What it is |
|------|-------|------------|
| ShizukuBridge.kt | 159 | Shizuku binder: availability, permission, command execution via user service. |
| ShizukuCommandService.kt | 55 | Shizuku user service running `sh -c` as shell (uid 2000). Not in the manifest (user services bind through the Shizuku provider). |
| AccessibilityAutomationService.kt | 156 | AccessibilityService: dispatchGesture tap/swipe, type, back/home. Ignores accessibility events. |
| NotificationCaptureService.kt | 86 | NotificationListenerService: in-memory ring buffer (200) + event sink. |
| ShareIntentHandler.kt | 57 | ACTION_SEND intake queue (100). Needs MainActivity forwarding (below). |
| PrivilegeChannels.kt | 545 | Registers all 6 method channels + 2 event channels. One-line hookup (below). |

Other new files:

| File | What it is |
|------|-----------|
| android/app/src/main/aidl/com/nxg/openclawproot/IShizukuCommandService.aidl | AIDL for the Shizuku user service (one method, JSON result). |
| android/app/src/main/res/xml/accessibility_service_config.xml | Accessibility service config (gestures + window content). |
| android/app/src/main/res/values/privilege_strings.xml | accessibility_service_description string (own file; no existing values file touched). |
| docs/ROOTING-ONEPLUS-10R.md | Rooting guidance for the OnePlus 10R 5G (guidance only). |

Files edited (only these two):

| File | Change |
|------|--------|
| android/app/src/main/AndroidManifest.xml | See "Manifest entries added" below. |
| android/app/build.gradle | Shizuku dependencies (below). |

Not touched, as instructed: lib/main.dart, lib/app.dart,
lib/constants.dart, pubspec.yaml, pubspec.lock, MainActivity.kt, and
every existing Dart screen/provider/service.

## Platform channels

| Channel | Type | Methods |
|---------|------|---------|
| openclaw_pro/shizuku | MethodChannel | isAvailable, getServerVersion, isShizukuAppInstalled, isPermissionGranted, requestPermission, openShizukuApp, executeCommand {command} -> {stdout, stderr, exitCode} |
| openclaw_pro/adb | MethodChannel | getStatus -> {usbDebuggingEnabled, wirelessDebuggingEnabled}, openDeveloperSettings |
| openclaw_pro/app_control | MethodChannel | listInstalledApps {includeSystem} -> [{packageName, label, versionName, isSystemApp}], launchApp {packageName}, openAppSettings {packageName} |
| openclaw_pro/accessibility | MethodChannel | isEnabled, openAccessibilitySettings, tap {x, y}, swipe {x1, y1, x2, y2, durationMs}, typeText {text}, pressBack, pressHome, openApp {packageName} |
| openclaw_pro/notifications | MethodChannel | isEnabled, openListenerSettings, getRecent {limit}, clearCaptured |
| openclaw_pro/notification_events | EventChannel | Streams {packageName, title, text, postedAt, key} |
| openclaw_pro/share | MethodChannel | getPendingSharedItems, clearPending |
| openclaw_pro/share_events | EventChannel | Streams {text, mimeType, receivedAt, sourcePackage} |

## Manifest entries added (AndroidManifest.xml)

1. Permission: `android.permission.QUERY_ALL_PACKAGES` (list installed
   apps for app control). Note: restricted Play permission; if
   publishing to Play, prefer narrowing to the `<queries>` entries.
2. ACTION_SEND intent-filter on MainActivity (action SEND, category
   DEFAULT, mimeType text/plain).
3. Service `.AccessibilityAutomationService` (exported false,
   permission BIND_ACCESSIBILITY_SERVICE, intent-filter
   android.accessibilityservice.AccessibilityService, meta-data
   android.accessibilityservice -> @xml/accessibility_service_config).
4. Service `.NotificationCaptureService` (exported false, permission
   BIND_NOTIFICATION_LISTENER_SERVICE, intent-filter
   android.service.notification.NotificationListenerService). No XML
   config: NotificationListenerService takes none by Android API design.
5. Provider `rikka.shizuku.ShizukuProvider` (authorities
   `${applicationId}.shizuku`, exported true, permission
   INTERACT_ACROSS_USERS_FULL). Required for the Shizuku IPC handshake.
6. `<queries>` additions: package `moe.shizuku.privileged.api`, and a
   MAIN/LAUNCHER intent (resolve launch intents for app control).

MANAGE_EXTERNAL_STORAGE, READ/WRITE_EXTERNAL_STORAGE and
POST_NOTIFICATIONS were already declared upstream; no change needed.

## Gradle dependency added (android/app/build.gradle)

```gradle
implementation 'dev.rikka.shizuku:api:13.1.5'
implementation 'dev.rikka.shizuku:provider:13.1.5'
```

13.1.5 is the latest Shizuku API artifact on Maven Central (verified
November 2026; the Shizuku app itself is at v13.6.0, which embeds API
13.1.5). No extra repository needed: Maven Central only.

## Integrator wiring (3 steps)

### 1. Register the provider in lib/app.dart

Add the import and one provider line inside the existing MultiProvider:

```dart
import 'providers/privilege_provider.dart';
// ...
ChangeNotifierProvider(create: (_) => PrivilegeProvider()),
```

### 2. Register the native channels in MainActivity.kt

One line in `configureFlutterEngine`, after the existing channel setup:

```kotlin
PrivilegeChannels.register(flutterEngine, this)
```

And forward share intents (ACTION_SEND arrives in onCreate for a cold
start and onNewIntent when the activity is already alive):

```kotlin
override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    ShareIntentHandler.handleIntent(intent)
}

override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    ShareIntentHandler.handleIntent(intent)
}
```

(If MainActivity already overrides these, add only the
ShareIntentHandler lines.)

### 3. Suggested dashboard navigation entry

Add a "Privilege and access" row in the Settings screen (or dashboard)
that pushes the screen:

```dart
ListTile(
  leading: const Icon(Icons.admin_panel_settings),
  title: const Text('Privilege and access'),
  subtitle: const Text('Shizuku, root, ADB, automation, storage'),
  trailing: const Icon(Icons.chevron_right),
  onTap: () => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const PrivilegeScreen()),
  ),
);
```

The screen sets the approval handler itself (a dialog) in initState
and clears it in dispose. Until the screen has run once, no approval
handler is set and caution-rated actions are denied (fail closed).
If the agent needs approvals before the user ever opens the screen,
the integrator should set a handler at startup instead (for example a
notification-backed approval flow) and let the screen override it.

## Permission list (with rationale)

| Permission / grant | Where declared | Why |
|---|---|---|
| QUERY_ALL_PACKAGES | Manifest (added) | List installed apps for app control. |
| MANAGE_EXTERNAL_STORAGE | Manifest (pre-existing) | All-files access, user-granted from Settings, opt-in. |
| READ/WRITE_EXTERNAL_STORAGE | Manifest (pre-existing) | Legacy storage on Android 10 and below. |
| POST_NOTIFICATIONS | Manifest (pre-existing) | Local notes from notification rules. |
| BIND_ACCESSIBILITY_SERVICE | Service attribute (added) | System binds the automation service. User enables it in Settings. |
| BIND_NOTIFICATION_LISTENER_SERVICE | Service attribute (added) | System binds the notification listener. User enables it in Settings. |
| INTERACT_ACROSS_USERS_FULL | ShizukuProvider attribute (added) | Required by the Shizuku provider declaration. |
| Shizuku authorization | Runtime (Shizuku app dialog) | One-time grant inside the Shizuku app. |
| Root (su) | Runtime (Magisk prompt) | Only when the user rooted the phone themselves. |

No new dangerous runtime permission is requested without the user
opting in on the privilege screen first.

## Safety rules enforced in this code

- Every privileged command passes DangerCheck first. Blocked commands
  (rm -rf /, mkfs, dd to a device, writes to /dev/sd*/nvme*/mmcblk*,
  shred on a device, fork bombs, chmod -R 777 /, chown -R on /,
  mv / to /dev/null, curl/wget piped to sh) NEVER run, at any level,
  even with approval. The check runs in PrivilegeService AND again in
  each backend (defense in depth).
- Caution commands need the approval handler. No handler means deny.
- Least privilege: Shizuku is preferred over root when both are ready.
- Shizuku/root/ADB/accessibility/notification-listener/all-files are
  opt-in, default-off, reversible from Settings, each with a
  plain-language explanation on the privilege screen.
- Storage deletes refuse symlinks (checked on the lexical path BEFORE
  resolving, which is the #67 lesson), refuse traversal, refuse system
  roots, refuse deleting a root itself, and cap recursive deletes at
  5000 entries.
- Uninstall refuses this app itself and a denylist of system-critical
  packages, and always needs explicit approval.
- No credentials are logged or exported anywhere in this code.
- "Jailbreaks" here means device-level access on the user's own phone
  only, never bypassing AI safety.

## What needs a real-device pass (everything native)

Nothing below has been verified; the sandbox cannot compile Kotlin or
run an Android device.

1. **Gradle build**: `./gradlew :app:assembleDebug` must resolve
   dev.rikka.shizuku:api:13.1.5 + provider:13.1.5 and compile the six
   new Kotlin files + the AIDL file. Watch for: UserServiceArgs builder
   method names, `Shizuku.unbindUserService(args, conn, kill)`
   signature, `ShizukuUserService()` no-arg constructor, AIDL stub
   generation.
2. **Shizuku end to end**: install the Shizuku app, start the server
   over wireless debugging, grant permission, run `id` from the
   privilege screen path (expect uid=2000(shell)). Test permission
   denial, server stopped, and app-not-installed states.
3. **Root**: on a rooted device, check detection reports rooted and
   `su -c id` returns uid 0; on a stock device, detection reports not
   rooted and no root prompt ever appears from `detect()`.
4. **ADB status**: toggle wireless debugging on/off and confirm the
   privilege screen status follows.
5. **Accessibility**: enable the service in Settings, run tap/swipe/
   type/back/home from the agent path with approval; confirm each action
   asks first, and that turning the in-app toggle off blocks actions.
6. **Notification listener**: enable notification access, post a test
   notification, confirm capture + rule matching + workflow hook.
7. **All-files access**: grant MANAGE_EXTERNAL_STORAGE, approve a
   folder, confirm read/write/list/delete inside it; confirm refusal
   outside it, refusal on a symlinked path, and refusal on traversal.
8. **Share intents**: share text from another app into OpenClaw (cold
   start and warm), confirm the item lands in the share queue.
9. **App control**: list apps, launch one, open one settings page,
   uninstall a test app with approval (confirm the approval dialog and
   the denylist by attempting a system package).
10. **Clipboard**: read/write while foregrounded; confirm background
    read fails gracefully (OS limit, not a bug).

## Notes for the integrator

- `privilege_types.dart` is an extra shared-types file (not in the
  original brief list): it holds PrivilegeLevel, CommandResult and the
  privilege exceptions so the services share them without import cycles.
- `privilege_screen.dart` carries `// ignore_for_file:
  deprecated_member_use` with an explanatory comment: Flutter 3.50
  deprecates `package:flutter/material.dart` itself, so every screen in
  the app reports the same info. The ignore keeps this new file at zero
  analyze issues; remove it when the app migrates.
- Shizuku 13.x has no direct newProcess API: commands run through the
  ShizukuCommandService user service. If the device pass shows the
  UserServiceArgs API differs, ShizukuBridge.kt is the only file to fix.
- The notification listener skips this app's own notifications to avoid
  feedback loops.
- The accessibility service intentionally ignores accessibility events:
  it acts on request, it does not observe the screen.
