# OpenClaw Fork - Codebase Audit (AUDIT.md)

Audit of the upstream baseline at commit `5a4f3256b0d0ad6b8d6122ad16944bdb0d5d09cf`
(Nov 12, 2026), read Nov 16, 2026. Fork name: OpenClaw-Termux Pro, fork
version 1.0.0. Every claim below was verified by reading the code; file:line
references point at the baseline tree. Nothing in this file was verified by
running the app on a device.

## Scope and method

Read in full: `flutter_app/lib` (all Dart), `flutter_app/android` (all Kotlin,
manifest, Gradle, backup rules), `flutter_app/test`, the Termux CLI side
(`lib/`, `bin/openclawx`, `install.sh`), `.github/workflows/`, `scripts/`,
`docs/`, `README.md`, `CHANGELOG.md`, `AGENTS.md`.

Baseline checks run once at the start of this audit (Flutter 3.50.0 stable,
local SDK):

- `flutter analyze`: 0 errors, 0 warnings, 31 infos, all
  `deprecated_member_use` (30 `package:flutter/material.dart` imports plus
  `DropdownButtonFormField value` in
  `flutter_app/lib/screens/provider_detail_screen.dart:258`). A second run
  later in the session reported 34 infos because sibling workstreams had
  added new files in the meantime. The AGENTS.md claim of 5 infos was true
  on an older Flutter; it is stale on Flutter 3.50.
- `flutter test`: 52/52 passing across 4 test files.
- `git status` at audit time: the only modified tracked files were
  `flutter_app/pubspec.yaml`, `flutter_app/pubspec.lock` and
  `flutter_app/analysis_options.yaml` (coordinator dependency additions).
  All other baseline files were unmodified from upstream.

Concurrent sibling work: while this audit ran, other workstreams added new
untracked files under `flutter_app/lib` (`l10n/`, `models/goal.dart`,
`models/long_task.dart`, `models/memory_entry.dart`,
`models/scheduled_job.dart`, `models/workspace_doc.dart`,
`screens/_probe_screen.dart`, `services/goals/`, `services/memory/`,
`services/scheduler/`, `services/tasks/`). Those files are NOT covered by
this audit; they were mid-write by siblings and are not part of the upstream
baseline. The new pubspec dependencies (`flutter_secure_storage`, `sqflite`,
`path`, `flutter_local_notifications`, `workmanager`, `flutter_tts`,
`speech_to_text`) are used only by that sibling code, not by any baseline
file.

## 1. Feature inventory

### 1.1 Flutter app entry and theming

- `lib/main.dart` - entry point; binds Flutter and runs `OpenClawApp`.
- `lib/app.dart` - `OpenClawApp` widget, `AppColors` palette, full light and
  dark Material 3 themes (Inter via `google_fonts`), providers wiring:
  `SetupProvider`, `GatewayProvider`, and `NodeProvider` fed by gateway
  state through a `ChangeNotifierProxyProvider`. Home is `SplashScreen`.
- `lib/constants.dart` - app name, version, author, GitHub URLs, gateway
  host/port defaults, Ubuntu rootfs and Node.js download URLs
  (Node 22.23.2), WebSocket reconnect constants, method channel names.

### 1.2 Screens (15)

| Screen | What it does |
|---|---|
| `screens/splash_screen.dart` | Launch routing. Ensures dirs and resolv.conf, auto-exports a version-change snapshot to Downloads when storage permission is granted, detects partial installs and routes to the dashboard or the setup wizard (repair mode when the rootfs exists but Node/OpenClaw is missing). |
| `screens/setup_wizard_screen.dart` | First-time setup and repair mode. Step progress UI, optional package cards after setup completes, routes to onboarding. |
| `screens/onboarding_screen.dart` | Runs `openclaw onboard` in a PTY terminal. Captures the tokenised dashboard URL from output (any-port regex, box-drawing/ANSI tolerant) and saves it to preferences. |
| `screens/dashboard_screen.dart` | Gateway controls plus quick-action cards: Terminal, Web Dashboard (token prefix shown, copy button), Onboarding, Configure, AI Providers, Packages, SSH Access, Logs, Snapshot, Node. |
| `screens/terminal_screen.dart` | Full PTY terminal (xterm + flutter_pty) into proot bash. Extra-keys toolbar, copy/paste, clickable URLs, terminal screenshots. Holds the terminal foreground service while open. |
| `screens/configure_screen.dart` | Runs `openclaw configure` in a PTY terminal. Same toolbar/screenshot helpers as the terminal screen. |
| `screens/web_dashboard_screen.dart` | WebView (JavaScript unrestricted) loading the tokenised dashboard URL, or the resolved gateway base URL as fallback. Reload and retry on error. |
| `screens/node_screen.dart` | Node enable/disable, local vs remote gateway radio, remote host/port/token fields, pairing code display, capability list, device ID, node logs. |
| `screens/providers_screen.dart` | Lists the 9 AI providers with configured/active state from openclaw.json. |
| `screens/provider_detail_screen.dart` | Per-provider API key, model picker (with custom model entry), editable base URL for Ollama, save and remove. |
| `screens/ssh_screen.dart` | SSH server start/stop, port field, root password field, connection info with copyable `ssh root@<ip> -p <port>` commands. |
| `screens/packages_screen.dart` | Optional package list with installed status and install/uninstall navigation. |
| `screens/package_install_screen.dart` | Runs a package install/uninstall command in a PTY terminal and watches for the completion sentinel. |
| `screens/logs_screen.dart` | Gateway log viewer with search/filter, copy-all, screenshot. |
| `screens/settings_screen.dart` | Auto-start toggle, battery optimisation, storage permission, node toggle, system info (arch, proot path, rootfs/Node/OpenClaw/Go/Homebrew/SSH status), snapshot export/import, re-run setup, update check, about and project links. |

### 1.3 Models (6)

- `models/ai_provider.dart` - 9 providers: Anthropic, OpenAI, Google
  Gemini, OpenRouter, NVIDIA NIM, DeepSeek, xAI, MiniMax (api
  `openai-completions`, legacy model MiniMax-M2.7), Ollama (api `ollama`,
  no key required, placeholder key `ollama-local`, editable base URL,
  300s timeout).
- `models/gateway_state.dart` - gateway status enum (stopped, starting,
  running, error), logs, error, startedAt, dashboard URL.
- `models/node_frame.dart` - Gateway Protocol v3 frame (req/res/event),
  JSON encode/decode, UUID request ids.
