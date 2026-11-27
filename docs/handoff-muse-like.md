# Handoff: Muse-like capabilities (workstream 3)

Status: implemented and verified in the sandbox. No device, no build.
Fork: OpenClaw-Termux Pro 1.0.0. All files below are new; no existing
file was modified.

## What was built

Six Muse-like capability areas, all on-device by design. Nothing from
memory, goals, tasks, or workspace is sent to any AI provider
automatically. Only the user's prompt plus explicitly approved context
leaves the device. Export is user-initiated only.

| Area | Service | Model | Provider | Screen |
|------|---------|-------|----------|--------|
| Persistent memory | lib/services/memory/memory_service.dart (+ memory_database.dart) | lib/models/memory_entry.dart | lib/providers/memory_provider.dart | lib/screens/memory_screen.dart |
| Goals tracking | lib/services/goals/goals_service.dart | lib/models/goal.dart | lib/providers/goals_provider.dart | lib/screens/goals_screen.dart |
| Scheduled jobs | lib/services/scheduler/scheduled_jobs_service.dart | lib/models/scheduled_job.dart | lib/providers/jobs_provider.dart | lib/screens/jobs_screen.dart |
| Long tasks | lib/services/tasks/long_task_service.dart | lib/models/long_task.dart | lib/providers/tasks_provider.dart | lib/screens/tasks_screen.dart |
| Workspace/docs | lib/services/workspace/workspace_service.dart | lib/models/workspace_doc.dart | lib/providers/workspace_provider.dart | lib/screens/workspace_screen.dart |
| Voice + TTS | lib/services/voice/voice_service.dart | - | lib/providers/voice_provider.dart | lib/screens/voice_screen.dart |
| Connectors | lib/services/connectors/connector.dart, web_search_connector.dart, github_connector.dart, connectors_registry.dart | - | - | - |
| Strings (EN + BN) | lib/l10n/strings.dart | - | - | - |

Tests: test/muse_like/ (8 files, 133 tests, all passing).

## 1. Provider registration (lib/app.dart)

Add the imports and providers to the existing MultiProvider in
OpenClawApp. Order does not matter; none of these providers depend on
each other or on the gateway providers.

```dart
import 'providers/memory_provider.dart';
import 'providers/goals_provider.dart';
import 'providers/jobs_provider.dart';
import 'providers/tasks_provider.dart';
import 'providers/workspace_provider.dart';
import 'providers/voice_provider.dart';

// Inside MultiProvider providers: [...]
ChangeNotifierProvider(create: (_) => MemoryProvider()),
ChangeNotifierProvider(create: (_) => GoalsProvider()),
ChangeNotifierProvider(create: (_) => JobsProvider()),
ChangeNotifierProvider(create: (_) => TasksProvider()),
ChangeNotifierProvider(create: (_) => WorkspaceProvider()),
ChangeNotifierProvider(create: (_) => VoiceProvider()),
```

Each provider self-initialises its service in its constructor (async,
with loading/error state exposed). No await is needed at registration.

## 2. Locale initialisation (lib/main.dart)

Load the saved UI locale before runApp so the first frame uses the
right language. AppStrings defaults to English when nothing is saved.

```dart
import 'l10n/strings.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final locale = await LocaleSettings().load();
  AppStrings.setLocale(locale);
  runApp(const OpenClawApp());
}
```

The language switch lives in the Voice screen AppBar (globe icon) and
persists via LocaleSettings.save(). Move it to Settings later if
preferred; the screens read AppStrings at build time, so a setState (or
a restart) applies the change.

## 3. Workmanager wiring (lib/main.dart)

The callback dispatcher MUST be a top-level function; it is, in
lib/services/scheduler/scheduled_jobs_service.dart:

```dart
import 'package:workmanager/workmanager.dart';
import 'services/scheduler/scheduled_jobs_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Workmanager().initialize(museLikeCallbackDispatcher);
  // ... locale load, runApp
}
```

Notes:

- JobsProvider also calls Workmanager().initialize() via
  ScheduledJobsService.init(). Calling initialize twice is harmless
  (the second call replaces the dispatcher), but one call in main.dart
  is the clean path; the service-level call exists so the provider
  works even if main.dart wiring is missed.
