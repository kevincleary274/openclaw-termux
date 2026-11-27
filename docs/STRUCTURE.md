# OpenClaw-Termux Pro - Project Structure

Generated from the actual v1.0.0 tree (Nov 16, 2026). Every file from
upstream is kept; the fork only adds files and edits existing ones.
Nothing was deleted (see `docs/AUDIT.md`, section 10).

Top-level layout:

```
openclaw-termux-pro/
├── .github/              # Workflows, funding, dependabot
├── assets/               # README screenshots and app icon (upstream)
├── bin/                  # openclawx CLI entry point
├── docs/                 # All documentation (this file lives here)
├── flutter_app/          # The Android app (Flutter + Kotlin)
├── lib/                  # Termux CLI (Node.js, published to npm as openclaw-termux upstream)
├── scripts/              # Build and fetch helper scripts
├── AGENTS.md             # Contributor/agent guide + fork notes
├── CHANGELOG.md          # Release history
├── CODE_OF_CONDUCT.md    # Upstream code of conduct
├── LICENSE               # MIT (upstream, kept)
├── README.md             # Fork readme
├── eslint.config.js      # ESLint config for the Node side
├── install-termux.sh     # Fork Termux installer (installs from the fork repo)
├── install.sh            # Upstream Termux installer (installs upstream from npm; kept untouched)
├── package.json          # Node package (name stays openclaw-termux; version 1.0.0)
└── package-lock.json     # Locked npm dependencies
```

## Directory map