- `models/node_state.dart` - node status enum (disabled, disconnected,
  connecting, challenging, pairing, paired, error), pairing code, host,
  port, device ID, connectedAt.
- `models/optional_package.dart` - Go (`apt install golang`, ~150 MB),
  Homebrew (official installer, ~500 MB), OpenSSH (`apt install
  openssh-client openssh-server`, ~10 MB); each with install/uninstall
  shell commands, check path, completion sentinel.
- `models/setup_state.dart` - setup steps (checking, downloading rootfs,
  extracting, installing Node, installing OpenClaw, configuring bypass,
  complete, error) with progress and messages.

### 1.4 Providers (3)

- `providers/setup_provider.dart` - wraps `BootstrapService`; runSetup,
  runRepair, reset; guards against concurrent runs.
- `providers/gateway_provider.dart` - wraps `GatewayService`; start, stop,
  checkHealth; subscribes to the state stream.
- `providers/node_provider.dart` - owns `NodeService` plus all 9
  capability handlers; registers capabilities with the node service;
  requests camera/location/sensor/bluetooth permissions proactively;
  prompts for battery optimisation exemption; 45s watchdog reconnects a
  stale or dropped node; starts/stops the node foreground service; reacts
  to gateway start/stop (auto-connect on gateway start, disconnect on
  gateway stop); tracks app foreground/background state.

### 1.5 Services (14)

- `services/native_bridge.dart` - static Dart wrapper over the
  `com.nxg.openclawproot/native` method channel and the
  `com.nxg.openclawproot/gateway_logs` event channel. About 40 methods
  covering proot, gateway, node, SSH, setup, storage, battery, screen
  capture, rootfs file IO, notifications.
- `services/gateway_config.dart` - resolves the effective gateway port
  from `gateway.port` in openclaw.json (`resolvePort`), validates ports
  (`parsePort`, 1..65535), builds base and dashboard URLs, token URL
  regexes (port-specific and any-port).
- `services/gateway_service.dart` - gateway lifecycle: init (dirs,
  resolv.conf, config repair, port resolution, adopt running gateway or
  auto-start), start/stop, health checks (HTTP HEAD, 30s initial delay,
  5s interval, 120s startup grace), bounded 500-line log ring buffer with
  100ms coalesced flush, synchronous token URL capture from stdout,
  `_writeNodeAllowConfig` (patches openclaw.json with the node command
  policy, ensures a gateway auth token, repairs string model entries;
  Node one-liner in proot plus a dart:io fallback), token generation
  (32 random bytes, hex).
- `services/node_service.dart` - node protocol: connect (host/port from
  prefs or resolved config), challenge/response auth (Ed25519 signature
  over a `v2|...` payload, gateway token with device-token fallback),
  pairing request with local auto-approve (pairing code validated against
  `^[A-Za-z0-9_-]{4,32}$` before shell use), capability advertisement,
  invoke dispatch (foreground bring-to-front for camera/screen/sensor/
  flash/location, unknown-command and error result frames).
- `services/node_ws_service.dart` - raw WebSocket transport: connect,
  request/response matching by id with 15s default timeout, 30s ping,
  exponential reconnect backoff (350ms base, x1.7, 8s cap), 90s staleness
  detection.
- `services/node_identity_service.dart` - Ed25519 keypair generation and
  storage in SharedPreferences (base64), device ID as SHA-256 hex of the
  public key, auth payload construction and signing.
- `services/bootstrap_service.dart` - setup and repair orchestration with
  Dio downloads (Ubuntu rootfs from cdimage.ubuntu.com, Node.js tarball
  from nodejs.org, downloaded in parallel with apt), rootfs extraction,
  permission repair, base apt packages, OpenClaw npm install with stale
  state cleanup and a build-tools retry ladder, bin wrappers, setup
  notifications.
- `services/provider_config_service.dart` - reads provider config and the
  active model from openclaw.json; saves a provider (API key, base URL,
  model as `{id}` object, active model ref) via a Node one-liner in proot
  with a direct file-write fallback; removes a provider; strips a trailing
  `/v1` from Ollama base URLs.
- `services/package_service.dart` - checks optional package install status
  by file existence inside the rootfs.
- `services/preferences_service.dart` - SharedPreferences wrapper: auto
  start, setup complete, first run, dashboard URL, node enabled, node
  device token, node gateway host/port/token, node public key, last app
  version.
- `services/ssh_service.dart` - SSH via the native bridge: install check,
  start/stop, set root password, device IPs, port.
- `services/terminal_service.dart` - proot shell configuration for PTY
  screens: paths, host env (PROOT_TMP_DIR, PROOT_LOADER, PROOT_LOADER_32,
  LD_LIBRARY_PATH), proot args matching proot-distro `command_login`
  (binds, fake /proc and /sys, `env -i` guest env), optional /storage and
  /sdcard binds when storage permission is granted.
- `services/update_service.dart` - checks the GitHub releases API for a
  newer tag and compares versions numerically.
- `services/screenshot_service.dart` - captures a RepaintBoundary widget
  as PNG (3x pixel ratio) into app-specific external storage, falling back
  to the temp directory.

### 1.6 Node capabilities (9 capabilities, 21 commands)

All handlers extend `services/capabilities/capability_handler.dart`
(`handleWithPermission` gates on runtime permission, including a
permanently-denied branch). Registered by `NodeProvider` with the
capability name prefixed to each command.

| Capability | Commands | Notes |
|---|---|---|
| camera | snap, clip, list | Fresh controller per op; photo/video returned base64; temp files deleted. |
| canvas | navigate, eval, snapshot | STUB. Always returns NOT_IMPLEMENTED (see section 2). |
| flash | on, off, toggle, status | Torch via camera plugin; controller released on off. |
| location | get | Geolocator high accuracy, 10s timeout, last-known fallback. |
| screen | record | MediaProjection via native bridge; mp4 base64; file deleted after read. |
| sensor | read, list | Accelerometer, gyroscope, magnetometer, barometer via native `readSensor`. |
| haptic | vibrate | Native vibrate channel; pattern support via HapticFeedback. |
| battery | status | Native battery intent data (level, status, plugged, temp, voltage). |
| serial | list, connect, disconnect, write, read | USB serial (usb_serial) and BLE Nordic UART (flutter_blue_plus), 20-byte BLE chunks. |

The gateway allow list in `gateway_service.dart` declares exactly these
21 commands, and the node connect frame advertises the same set.

### 1.7 Widgets (5)

- `widgets/gateway_controls.dart` - start/stop button, status, dashboard
  URL display with copy.
