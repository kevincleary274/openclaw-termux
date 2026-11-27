# Capabilities Matrix

Every capability in OpenClaw-Termux Pro v1.0.0, and where it runs.
Two install paths exist: the **Flutter app** (ready-made APK from
GitHub Releases, or built from source) and the **Termux CLI**
(`openclawx`, installed from the fork repo). The gateway itself is the
same OpenClaw gateway in both paths; the difference is what surrounds
it.

Legend: Yes = works in this path. No = not available in this path.
Partial = works with the stated limit.

## Gateway and setup

| Capability | Flutter app | Termux CLI | Notes |
|------------|-------------|------------|-------|
| OpenClaw gateway (Ubuntu + Node 22 under proot) | Yes | Yes | Same gateway; the app bundles its own proot, Termux uses proot-distro |
| One-command / one-tap setup | Yes | Yes | App: setup wizard. Termux: `openclawx setup` |
| Onboarding (API keys, binding) | Yes | Yes | App: onboarding terminal. Termux: `openclawx onboard` |
| Gateway start/stop + health checks | Yes | Yes | App: dashboard controls + foreground service. Termux: `openclawx start` |
| Web dashboard | Yes | Yes | App: built-in WebView. Termux: browser at the token URL |
| Custom gateway port (`gateway.port`) | Yes | Yes | Honoured everywhere in both paths |
| AI provider configuration (9 providers) | Yes | Partial | App: Providers screens. Termux: `openclawx configure` / edit openclaw.json |
| SSH server into proot | Yes | Partial | App: SSH screen. Termux: install openssh-server inside the Ubuntu shell yourself |
| Optional packages (Go, Homebrew, OpenSSH) | Yes | Partial | App: Packages screen. Termux: apt inside the Ubuntu shell |
| Update check (GitHub releases) | Yes | No | In-app only; Termux users re-run the installer or `git pull` |
| Snapshot export/import | Yes | No | In-app only; config is redacted (no tokens/keys) |
| Bionic bypass | Yes | Yes | Built into both paths |

## Browser control

| Capability | Flutter app | Termux CLI | Notes |
|------------|-------------|------------|-------|
| In-app browser UI (tabs, address bar) | Yes | No | Needs the Flutter app + WebView |
| Domain verification | Yes | No | Part of the browser engine |
| Credential vault (secure storage) | Yes | No | Android Keystore via flutter_secure_storage |
| Agent browsing (navigate/click/type/submit/extract/fill) | Yes | No | Runs on the browser engine |
| Pixel screenshots | Partial | No | Native channel exists but is UNVERIFIED (needs a device pass); falls back to DOM snapshot |
| Canvas node commands (`canvas.*`) | Yes | No | Need the browser engine running |

## Muse-like capabilities

| Capability | Flutter app | Termux CLI | Notes |
|------------|-------------|------------|-------|
| Persistent memory | Yes | No | sqflite, on-device; no UI in Termux |
| Goals tracking | Yes | No | sqflite, on-device |
| Scheduled jobs | Yes | Partial | App: WorkManager jobs. Termux: use cron inside proot (not wired to the app) |
| Gateway-command jobs execute against the live gateway | No | No | Jobs queue to `pending_gateway_commands.json` and notify; execution is not wired yet |
| Long tasks (multi-step, resumable) | Yes | No | In-app process only; pause when the app closes |
| Workspace / docs | Yes | No | On-device Markdown files + share sheet |
| Voice (speech input + TTS) | Yes | No | Needs OS speech services + microphone |
| Connectors (web search, GitHub) | Partial | No | Agent-facing framework; no dedicated UI screen in v1.0.0 |
| English + Bangla UI | Yes | No | The Muse-like screens only; the rest of the app is English |

## Node device capabilities