| Directory | What lives there |
|-----------|------------------|
| `.github/workflows/` | `flutter-build.yml` (debug + release APK/AAB, Release on v* tags), `npm-publish.yml` (neutralized for the fork: manual lint/test only, no npm publish) |
| `.github/` | `FUNDING.yml` (upstream author funding links, kept), `dependabot.yml` |
| `assets/` | Upstream README screenshots (`dashboard.png`, `setupscreen.png`, ...), launcher icons, `bloome.png` (upstream sponsor art, kept in the tree; the fork README does not link it) |
| `bin/` | `openclawx` executable (Node entry, calls `lib/index.js`) |
| `docs/` | All docs: `AUDIT.md`, `FEATURES.md`, `BUILD-GUIDE.md`, `USER-GUIDE.md`, `PRIVACY.md`, `MASTER-PROMPT.md`, `CAPABILITIES-MATRIX.md`, `STRUCTURE.md` (this file), `SOURCES.md`, `ROOTING-ONEPLUS-10R.md`, `tweetclaw-mobile-workflows.md` (upstream), `privacy-policy.html` (upstream), `handoff-*.md` (workstream build records) |
| `flutter_app/` | The Flutter app: `lib/`, `test/`, `android/`, `assets/`, `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml` |
| `flutter_app/lib/` | Dart source: `main.dart`, `app.dart`, `constants.dart`, `l10n/`, `models/`, `providers/`, `screens/`, `services/`, `widgets/` |
| `flutter_app/lib/l10n/` | `strings.dart`: English + Bangla UI strings for the Muse-like screens |
| `flutter_app/lib/models/` | Data models: gateway/node/setup state, AI providers, browser tabs/steps, memory entries, goals, jobs, long tasks, workspace docs |
| `flutter_app/lib/providers/` | ChangeNotifier providers: setup, gateway, node, browser, memory, goals, jobs, tasks, workspace, voice, privilege |
| `flutter_app/lib/screens/` | 23 screens: splash, setup wizard, onboarding, dashboard, terminal, configure, web dashboard, node, providers, provider detail, SSH, packages, package install, logs, settings, browser, memory, goals, jobs, tasks, workspace, voice, privilege |
| `flutter_app/lib/services/` | Business logic (see the service map below) |
| `flutter_app/lib/services/accessibility/` | UI automation facade (accessibility service) |
| `flutter_app/lib/services/browser_control/` | Browser engine, tab manager, domain verifier, credential vault, browsing agent |
| `flutter_app/lib/services/capabilities/` | Node capability handlers: camera, canvas, flash, location, screen, sensor, serial, haptic, battery |
| `flutter_app/lib/services/connectors/` | Agent-facing connectors: registry, web search (DuckDuckGo), GitHub |
| `flutter_app/lib/services/goals/` | Goals tracking service |
| `flutter_app/lib/services/memory/` | Persistent memory service + sqflite database |
| `flutter_app/lib/services/notifications/` | Notification listener facade + rules engine |
| `flutter_app/lib/services/privilege/` | Privilege facade, danger gate, Shizuku/root/ADB services, app control, clipboard, share intake |
| `flutter_app/lib/services/scheduler/` | Scheduled jobs service + Workmanager dispatcher |
| `flutter_app/lib/services/storage/` | Safe all-files storage service (boundary + symlink guards) |
| `flutter_app/lib/services/tasks/` | Long-running multi-step task service |
| `flutter_app/lib/services/voice/` | Speech-to-text + text-to-speech service |
| `flutter_app/lib/services/workspace/` | Workspace documents service |
| `flutter_app/lib/widgets/` | Reusable widgets: gateway controls, node controls, status card, progress step, terminal toolbar |
| `flutter_app/test/` | Dart tests: 4 baseline files + `browser/` (6 files) + `muse_like/` (8 files) + `privilege/` (6 files) + `snapshot_redaction_test.dart` |
| `flutter_app/android/` | Android shell: Gradle config, manifest, Kotlin native layer, resources |
| `flutter_app/android/app/src/main/kotlin/com/nxg/openclawproot/` | Kotlin: MainActivity, BootstrapManager, ProcessManager, GatewayService, SSH/Node/Setup/Terminal/ScreenCapture services, ArchUtils, plus fork additions: PrivilegeChannels, ShizukuBridge, ShizukuCommandService, AccessibilityAutomationService, NotificationCaptureService, ShareIntentHandler, WebViewScreenshot |
| `flutter_app/android/app/src/main/aidl/com/nxg/openclawproot/` | AIDL for the Shizuku user service |
| `flutter_app/android/app/src/main/res/` | Android resources: launcher icons (mipmap-*), styles, backup rules, USB filter, accessibility config, privilege strings |
| `flutter_app/android/app/src/main/jniLibs/` | proot native libraries per ABI. Gitignored and empty in a fresh clone; fetched by `scripts/fetch-proot-binaries.sh` (CI fetches them too) |
| `flutter_app/android/app/jniLibs/` | Legacy empty placeholder dirs (upstream leftover, only `.gitkeep` files). Not used; the real path is `src/main/jniLibs/` above |
| `flutter_app/assets/` | App-bundled assets: `bionic_bypass.js`, `resolv.conf`, launcher icon, DejaVu Sans Mono fonts |
| `lib/` | Termux CLI: `index.js` (commands), `installer.js` (proot setup), `bionic-bypass.js`, `postinstall.js`, `test.js` (`npm test` suite) |
| `scripts/` | `fetch-proot-binaries.sh` (downloads proot libs from packages.termux.dev), `build-apk.sh` (local release APK build wrapper) |

## File counts (v1.0.0)

Measured with `find` (excluding `.git/`, `node_modules/`,
`flutter_app/build/`, `flutter_app/.dart_tool/`, `dist/`):

- Total files in the repo tree: 232 before the new docs, 240 with them
- Dart files (`flutter_app/lib/`): 109
- Dart test files (`flutter_app/test/`): 25
- Kotlin files: 17 (+ 1 AIDL file)
- Node CLI files (`lib/`, `bin/`): 6
- Docs (`docs/` + root `README.md` + `CHANGELOG.md` + `AGENTS.md`): 18

## What is generated (not source)

These files exist in a working tree but are regenerated by tooling and
are gitignored; they are not part of the source zips:

- `flutter_app/build/` (Flutter build output)
- `flutter_app/.dart_tool/` (pub + analyzer state)
- `flutter_app/android/local.properties` (local Flutter SDK path)
- `flutter_app/.flutter-plugins-dependencies` (plugin list)
- `flutter_app/android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`
- `flutter_app/android/app/src/main/jniLibs/` (fetched binaries)
- `node_modules/` (npm install output)
- `dist/` (integrator packaging output: the zips + SHA256SUMS)