- `widgets/node_controls.dart` - node enable/disable switch and status
  badge.
- `widgets/progress_step.dart` - setup wizard step indicator.
- `widgets/status_card.dart` - reusable tappable dashboard card.
- `widgets/terminal_toolbar.dart` - extra terminal keys (Tab, Ctrl, Esc,
  arrows, etc.) with Ctrl/Alt latch state.

### 1.8 Kotlin native layer (11 files, package com.nxg.openclawproot)

- `MainActivity.kt` (716 lines) - method channel handler (about 40
  methods), gateway log event channel, screen capture intent handling,
  battery status, sensor reads (3s timeout), vibrate, clipboard, URL
  notifications, storage permission request, notification permission.
- `BootstrapManager.kt` (1471 lines) - directory setup, libtalloc SONAME
  copy, bootstrap status, rootfs extraction (pure Java, two-phase:
  files then deferred symlinks), .deb extraction, Node tarball
  extraction, bin wrappers, bionic bypass + cwd-fix + node-wrapper
  install, resolv.conf (system DNS when available), rootfs file IO,
  fake /proc and /sys data, guarded `deleteRecursively`.
- `ProcessManager.kt` - proot command builders matching proot-distro
  (`run_proot_cmd` install mode, `command_login` gateway mode), clean
  host env, resolv.conf guarantee, optional /storage binds, synchronous
  proot execution with timeout, long-lived process spawn.
- `GatewayService.kt` - foreground service: reads the configured port,
  adopts an already-listening gateway, passes `--port` explicitly for
  non-default ports, streams stdout/stderr to the Flutter log sink,
  auto-restart (max 5, backoff capped at 16s, counter reset after 60s
  uptime), watchdog, uptime ticker, 24h wake lock.
- `SshForegroundService.kt` - sshd foreground service: host key
  generation, sshd_config pinning (PermitRootLogin yes,
  PermitEmptyPasswords no, ListenAddress 0.0.0.0), root password hash
  pre-flight check (exit 78), restart up to 3 times, device IP listing.
- `NodeForegroundService.kt`, `SetupService.kt`,
  `TerminalSessionService.kt` - keep-alive foreground services with wake
  locks and status/progress notifications.
- `ScreenCaptureService.kt` - MediaProjection recording to
  `cacheDir/screen_captures`, H.264 30fps, stops after the requested
  duration and reports the file path back.
- `ArchUtils.kt` - ABI to arch mapping (aarch64, arm, x86_64, x86).

Android config: `AndroidManifest.xml` (minSdk 29 via build.gradle,
targetSdk 36, compileSdk 36; permissions include INTERNET, foreground
service types, POST_NOTIFICATIONS, WAKE_LOCK, CAMERA, fine/coarse
location, VIBRATE, BODY_SENSORS, HIGH_SAMPLING_RATE_SENSORS, Bluetooth,
USB host, MANAGE_EXTERNAL_STORAGE; `usesCleartextTraffic=true`;
`allowBackup=true` with backup rules excluding SharedPreferences;
all services non-exported). `build.gradle` uses the Flutter version
from local.properties, optional release keystore via key.properties
(falls back to the debug keystore when absent), commons-compress / xz /
zstd-jni dependencies.

### 1.9 Termux CLI (legacy, published to npm as openclaw-termux)

- `bin/openclawx` - Node entry; calls `main(process.argv.slice(2))`.
- `lib/index.js` - commands: `setup`/`install` (5 steps: proot-distro,
  Ubuntu, Node + OpenClaw, bionic bypass, Termux wake-lock), `status`,
  `start`/`run` (spinner + dashboard polling on the resolved port),
  `shell`/`ubuntu`, `help`/`--help`/`-h`, and pass-through of any other
  command to `openclaw` inside proot (with an `onboarding` to `onboard`
  rename shim). Version is read from package.json, not hard-coded.
- `lib/installer.js` - install/status/proot helpers, proot-distro 5.x
  container path resolution (`containers/<name>/rootfs` with a legacy
  `installed-rootfs` fallback), NodeSource-based Node 22 install, npm
  install with stale-state cleanup and build-tools retry, bionic bypass
  install into proot, wake-lock script, `getGatewayPort()` reading
  `gateway.port` from openclaw.json.
- `lib/bionic-bypass.js` - the `os.networkInterfaces()` fallback script,
  install/getters, Android detection.
- `lib/postinstall.js` - npm postinstall: installs the bypass on Android
  and prints the NODE_OPTIONS instruction.
- `lib/test.js` - the `npm test` suite: file existence, module imports,
  package.json validation, version consistency across package.json /
  pubspec.yaml / constants.dart, gateway port default and no hard-coded
  port in index.js, bionic bypass load, and the project-wide no em/en
  dash style check.

### 1.10 CI workflows and scripts

- `.github/workflows/flutter-build.yml` - on push/PR touching the Flutter
  app: Java 17, Flutter 3.44.8, Gradle/pub caching, optional release
  signing from secrets, fetch + verify proot binaries (fails the build
  when any of the 4 required libs is missing or placeholder-sized),
  `flutter analyze --no-fatal-infos`, `flutter test`, fat + per-ABI APKs
  + AAB, artifact upload, PR comments; a release job creates a GitHub
  release on main push when the version tag does not exist yet, with
  notes pulled from the matching CHANGELOG section.
- `.github/workflows/npm-publish.yml` - lint + `npm test`, then publishes
  to npm when the local version differs from the published one.
- `scripts/fetch-proot-binaries.sh` - fetches proot, libtalloc and
  libandroid-shmem .debs from packages.termux.dev for arm64-v8a,
  armeabi-v7a and x86_64 and copies the binaries into
  `flutter_app/android/app/src/main/jniLibs/<abi>/` (including
  libprootloader32.so when present).
- `scripts/build-apk.sh` - local build wrapper: fetch binaries if missing,
  `flutter pub get`, `flutter build apk --release`.
- `install.sh` - Termux one-liner installer (`pkg install nodejs-lts git
  proot-distro`, then `npm install -g openclaw-termux`).

### 1.11 Docs

- `README.md` - features, screenshots, setup, CLI usage, architecture
  diagram, config/SSH/Ollama guides, troubleshooting.
- `CHANGELOG.md` - releases v1.5.5 through v2026.9.14.
- `AGENTS.md` - contributor/agent guide: style rules, hard rules, build
  and verify commands.
- `docs/tweetclaw-mobile-workflows.md` - optional TweetClaw plugin guide
  for X/Twitter workflows.