- The dispatcher is annotated @pragma('vm:entry-point') so the Dart
  compiler does not tree-shake it. Do not remove the annotation.
- The dispatcher handles three job kinds: notification (shows the
  notification), gatewayCommand (queues the command text into
  pending_gateway_commands.json in the app documents directory and
  notifies the user), workflowNote (appends to job_log.md and
  notifies). Gateway command execution against a live gateway is NOT
  wired: the gateway control API is not reachable from the background
  isolate without a running gateway. A future step can teach the
  gateway side to drain pending_gateway_commands.json.
- The dispatcher records lastRunAt through
  ScheduledJobsService.recordRunInBackground().

## 4. Suggested dashboard navigation entries

Add to the dashboard (or a "Personal" section) using the existing
navigation pattern. Each screen is a standalone StatelessWidget with a
const constructor and no required arguments:

- Memory -> MemoryScreen() (icon: Icons.psychology_outlined)
- Goals -> GoalsScreen() (icon: Icons.flag_outlined)
- Scheduled jobs -> JobsScreen() (icon: Icons.schedule_outlined)
- Long tasks -> TasksScreen() (icon: Icons.task_alt_outlined)
- Workspace -> WorkspaceScreen() (icon: Icons.description_outlined)
- Voice -> VoiceScreen() (icon: Icons.mic_outlined)

Detail screens live in the same files as their list screens
(GoalDetailScreen, TaskDetailScreen, WorkspaceEditorScreen) and are
pushed by the list screens themselves; the integrator does not need to
route them separately.

## 5. AndroidManifest additions

File: flutter_app/android/app/src/main/AndroidManifest.xml.

| Permission | Status | Why |
|------------|--------|-----|
| POST_NOTIFICATIONS | ALREADY PRESENT (line 10) | Job results, task completion/failure alerts, notification job kinds. Android 13+ also needs a runtime grant; request it when the user first creates a job or starts a task (permission_handler is in pubspec). Without the grant, notifications silently no-op. |
| RECORD_AUDIO | ADD | speech_to_text needs microphone access. Runtime permission: request it when the user first taps Listen on the Voice screen. Without it, VoiceService.init() returns false and the screen shows the not-available state. |
| SCHEDULE_EXACT_ALARM | NOT NEEDED NOW | This workstream does not use exact alarms: one-off jobs use Workmanager initialDelay (inexact by design). Add it only if a future change schedules exact alarms (Android 12+ also needs a runtime grant via Settings). Listed here because the brief asked for it; do not add it speculatively. |
| RECEIVE_BOOT_COMPLETED | OPTIONAL | WorkManager jobs survive reboot without it (androidx.work reschedules internally). flutter_local_notifications needs it only for scheduled (zoned) notifications, which this workstream does not use (all notifications are immediate show() calls). Add it if scheduled notifications are added later. |

```xml
<!-- Add inside <manifest>, next to the other uses-permission entries. -->
<uses-permission android:name="android.permission.RECORD_AUDIO" />
```

No manifest entries are needed for Workmanager itself: the plugin
declares POST_NOTIFICATIONS, FOREGROUND_SERVICE, and
FOREGROUND_SERVICE_SHORT_SERVICE in its own manifest, which merges
automatically.

## 6. Strings inventory

lib/l10n/strings.dart holds AppStrings with `en` and `bn` maps. Every
user-facing string in the six new screens comes from AppStrings.t(key);
no hard-coded English remains in the new UI (verified by
test/muse_like/strings_test.dart, which fails if any English key lacks
a Bangla translation).

- Key count: run `flutter test test/muse_like/strings_test.dart` to
  confirm; the inventory is AppStrings.allKeys.
- Adding a string: add the key to BOTH _en and _bn in strings.dart,
  then use AppStrings.t('key') in the UI. The strings test will fail
  if the Bangla side is forgotten.
- Bangla translations are real Bangla, not transliteration.
- Keys use plain ASCII identifiers; values contain no em/en dashes.

## 7. Real Android limits (also in code comments)

- Periodic jobs: 15-minute minimum interval, enforced by
  ScheduledJobsService.validate (JobValidationError with key
  'intervalTooShort'). WorkManager clamps shorter intervals to 15
  minutes on Android anyway.