| Capability | Flutter app | Termux CLI | Notes |
|------------|-------------|------------|-------|
| Camera (`camera.snap/clip/list`) | Yes | No | Needs the app + camera permission |
| Flash (`flash.*`) | Yes | No | Needs the app |
| Location (`location.get`) | Yes | No | Needs the app + location permission |
| Screen recording (`screen.record`) | Yes | No | MediaProjection consent each time |
| Sensors (`sensor.read/list`) | Yes | No | Needs the app + body sensors permission |
| Haptic (`haptic.vibrate`) | Yes | No | Needs the app |
| Battery (`battery.status`) | Yes | No | Needs the app |
| Serial USB/BLE (`serial.*`) | Yes | No | Needs the app + USB/BLE permissions |
| Node pairing + WebSocket protocol | Yes | No | The node is the app; Termux has no node |

## Privilege paths

| Capability | Flutter app | Termux CLI | Notes |
|------------|-------------|------------|-------|
| Shizuku commands (uid 2000) | Yes | No | Needs the Shizuku app + authorization; Kotlin UNVERIFIED |
| Root commands (`su -c`) | Yes | Partial | App: detection + execution with approval. Termux: a rooted device can `su` in the shell directly |
| ADB status + pairing guides | Yes | No | Status only; the app never executes over ADB |
| Accessibility automation (tap/swipe/type) | Yes | No | Needs the accessibility service enabled; Kotlin UNVERIFIED |
| Notification listener + rules | Yes | No | Needs notification access; Kotlin UNVERIFIED |
| All-files access (opt-in folders) | Yes | Partial | App: guarded folder access. Termux: `termux-setup-storage` gives shared-storage access directly |
| App control (list/launch/uninstall) | Yes | No | Needs the app |
| Clipboard read/write + history | Yes | No | Needs the app |
| Share intake (ACTION_SEND queue) | Yes | No | Needs the app |
| Danger gate (blocklist + approval) | Yes | No | The gate lives in the app; Termux shell commands bypass it |

## What needs a real-device pass

Nothing in this section was verified in the fork sandbox (no device,
no Gradle build). Each item needs a device or a CI build before it can
be claimed to work:

- Kotlin native layer as a whole (first Gradle compile happens in CI
  or on a device build): PrivilegeChannels, ShizukuBridge,
  ShizukuCommandService, AccessibilityAutomationService,
  NotificationCaptureService, ShareIntentHandler, WebViewScreenshot,
  the traversal/Zip-Slip guards in BootstrapManager, the notification
  text change in MainActivity.
- WebView screenshot capture (PixelCopy path) and `canvas.snapshot`.
- Browser WebView behaviour on real pages (navigation delegate,
  downloads, JS click/type/submit/fill snippets).
- sqflite on device (memory + goals databases).
- Workmanager scheduling (one-off + periodic jobs firing, surviving
  reboot, notifications appearing).
- Speech-to-text and TTS in en-US and bn-BD, including the
  RECORD_AUDIO grant flow.
- Shizuku end to end (server start, grant, `id` returning uid 2000).
- Root detection and `su -c id` on a rooted device (and no root
  prompt on a stock device).
- Accessibility actions with approval; notification capture + rules;
  all-files access grants and refusals; share intents (cold + warm);
  app control (list/launch/uninstall with approval).
- Long-task shell steps (`sh -c` from the app sandbox).
- GitHub connector with a real token; DuckDuckGo Instant Answer API
  live responses.
- The full setup path (rootfs download, Node install, OpenClaw
  install) on a real device, and the gateway coming up.

## Known honest limits (v1.0.0)

- No APK was built in the sandbox (Gradle/JVM TCP is blocked there);
  the first real APK comes from the GitHub Actions workflow.
- Gateway-command jobs queue but do not execute against the live
  gateway.
- Connectors are agent-facing with no dedicated UI screen.
- Long tasks pause when the app closes (they resume, they do not run
  in the background).
- Remote node connections use cleartext `ws://` with no wss option.
- Downloaded binaries (rootfs, Node.js, proot .debs) are trusted on
  HTTPS alone; no SHA-256 verification.
- Release builds without signing secrets fall back to the debug
  keystore.
- No live LLM call was made during fork development (mock/default
  paths only).
- Translations (Bangla UI strings) are not native-speaker reviewed.