- `docs/privacy-policy.html` - privacy policy, including a Node Device
  Capabilities section.

## 2. Stubs, TODOs, placeholders, dead and unwired code

Grep for `TODO`, `FIXME`, `XXX`, `HACK`, `NOT_IMPLEMENTED`,
`UnimplementedError`, `placeholder` across Dart, Kotlin, JS, shell, YAML and
Markdown found no TODO or FIXME anywhere in the repo, and no
`UnimplementedError`. What it did find:

### 2.1 The canvas capability stub (headline)

`flutter_app/lib/services/capabilities/canvas_capability.dart` (30 lines)
is a deliberate stub:

- It declares commands `navigate`, `eval`, `snapshot` (line 12) and
  `checkPermission`/`requestPermission` always return true (lines 16, 19).
- `handle()` ignores the command and always returns a `NodeFrame` error
  with code `NOT_IMPLEMENTED` and the message "Canvas capability is not
  available on this device. Command ... requires a WebView context which
  is not supported." (lines 21-29).

What the node service expects from it: `NodeProvider` registers the three
`canvas.*` commands with `NodeService.registerCapability`
(`providers/node_provider.dart`), and `NodeService._handleInvokeRequest`
(`services/node_service.dart:381-461`) calls the handler and translates the
result into a `node.invoke.result` frame: `ok: false` with the handler's
`error` map when the returned frame `isError`. So the stub honours the
protocol contract (an honest error frame), it just never succeeds. The
consequence is that the gateway is told canvas is available in three
places that all disagree with reality: the connect frame advertises
`canvas.navigate`, `canvas.eval`, `canvas.snapshot`; the config patch
allow-lists them (`gateway_service.dart:195-205`); and the node screen
shows Canvas as "Not available on mobile" (`node_screen.dart` capability
tile). The app already ships `webview_flutter` (used by the dashboard
screen), so the missing piece is a WebView-backed implementation, not the
dependency.

### 2.2 Other stubs and half-finished paths

- `TerminalService.buildProotArgs` (`services/terminal_service.dart:88-92`)
  hard-codes `machine = 'aarch64'` and the try block that was meant to
  detect the real architecture is empty. On arm or x86_64 devices the
  terminal PTY's fake uname reports aarch64. `ProcessManager.kt`
  (gateway mode) does this correctly via `ArchUtils`.
- `VibrationCapability` pattern handling
  (`services/capabilities/vibration_capability.dart:38-45`): for each
  segment it delays then fires `HapticFeedback.heavyImpact()`, including
  segments that are meant to be waits. A pattern `[100, 200, 100, 200]`
  vibrates 4 times instead of 2.
- `SensorCapability._read` fallback (`services/capabilities/sensor_capability.dart:62-69`)
  returns a payload saying "Sensor reading requires native integration"
  when the method channel returns null, but native `readSensor` exists
  (`MainActivity.kt:520-592`). The message is stale.
- `NodeService._handleInvokeRequest` documents `timeoutMs` in the invoke
  payload (`services/node_service.dart:381`) but never reads it; invoke
  handlers run without a timeout.
- `camera.clip` and `screen.record` take `durationMs` from gateway params
  with no upper bound (`camera_capability.dart:128`,
  `screen_capability.dart:39`); a gateway could request an arbitrarily
  long clip or recording.
- `GatewayConfig.tokenUrlRegex` (`services/gateway_config.dart:33`) is
  used only in tests; all production code uses `anyPortTokenUrlRegex`.

### 2.3 Dead or unwired code

Dart/Kotlin (verified by grep for callers):

- `NativeBridge.extractDebPackages` (`native_bridge.dart:65-66`) has no
  Dart caller. The Kotlin implementation exists
  (`BootstrapManager.kt:260`) but bootstrap now installs packages with
  apt inside proot, so the whole deb-extraction path is legacy.
- `NativeBridge.stopScreenCapture` (`native_bridge.dart:142-143`) has no
  Dart caller.
- `NativeBridge.isTerminalServiceRunning` (`native_bridge.dart:85-86`)
  has no Dart caller.
- The `copyToClipboard` method-channel handler
  (`MainActivity.kt:397-405`) has no Dart caller; Dart screens use
  Flutter's `Clipboard` directly.
- `PreferencesService.nodePublicKey` (`preferences_service.dart:61`) has
  no caller.
- `AppConstants.maxAutoRestarts` (`constants.dart:64`) is unused; the
  Kotlin gateway service keeps its own `maxRestarts = 5`.
- `AppConstants.gatewayUrl` (`constants.dart:33`) and the deprecated
  `AppConstants.gatewayPort` alias (`constants.dart:32`) are unused.
- `GatewayProvider.checkHealth` (`providers/gateway_provider.dart:30-32`)
  has no UI caller; only the service-internal `_checkHealth` runs.
- `_importSnapshot` restores `dashboardUrl`, `nodeDeviceToken` and
  `nodeGatewayToken` when present (`settings_screen.dart:383-399`), but
  `_exportSnapshot` never writes those keys, so those restore branches
  cannot trigger from an export this version produced.
- `flutter_app/assets/bionic_bypass.js` is listed in `pubspec.yaml`
  assets and ships in the APK, but nothing loads it: there is no
  `rootBundle`/`AssetBundle` usage anywhere in Dart, and
  `BootstrapManager.installBionicBypass` writes its own inline bypass
  content instead.
- The node screen lists 8 capability tiles and omits Battery even though
  `battery.status` is a declared command
  (`screens/node_screen.dart:181-234`).

CLI (verified by grep for call sites):

- `lib/installer.js` exports `checkDependencies`, `installTermuxDeps`,
  `setupBionicBypass`, `installOpenClaw` and `runInProotWithCallback`,
  none of which is called by `lib/index.js` or anywhere else. They are
  legacy Termux-native-mode helpers; the live path uses the proot
  variants (`setupProotUbuntu`, `setupBionicBypassInProot`, `runInProot`).
- `lib/bionic-bypass.js` exports `checkBypassInstalled`, which has no
  caller.

## 3. Claimed-fix verification

### 3.1 Nodes auth fix (v2026.9.14) - VERIFIED

The app patches openclaw.json with the canonical keys
`gateway.nodes.commands.allow` / `.deny` and deletes the legacy keys:

- `services/gateway_service.dart:195-205` - the 21-command allow list.
- `services/gateway_service.dart:232-240` - the Node one-liner run in
  proot sets `c.gateway.nodes.commands.allow` / `.deny` and deletes
  `c.gateway.nodes.allowCommands` / `denyCommands`. It also sets
  `gateway.nodes.pairing.autoApproveLocal = true` when unset.