- Doze mode and App Standby defer jobs. A job scheduled for 09:00 may
  run later when the device has been idle. Nothing in the app can
  prevent this for WorkManager jobs.
- Exact alarms need SCHEDULE_EXACT_ALARM (Android 12+) and are still
  not guaranteed during Doze. Not used here.
- Battery optimization and aggressive OEM task killers can stop
  background work entirely. The app already requests
  REQUEST_IGNORE_BATTERY_OPTIMIZATIONS; the user may still need to
  exempt the app manually on some devices.
- Long tasks run in the app process, not as background work. If the
  app is killed mid-task, the task is left in 'running' state and
  LongTaskService.restoreInterrupted() (called by TasksProvider on
  init) moves it to 'paused' so the user can resume from the last
  persisted step. Long tasks do NOT continue while the app is closed.
- Voice: speech_to_text and flutter_tts depend on the OS speech
  services installed on the device. bn-BD recognition needs a Bangla
  voice pack on the device or it falls back to the device default.

## 8. What needs a real-device pass

Nothing below was verifiable in the sandbox (no device, no build).

1. sqflite on device: SqfliteMemoryRepository and
   SqfliteGoalRepository are code-reviewed only. sqflite cannot run
   under `flutter test` here (no ffi backend). Verify create/read/
   update/delete/search on a real device, including the version-1
   table creation and the category/status indexes.
2. Workmanager scheduling: register a one-off job and a periodic job,
   confirm they fire, confirm the notification appears, confirm
   lastRunAt updates, reboot and confirm the periodic job survives.
3. Notifications: confirm the job/task channels appear, and that the
   POST_NOTIFICATIONS runtime grant flow works on Android 13+.
4. TTS/speech: confirm listen works in en-US and bn-BD, partial
   results stream, speak works, rate/pitch sliders take effect, and
   the RECORD_AUDIO grant flow works.
5. Workspace files: confirm docs persist across app restarts and the
   export path shown in the SnackBar is reachable.
6. GitHub connector with a real token: confirm the Authorization
   header is accepted and the token round-trips through secure
   storage (the MockClient tests cover the logic, not the real API).
7. DuckDuckGo Instant Answer API: confirm live responses parse
   (the API is unversioned and its shape can drift).
8. Long task shell steps: confirm `sh -c` works from the app sandbox
   on the target device and that a failing command fails the task.

## 9. Known gaps and follow-ups (honest limits)

- No share sheet: share_plus is not in pubspec.yaml and this
  workstream was told not to edit it. Workspace export writes a file
  and shows its path; memory export shows JSON with a copy button.
  Add share_plus and wire Share.shareXFiles() for a real share sheet.
- Gateway command jobs queue to a file (see section 3); they do not
  execute against the live gateway yet.
- The connectors framework has no UI screen. The registry and the two
  built-ins are ready for the agent/browser workstream to call; a
  small connectors screen is a natural follow-up.
- VoiceProvider disposes its VoiceService; if the voice screen is
  ever kept alive across navigation, check the provider lifecycle.
- Screens use `// ignore: deprecated_member_use` on the
  package:flutter/material.dart import. Flutter 3.50 deprecates that
  import in favour of package:material_ui, which does not exist in
  this SDK; every existing screen in the app has the same info (31
  pre-existing). The ignore keeps the new files at zero issues and is
  documented in each file. Remove the ignores if the app ever
  migrates to material_ui.
- No APK was built and no Gradle build was run (sandbox blocks JVM
  localhost TCP; builds cannot succeed here). No code was committed
  or pushed.

## 10. Verification (sandbox, 2026-11-16)

- Scoped analyze (all new lib files + test/muse_like): No issues
  found. 0 errors, 0 warnings, 0 infos.
- Full `flutter analyze`: 31 issues, identical to the pre-work
  baseline (all pre-existing material.dart deprecation infos in
  files this workstream did not touch).
- `flutter test test/muse_like`: 133/133 passed.
- Full `flutter test`: 497/497 passed (includes sibling workstreams).
- Dash/quote scan over all 37 new files: 0 violations (no em/en
  dashes, no smart quotes).