- `services/gateway_service.dart:283-291` - the dart:io fallback does the
  same writes and removals when proot is not ready.
- The patch runs from `GatewayService.init()` when a gateway is already
  running and from `start()` before every launch, so the policy is
  applied before each start. The README's json5 example matches the code.

### 3.2 Storage guards - VERIFIED

`BootstrapManager.deleteRecursively` (`BootstrapManager.kt:797-825`) has
both guards:

- Boundary check at line 805: refuses to delete when
  `!file.canonicalPath.startsWith(filesDir)`, and refuses when the
  canonical path cannot be resolved.
- Symlink check at line 814: `Files.isSymbolicLink(path)` deletes the
  link itself and returns without recursing.

The guarded function is used for rootfs cleanup before extraction
(line 85) and in the symlink phase (line 221). One precision note: the
boundary check is a string prefix check, not a path-segment check, so a
sibling directory whose name merely starts with the filesDir string
would pass it. In practice every call site passes paths under the rootfs
directory, so this is not a live hole.

### 3.3 SSH pre-flight check - VERIFIED

`SshForegroundService.kt:142-156` builds the sshd launch command with a
guard: `if ! grep -qE '^root:\$' /etc/shadow; then echo
'OPENCLAW_NO_ROOT_PASSWORD'; exit 78; fi;` - root must have a password
hash (hashes begin with `$`). The same command pins
`PermitEmptyPasswords no` (lines 151-152), `PermitRootLogin yes`
(lines 149-150) and `ListenAddress 0.0.0.0` (lines 153-154). Exit code 78
is handled at lines 185-195: the service stops and notifies "Set a root
password before starting SSH" instead of retrying.

### 3.4 Port resolution through GatewayConfig - PARTIAL

The core logic resolves the port correctly:

- Dart: `GatewayConfig.resolvePort()` reads `gateway.port` from
  openclaw.json (`services/gateway_config.dart:52-69`); health checks,
  dashboard URLs, token regexes and the node WebSocket all use the
  resolved port (`gateway_service.dart`, `node_service.dart:69-72`).
- Kotlin: `GatewayService.readConfiguredPort()`
  (`GatewayService.kt:130-146`) reads the same key with 1..65535
  validation, and the gateway is launched with an explicit `--port`
  argument for non-default ports (lines 235-239).
- CLI: `getGatewayPort()` in `lib/installer.js` reads the same key.

But two UI fallbacks still hard-code 18789:

- `screens/node_screen.dart:32` - `prefs.nodeGatewayPort ?? 18789` when
  loading the remote gateway form.
- `screens/node_screen.dart:128` -
  `int.tryParse(_portController.text.trim()) ?? 18789` when connecting to
  a remote gateway with a blank or unparseable port field.

These only affect the remote-gateway path (the local path resolves
through `GatewayConfig`), but they are literals in logic, which the
house rule forbids. `install.sh` also prints a hard-coded
`http://127.0.0.1:18789` dashboard URL at the end of install (cosmetic).
The `DEFAULT_GATEWAY_PORT` / `defaultGatewayPort` constants are
legitimate defaults, not violations.

## 4. Version consistency

- `package.json`: `2026.10.20`
- `flutter_app/pubspec.yaml`: `2026.10.20+21`
- `flutter_app/lib/constants.dart`: `2026.10.20`

All three agree. `npm test` (`lib/test.js`) asserts this, and the CLI
reads its version from package.json at runtime (`lib/index.js`).

Gaps around the version:

- `CHANGELOG.md` has no v2026.10.20 section; the newest entry is
  v2026.9.14, so the current version's changes are undocumented.
- The fork identity (OpenClaw-Termux Pro, 1.0.0) is not applied anywhere
  in code yet: `AppConstants.appName` is still `OpenClaw`, the Android
  application ID is still `com.nxg.openclawproot` (kept deliberately per
  AGENTS.md so existing users keep updates), and all URLs and the author
  still point at mithun50/openclaw-termux.
- CI pins Flutter 3.44.8 (`.github/workflows/flutter-build.yml`) while
  the local SDK is 3.50.0 and the README badge says Flutter 3.44. The
  analyze info count differs between the two (5 infos claimed in
  AGENTS.md on old Flutter, 31 measured on 3.50).
- `build.gradle` falls back to versionName `1.5.0` when local.properties
  has no flutter.versionName; that fallback is stale but only used when
  the Flutter tooling has not generated local.properties.

## 5. Test coverage gaps

Flutter tests: 52 tests in 4 files, all passing.

- `test/gateway_config_test.dart` (9 tests) - port parsing/validation,
  URL construction, token regexes.
- `test/token_capture_test.dart` (8 tests) - token capture from gateway
  output including the wrapped-TUI-box case, generated token shape and
  round-trip.
- `test/ai_provider_test.dart` (8 tests) - Ollama contract and the hosted
  provider contract (ids unique, keys required, base URLs present).
- `test/minimax_provider_test.dart` (27 cases generated from loops over
  models and code paths) - MiniMax model preference and legacy
  preservation, `ProviderConfigService.saveProviderConfig` and
  `removeProviderConfig` through a mocked method channel, widget tests
  for the provider detail form.

What has no tests:

- All 15 screens (except the provider detail form paths exercised by the
  MiniMax widget tests) and all 3 providers.
- `NodeService`, `NodeWsService`, `NodeIdentityService`: no tests for the
  challenge/response signing, the auth payload format, pairing, invoke
  dispatch, reconnect backoff, or token fallback order. The crypto
  handshake is the most security-critical untested logic in the app.
- `GatewayService` config patching: only `generateGatewayToken` is
  tested. The Node one-liner and the dart:io fallback in
  `_writeNodeAllowConfig`, `_ensureAuthToken`, `_repairConfigFile` and
  `_repairModelEntries` are untested, so a regression in the canonical
  node keys or the model-entry repair would not be caught.
- `ProviderConfigService._normalizeBaseUrl` (the Ollama `/v1` strip) is
  not directly tested; only the MiniMax save paths are covered.
- `BootstrapService`, `TerminalService` (including the proot argument
  builder), `SshService`, `PackageService`, `PreferencesService`,
  `UpdateService`, `ScreenshotService` and all 9 capability handlers
  have no tests.
- The Kotlin layer has no unit or instrumentation tests at all. The
  deletion guards, the SSH pre-flight check, port resolution, tar
  extraction and the method channel handlers are all untested.
- `npm test` (`lib/test.js`) covers file existence, module imports,
  version consistency, the port default and the dash style rule, but no
  behaviour of the installer (setup steps, proot-distro path resolution,
  `getGatewayPort` against a real config file).

## 6. Security-sensitive spots

### 6.1 Where credentials live

- Node Ed25519 private key: base64 in SharedPreferences
  (`node_identity_service.dart:60-62`, key `node_ed25519_private`), with
  the public key and device ID alongside. Plaintext XML on disk (app
  private, not encrypted). `flutter_secure_storage` is in pubspec but
  baseline code does not use it.
- Node device token, manually entered gateway token, and the dashboard
  URL (which contains the gateway auth token in its fragment):
  SharedPreferences (`preferences_service.dart`).
- Gateway auth token and all provider API keys: plaintext in
  `/root/.openclaw/openclaw.json` inside the rootfs (app private
  directory). Written by `GatewayService._writeNodeAllowConfig` (token)
  and `ProviderConfigService.saveProviderConfig` (API keys).
- Root password for SSH: not stored by the app; passed once through the
  method channel to `chpasswd` inside proot
  (`MainActivity.kt:204-217`), with single-quote escaping.

### 6.2 Backup and export exclusions

- `FlutterSharedPreferences.xml` is excluded from Android cloud backup
  and device transfer in both `res/xml/backup_rules.xml` and
  `res/xml/data_extraction_rules.xml`. That covers the Ed25519 key, the
  device token and the dashboard URL. The exclusion is correct but
  narrow: it does not cover openclaw.json (which lives in the rootfs
  under filesDir, included in backup by default) or anything the app
  writes to shared storage.
- Snapshots: see the headline finding in section 7 (item 1). Both
  snapshot writers embed the raw openclaw.json, so the gateway token and
  every provider API key are written to shared storage despite comments
  claiming credentials are excluded.

### 6.3 SSH defaults

Port 8022 (proot cannot bind 22), user root only, `PermitRootLogin yes`
(required, root is the only account), `PermitEmptyPasswords no` pinned,
`ListenAddress 0.0.0.0` (LAN-reachable by design, survives network
changes). The pre-flight shadow check is verified (section 3.3). Weak
spots: the UI requires only a non-empty password
(`ssh_screen.dart:100-106`, no strength rule), and the port field has no
range validation (`ssh_screen.dart:76`, `int.tryParse(...) ?? 8022`; an
out-of-range port is passed straight to sshd, which then fails and the
service retries 3 times).

### 6.4 Writes outside the app private directory

- Snapshots to `$sdcard/Download/` (settings export and automatic
  version-change export) when storage permission is granted; otherwise
  to the app documents directory (`settings_screen.dart:326-340`,
  `splash_screen.dart:78-109`).
- Screenshots to app-specific external storage via
  `getExternalStorageDirectory()` (`screenshot_service.dart:33`), with a
  temp-directory fallback. App-specific external storage is not shared
  storage, but the files are visible in file managers.
- Screen recordings to `cacheDir/screen_captures` (Kotlin), deleted
  after the base64 read (`screen_capability.dart:61`). Camera photos and
  clips use plugin temp files, deleted after read
  (`camera_capability.dart:121,150`).
- When storage permission is granted, proot bind-mounts `/storage` and
  `/sdcard` (`ProcessManager.kt:145-165`,
  `terminal_service.dart:136-140`), so the whole proot environment (and
  the gateway/AI agent running in it) can read and write shared storage.
  This is opt-in from Settings only, and the README warns about it.
- Nothing else writes outside the private directory. All rootfs, config,
  tmp and home paths are under `filesDir`.

### 6.5 Network calls and endpoints

- Gateway health checks: HTTP HEAD to `http://127.0.0.1:<port>`
  (`gateway_service.dart`).
- Node WebSocket: `ws://<host>:<port>`, cleartext always
  (`node_ws_service.dart:32`). Correct for localhost; for a remote
  gateway (the node screen's remote mode) the gateway auth token travels
  over unencrypted WS and there is no wss option.
- WebView dashboard: `http://localhost:<port>/#token=...` (local).
- Update check: `https://api.github.com/repos/mithun50/openclaw-termux/releases/latest`
  (`update_service.dart`).
- Rootfs download: `https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.3-base-<arch>.tar.gz`.
- Node.js download: `https://nodejs.org/dist/v22.23.2/node-v22.23.2-linux-<arch>.tar.xz`.
- CLI installer: `https://deb.nodesource.com/setup_22.x` (piped to bash),
  `https://packages.termux.dev` (proot binaries, fetch script).
- Homebrew install/uninstall: `https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh`
  and `uninstall.sh`, piped to bash (`optional_package.dart`).
- Provider base URLs (used by the gateway, not the app directly):
  api.anthropic.com, api.openai.com, generativelanguage.googleapis.com,
  openrouter.ai, integrate.api.nvidia.com, api.deepseek.com, api.x.ai,
  api.minimax.io, and the Ollama host (default 127.0.0.1:11434).
- `google_fonts` downloads the Inter font at runtime from Google Fonts
  on first use.
- `android:usesCleartextTraffic="true"` is set globally in the manifest
  (needed for the local http/ws gateway); there is no network security
  config scoping cleartext to localhost.
- No checksum or signature verification anywhere: the rootfs tarball,
  the Node.js tarball and the Termux proot .debs are trusted on HTTPS
  alone (`bootstrap_service.dart`, `fetch-proot-binaries.sh`).

### 6.6 Logging and other exposure paths

- No `print`/`debugPrint`/`Log` calls in Dart. Kotlin logs sshd stderr
  at warn level (`SshForegroundService.kt`) and gateway output flows to
  the Flutter log sink; gateway stdout lines are stored raw in the log
  buffer, so the tokenised dashboard URL line is visible in the Logs
  screen and copyable with "copy all logs". Log lines are not redacted.
- The full token URL is shown in a notification
  (`gateway_service.dart:141`, `MainActivity.kt:643-672`) with the URL
  as notification text and BigTextStyle, visible on the lock screen /
  notification shade depending on device settings, and it opens in the
  browser when tapped.
- The dashboard card copies the full token URL to the clipboard
  (`dashboard_screen.dart:89`).
- API keys appear in the proot command line when a provider is saved:
  the key is JSON-encoded into a Node one-liner passed through
  `bash -c` (`provider_config_service.dart:96-120`). Visible to
  processes inside proot that can read the process list.
- The pairing code is validated against a strict regex before being
  interpolated into the auto-approve shell command
  (`node_service.dart:327-331`). Good.
- `readRootfsFile` / `writeRootfsFile` (`BootstrapManager.kt:1354-1366`)
  build `File("$rootfsDir/$path")` with no traversal guard; a `../..`
  path escapes the rootfs. All current Dart callers pass fixed paths, so
  there is no live exploit path, but the API is unsafe by construction.
- Tar extraction strips only leading `./` and `/` from entry names
  (`BootstrapManager.kt:109-110, 133-134, 322-323, 345-346`); a `..`
  entry in a tarball would write outside the rootfs (Zip-Slip). Sources
  are Ubuntu's CDN over HTTPS and the local apt cache, so this is a
  defence-in-depth gap, not a live hole.

## 7. Prioritized bugs and risks

### P0 - fix before any release

1. Snapshot export leaks the gateway token and all provider API keys to
   shared storage. Both snapshot writers embed the raw openclaw.json
   string, which contains `gateway.auth.token` and every
   `models.providers.*.apiKey`, and write it to `$sdcard/Download/` when
   storage permission is granted:
   - `screens/settings_screen.dart:349-362` (`_exportSnapshot`,
     `'openclawConfig': openclawJson` at line 354).
   - `screens/splash_screen.dart:78-109` (automatic version-change
     export, `'openclawConfig': openclawJson` at line 96).
   Both sites carry a comment claiming credentials are deliberately
   excluded and that "Auth tokens and the dashboard URL are omitted on
   purpose". That is false for the config blob: commit 1e1894b
   (v2026.9.14) removed only the three top-level token fields
   (`dashboardUrl`, `nodeDeviceToken`, `nodeGatewayToken`) and left
   `openclawConfig` untouched, so the CHANGELOG claim "Settings Snapshot
   No Longer Leaks Tokens" is only partially true. The manual export
   triggers on user action; the automatic export triggers silently on
   every app version change while storage permission is granted. Fix:
   strip `gateway.auth` and every `models.providers.*.apiKey` from the
   config before embedding it, or drop `openclawConfig` from the
   snapshot entirely.

### P1 - high

2. The full tokenised dashboard URL is shown in a notification
   (`gateway_service.dart:141`, `MainActivity.kt:643-672`). The token
   appears as notification text (and BigTextStyle), so it can be visible
   on the lock screen and in the notification shade, and tapping it opens
   the authenticated dashboard in the browser. Show a token-free message
   instead.
3. Remote node connections send the gateway auth token over cleartext
   `ws://` with no wss option (`node_ws_service.dart:32`). Localhost is
   fine; the remote-gateway mode exposes the token to anyone on the
   network path. Add a wss option for remote hosts, or warn in the UI.
4. `readRootfsFile` / `writeRootfsFile` have no path-traversal guard
   (`BootstrapManager.kt:1354-1366`). Add a canonical-path boundary
   check like the one in `deleteRecursively`.
5. Tar extraction has no Zip-Slip guard (`BootstrapManager.kt:109-110`,
   `133-134`, `322-323`, `345-346`). Reject entry names containing `..`
   segments.
6. No integrity verification for downloaded binaries: the Ubuntu rootfs
   and Node.js tarballs (`bootstrap_service.dart`) and the Termux proot
   .debs (`fetch-proot-binaries.sh`) are trusted on HTTPS alone. Add
   SHA-256 checks against pinned hashes.

### P2 - medium

7. Hard-coded 18789 fallbacks in the remote gateway form
   (`screens/node_screen.dart:32,128`). Use the resolved port
   (`GatewayConfig.port`) or the `defaultGatewayPort` constant.
8. Terminal PTY uname always reports aarch64
   (`services/terminal_service.dart:88-92`): the architecture detection
   try block is empty. Use `NativeBridge.getArch()` like the Kotlin
   gateway path does.
9. `scripts/build-apk.sh:13` checks for proot binaries at
   `android/app/jniLibs/...` but the real path is
   `android/app/src/main/jniLibs/...`, so the check never matches and the
   script re-downloads the binaries on every run.
10. Release builds fall back to the debug keystore when no
    `key.properties` exists (`flutter_app/android/app/build.gradle:74`).
    A release APK built without secrets is debug-signed; fail the build
    instead, or at least warn loudly.
11. No SSH password strength rule and no port range validation
    (`screens/ssh_screen.dart:76,100-106`). A one-character password is
    accepted, and an out-of-range port is passed to sshd.
12. The canvas capability is advertised as available (connect frame,
    config allow list) but always fails with NOT_IMPLEMENTED. Either
    implement it (webview_flutter is already a dependency) or stop
    advertising the three commands so the gateway does not offer them.
13. The gateway token is visible in the Logs screen: gateway stdout lines
    are stored and displayed raw, including the tokenised dashboard URL
    line, and "copy all logs" copies it. Redact `#token=...` from stored
    log lines. (Screenshots of the logs screen inherit the same issue.)
14. Unbounded `durationMs` for `camera.clip` and `screen.record`
    (`camera_capability.dart:128`, `screen_capability.dart:39`). Cap both
    (for example 60s) so a gateway cannot request an hours-long recording.

### P3 - low

15. `UpdateService._isNewer` (`services/update_service.dart:41-42`) uses
    `int.parse` on version segments, so a tag with a non-numeric segment
    (for example a pre-release suffix) throws. The caller catches it and
    reports "Could not check for updates", so the failure mode is benign.
16. CI verifies only 4 proot libraries per ABI
    (`.github/workflows/flutter-build.yml`); `libprootloader32.so` is
    fetched by the script but not checked.
17. `AGENTS.md` is stale: it claims 5 analyze infos (31 measured on
    Flutter 3.50) and the CI Flutter pin (3.44.8) differs from the local
    SDK (3.50.0).
18. `CHANGELOG.md` has no v2026.10.20 section (see section 4).
19. The node screen omits the Battery capability tile
    (`screens/node_screen.dart:181-234`).
20. Haptic pattern segments all vibrate, including waits
    (`services/capabilities/vibration_capability.dart:38-45`).
21. The sensor fallback message claims native integration is missing
    when it exists (`services/capabilities/sensor_capability.dart:62-69`).
22. Dead code listed in section 2.3 (unwired bridge methods, unused
    constants, unused CLI exports, the unused bionic_bypass.js asset).
    Harmless, but it is surface area for confusion.
23. `install.sh` prints a hard-coded `http://127.0.0.1:18789` dashboard
    URL at the end of install (cosmetic; the CLI itself resolves the
    port).

### Things checked and found sound

- Pairing code validation before shell use
  (`node_service.dart:327-331`).
- Token generation uses `Random.secure()` with 32 bytes
  (`gateway_service.dart`, `generateGatewayToken`).
- The auth token is never overwritten and password / trusted-proxy /
  none auth modes are left alone (`_ensureAuthToken` and the Node
  one-liner).
- Model entries are written as `{id}` objects in both config write paths
  and repaired on init.
- Camera, screen and sensor commands bring the app to the foreground
  before running; screen recording requires MediaProjection consent on
  every invocation.
- Foreground services hold wake locks with timeouts (1h setup, 24h
  gateway/node/terminal).
- `flutter analyze` reports 0 errors and 0 warnings; `flutter test` is
  52/52 green.

## 8. What was not verified

- Nothing was run on a device or emulator: no APK build (forbidden in
  this sandbox), no gateway start, no node pairing, no capability
  invocation, no SSH session. All findings are from reading code.
- Whether upstream OpenClaw actually reads `gateway.nodes.commands.allow`
  (the fix's premise) was not re-checked against upstream docs or source
  in this audit; the verification in section 3.1 confirms the app writes
  the keys the README and AGENTS.md say are canonical.
- The 300-level-style claims in the README (9 capabilities / 21
  commands) were verified by counting declarations in code, not by
  exercising the gateway.
- `npm test` and `eslint` were not run (the brief asked for the Flutter
  baseline only); `lib/test.js` was read and its assertions are
  consistent with the version state in section 4.
- Sibling workstream files added during this audit (listed in the scope
  note) were not audited.

## 9. Integrator resolutions (fork v1.0.0, Nov 16, 2026)

What the fork integrator did with the findings in section 7. Every fix
below is in the shipped tree; the verification numbers are in the
fork CHANGELOG entry and README.

Fixed:

- P0 (item 1) - snapshot credential leak: new
  `lib/services/snapshot_redaction.dart` (`redactSnapshotConfig`)
  strips `gateway.auth.token`, `gateway.auth.password` and every
  `models.providers.*.apiKey` from the config blob before it is
  embedded. Used at both export sites (settings manual export and
  splash auto-export); the misleading comments were corrected and the
  snapshot note now says keys must be re-entered after restore.
  Covered by `test/snapshot_redaction_test.dart` (5 tests).
- P1 (item 2) - token URL in notifications: `MainActivity`
  `showUrlNotification` now shows "Tap to open the dashboard" as the
  notification text; the tap intent still opens the full token URL.
- P1 (item 4) - rootfs path traversal: `BootstrapManager` gained
  `resolveInsideRootfs` (canonical-path, segment-based boundary
  check); `readRootfsFile` returns null and `writeRootfsFile` throws
  for paths escaping the rootfs.
- P1 (item 5) - Zip-Slip: both tar extraction loops (rootfs extract
  and `.deb` data.tar extract) reject entry names and hard-link
  targets containing `..` segments (`isZipSlipName`).
- P2 (item 7) - hard-coded 18789 fallbacks in `node_screen.dart` now
  route through `GatewayConfig.port` / `GatewayConfig.parsePort`
  (which also validates the 1..65535 range).
- P2 (item 8) - terminal PTY uname: `getProotShellConfig` now reads
  the real architecture via `NativeBridge.getArch()` and passes it to
  `buildProotArgs` as `config['machine']`.
- P2 (item 9) - `scripts/build-apk.sh` now checks
  `android/app/src/main/jniLibs/arm64-v8a/libproot.so` (the real
  path), so it no longer re-fetches binaries on every run.
- P2 (item 11) - SSH screen: port validated with
  `GatewayConfig.parsePort` (out-of-range shows an error instead of
  being passed to sshd); root password now requires at least 8
  characters.
- P2 (item 12) - canvas capability: implemented for real by the
  browser-control workstream (WebView-backed navigate/eval/snapshot);
  the node screen tile now says so instead of "Not available on
  mobile".
- P2 (item 13) - gateway token in logs: `GatewayService` redacts
  `#token=...` fragments from stored log lines (detection still runs
  on the raw line; only the stored copy is redacted).
- P2 (item 14) - `camera.clip` and `screen.record` durations capped
  at 60,000 ms.
- P3 (item 15) - `UpdateService._isNewer` uses `int.tryParse`, so a
  non-numeric tag segment counts as 0 instead of throwing. The update
  checker also fails fast with a clear message while the fork repo URL
  is still the `YOUR-GITHUB-USER` placeholder, and the settings screen
  now shows the check error instead of a generic message.
- P3 (item 16) - CI proot verification now also reports
  `libprootloader32.so` per ABI (informational; the file is only
  present when the fetch script finds it).
- P3 (item 17) - AGENTS.md updated: the analyze info count is now the
  measured 31 on Flutter 3.50, and CI Flutter is pinned to 3.50.0 to
  match local verification.
- P3 (item 19) - node screen gained the missing Battery capability
  tile.
- P3 (item 20) - haptic pattern: even indices are waits (delay only),
  odd indices vibrate, matching Android pattern semantics.
- P3 (item 21) - sensor fallback message corrected ("Sensor data not
  available on this device").

Not fixed (documented as known limits in the fork README and
docs/CAPABILITIES-MATRIX.md):

- P1 (item 3) - remote node connections still use cleartext `ws://`
  with no wss option. A wss rework touches the transport, the node
  screen and the gateway config; not attempted in the fork. Localhost
  connections are unaffected.
- P1 (item 6) - no SHA-256 verification for downloaded binaries
  (rootfs, Node.js tarball, proot .debs). Still trusted on HTTPS
  alone; adding pinned hashes is a follow-up, not a fork change.
- P2 (item 10) - release builds still fall back to the debug keystore
  when no `key.properties` exists. Failing the build instead would
  break the fork's CI release flow until the user adds signing
  secrets; the BUILD-GUIDE documents how to add them.
- P3 (item 22) - dead/unwired code listed in section 2.3 is kept.
  The fork drops nothing from upstream; dead code is surface area for
  confusion, not a defect.
- P3 (item 23) - upstream `install.sh` still prints a hard-coded
  dashboard URL. The file is kept untouched (it installs upstream
  from npm); the fork installer is `install-termux.sh`.

## 10. Fork removals

None. Zero files were deleted from the upstream tree. The fork only
adds files and edits existing ones; the full upstream tree (source,
docs, scripts, assets, workflows, installers) ships in the fork.
