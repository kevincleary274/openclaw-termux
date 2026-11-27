# OpenClaw-Termux Pro

[![Download APK](https://img.shields.io/badge/Download-APK-green?style=for-the-badge&logo=android)](https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/releases/latest)
[![Build Flutter APK & AAB](https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/actions/workflows/flutter-build.yml/badge.svg)](https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/actions/workflows/flutter-build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Node.js](https://img.shields.io/badge/Node.js-22-green?logo=node.js)](https://nodejs.org/)
[![Android](https://img.shields.io/badge/Android-10%2B-brightgreen?logo=android)](https://www.android.com/)
[![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter)](https://flutter.dev/)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/pulls)

<p align="center">
  <img src="assets/ic_launcher.png" alt="OpenClaw-Termux Pro" width="700"/>
</p>

> Run the **OpenClaw AI Gateway** on Android - standalone Flutter app
> with browser control, Muse-like personal systems, privilege paths
> and one-tap setup. Also available as a Termux CLI package, installed
> straight from GitHub.

**Fork of [mithun50/openclaw-termux](https://github.com/mithun50/openclaw-termux)**
(fork point: commit `5a4f3256b0d0ad6b8d6122ad16944bdb0d5d09cf`, Nov 12,
2026), which wraps the upstream
[OpenClaw](https://github.com/openclaw/openclaw) gateway. Both upstreams
are MIT-licensed; the LICENSE is kept, the upstream author (Mithun
Gowda B) stays credited, and every upstream file is kept in this tree.
What changed is in [CHANGELOG.md](CHANGELOG.md) under v1.0.0.

> **Setup note:** this fork ships with `YOUR-GITHUB-USER` as the
> GitHub username in its URLs until the fork repo is published. The
> maintainer replaces it with the real username after publishing (see
> [Publish the fork on GitHub](#publish-the-fork-on-github)). Until
> then, the Termux installer refuses to run with the placeholder and
> the in-app update checker reports that it is not configured. Both
> fail gracefully; neither crashes.

---

## Screenshots

Upstream screenshots (the fork UI keeps the same screens, plus the new
Browser, Memory, Goals, Jobs, Tasks, Workspace, Voice and Privilege
screens):

<table align="center">
  <tr>
    <td align="center"><img src="assets/dashboard.png" alt="Dashboard" width="220"/><br/><b>Dashboard</b></td>
    <td align="center"><img src="assets/setupscreen.png" alt="Setup" width="220"/><br/><b>Setup Wizard</b></td>
    <td align="center"><img src="assets/onboardingscreen.png" alt="Onboarding" width="220"/><br/><b>Onboarding</b></td>
  </tr>
  <tr>
    <td align="center"><img src="assets/websscreen.png" alt="Web Dashboard" width="220"/><br/><b>Web Dashboard</b></td>
    <td align="center"><img src="assets/logscreen.png" alt="Logs" width="220"/><br/><b>Logs</b></td>
    <td align="center"><img src="assets/settingsscreen.png" alt="Settings" width="220"/><br/><b>Settings</b></td>
  </tr>
</table>

---

## What is OpenClaw-Termux Pro?

OpenClaw-Termux Pro brings the [OpenClaw](https://github.com/openclaw/openclaw)
AI gateway to Android. It sets up a full Ubuntu environment via proot,
installs Node.js and OpenClaw, and provides a native Flutter UI to
manage everything - no root required. On top of the upstream
foundation, the fork adds a full browser the agent can drive, personal
systems like persistent memory and scheduled jobs, and opt-in
device-level access (Shizuku, root, accessibility, notifications).

### Two ways to use

| | **Termux CLI** (main method) | **Flutter App** (extra method) |
|---|---|---|
| Install | One-liner from GitHub (below) | Download the APK from Releases |
| Setup | `openclawx setup` | Tap "Begin Setup" |
| Gateway | `openclawx start` | Tap "Start Gateway" |
| Terminal | Termux shell / `openclawx shell` | Built-in terminal emulator |
| Dashboard | Browser at the token URL | Built-in WebView |
| Browser control, node capabilities, privilege paths | No (app-only) | Yes |

See [docs/CAPABILITIES-MATRIX.md](docs/CAPABILITIES-MATRIX.md) for the
full capability-by-capability split.

---

## What is new in the fork

- **Browser control** - a full in-app browser (multi-tab, domain
  verification, encrypted credential vault, downloads) with an agent
  that browses in steps under approval gating. No auto-payments,
  ever. Screenshots via a native PixelCopy channel (unverified until
  a device pass). The `canvas.*` node commands now work for real;
  upstream left them as a NOT_IMPLEMENTED stub.
- **Muse-like capabilities** - persistent memory, goals tracking,
  scheduled jobs (Workmanager), long multi-step tasks, a Markdown
  workspace, voice input + TTS, and an agent-facing connectors
  framework (web search + GitHub). English + Bangla UI. All data
  stays on-device.
- **Privilege paths** - opt-in, default-off device-level access:
  Shizuku, root, ADB status, accessibility automation, notification
  listener + rules, all-files access, app control, clipboard, share
  intake. Every privileged command passes a danger gate (blocklist +
  approval; no handler means deny).
- **Security fixes from the fork audit** - the headline one: snapshot
  exports no longer leak the gateway auth token or provider API keys
  (they did upstream, despite comments claiming otherwise). Plus:
  token redacted from notifications and stored logs, rootfs
  path-traversal guard, Zip-Slip guards in tar extraction, SSH
  validation, recording duration caps. Full list in
  [docs/AUDIT.md](docs/AUDIT.md), section 9.
- **Fork Termux installer** - `install-termux.sh` installs from the
  fork GitHub repo (clone + local install), never from upstream npm.
- **Fork identity** - app name OpenClaw-Termux Pro, version 1.0.0
  (semver), application ID `com.openclawtermuxpro.app` (coexists with
  upstream on one device), update checker pointed at the fork repo.

The complete feature list is in
[docs/FEATURES.md](docs/FEATURES.md).

---

## Important warnings

> **Storage permission** - This app does **NOT** need full storage
> access to function. If prompted, **deny** the storage permission
> unless you specifically need proot to access `/sdcard`. Granting
> `MANAGE_EXTERNAL_STORAGE` allows the proot environment to read and
> modify **all files** on your device including photos, downloads, and
> documents. Previous upstream versions requested this permission
> automatically on launch, which could lead to unintended data loss
> (see [#67](https://github.com/mithun50/openclaw-termux/issues/67),
> [#63](https://github.com/mithun50/openclaw-termux/issues/63)). This
> has been fixed - storage access is now opt-in from Settings only.

> **Battery optimization** - Disable battery optimization for the app
> (and for Termux, if you use the CLI path) in Android Settings to
> prevent Android from killing the gateway process in the background.
> Without this, the gateway may crash silently after a few minutes.

> **First launch** - The initial setup downloads ~500MB (Ubuntu rootfs
> + Node.js). Ensure you have a stable internet connection and
> sufficient storage before starting.

> **Rooting is optional** - Shizuku covers most of what the agent
> needs without root. If you do root your OnePlus 10R 5G, read
> [docs/ROOTING-ONEPLUS-10R.md](docs/ROOTING-ONEPLUS-10R.md) first:
> unlocking the bootloader wipes all data.

---

## Quick Start

### Method 1 - Termux from GitHub (main)

Prerequisites: Termux from [F-Droid](https://f-droid.org/packages/com.termux/)
(NOT the Play Store version), `termux-setup-storage` if the gateway
needs `/sdcard`, battery optimisation **Unrestricted** for Termux.

```bash
REPO_URL=https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro \
  curl -fsSL https://raw.githubusercontent.com/YOUR-GITHUB-USER/openclaw-termux-pro/main/install-termux.sh | bash
```

(Replace `YOUR-GITHUB-USER` with the fork owner's GitHub username.
The git-clone alternative: clone the repo, `cd` into it, run
`bash install-termux.sh`.)

Then:

```bash
openclawx setup     # installs proot + Ubuntu + Node.js + OpenClaw
openclawx onboard   # configure API keys (pick Loopback 127.0.0.1)
openclawx start     # start the gateway
openclawx status    # verify
```

Open the dashboard in your browser at the token URL printed by the
gateway. Full steps, everyday commands and Termux troubleshooting are
in [docs/USER-GUIDE.md](docs/USER-GUIDE.md) (English + Bangla).

Do NOT install with `npm install -g openclaw-termux`: that installs
upstream, not this fork. The fork is not published to npm; it is
installed from its GitHub repo. Upstream's `install.sh` is kept in
this tree untouched for reference - it installs upstream from npm.

### Method 2 - Ready-made APK (extra)

1. Download the APK from the fork repo's
   [Releases](https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/releases)
   page (`-arm64-v8a` for most modern phones, `-universal` if unsure).
2. Install the APK on your Android device.
3. Open the app and tap **Begin Setup**.
4. After setup completes, optionally install **Go** or **Homebrew**
   from the package cards.
5. Configure your API keys in **Onboarding**.
6. Tap **Start Gateway** on the dashboard.

Or build from source (see [docs/BUILD-GUIDE.md](docs/BUILD-GUIDE.md)):

```bash
git clone https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
cd openclaw-termux-pro
bash scripts/fetch-proot-binaries.sh   # required: jniLibs are gitignored
cd flutter_app
flutter build apk --release
```

---

## Publish the fork on GitHub

REQUIRED MANUAL STEP. The Muse GitHub App token cannot create repos
(403 "Resource not accessible by integration"), so the fork owner
publishes it himself:

1. Create an **empty** repo on github.com named
   `openclaw-termux-pro` (no README, no .gitignore, no license).
   Public if you want the one-liner installer to work for anyone;
   private needs a token for raw downloads (both are documented in
   [docs/BUILD-GUIDE.md](docs/BUILD-GUIDE.md)).
2. Extract the source zip, then:

```bash
cd openclaw-termux-pro
git init
git add .
git commit -m "OpenClaw-Termux Pro v1.0.0 (fork of mithun50/openclaw-termux)"
git branch -M main
git remote add origin https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
git push -u origin main
```

(If your local copy's `origin` still points at upstream, use
`git remote set-url origin <fork-url>` instead of adding a second
remote.)

3. Replace `YOUR-GITHUB-USER` with your real username in
   `flutter_app/lib/constants.dart`,
   `flutter_app/lib/screens/settings_screen.dart`, `package.json`
   and `install-termux.sh`, then commit and push.
4. Publish a release: bump the version in `package.json`,
   `flutter_app/pubspec.yaml` and `flutter_app/lib/constants.dart`,
   add a CHANGELOG section, push, then `git tag v1.0.0 && git push
   origin v1.0.0`. The Actions workflow builds the APKs + AAB and
   attaches them to the Release.

Full detail (signing, private-repo tokens, CI) is in
[docs/BUILD-GUIDE.md](docs/BUILD-GUIDE.md).

---

## Requirements

| Requirement | Details |
|-------------|---------|
| **Android** | 10 or higher (API 29) |
| **Storage** | ~500MB for Ubuntu + Node.js + OpenClaw |
| **Architectures** | arm64-v8a, armeabi-v7a, x86_64 |
| **Termux** (CLI only) | From [F-Droid](https://f-droid.org/packages/com.termux/) (NOT Play Store) |

---

## Features

### Flutter App
- **One-Tap Setup** - Downloads Ubuntu rootfs, Node.js 22, and OpenClaw automatically
- **Built-in Terminal** - Full terminal emulator with extra keys toolbar, copy/paste, clickable URLs
- **Gateway Controls** - Start/stop gateway with status indicator and health checks
- **AI Providers** - Configure API keys and select models for 9 providers (Anthropic, OpenAI, Google Gemini, OpenRouter, NVIDIA NIM, DeepSeek, xAI, MiniMax, Ollama)
- **SSH Remote Access** - Start/stop SSH server, set root password, view connection info with copyable commands
- **Configure Menu** - Run `openclaw configure` in a built-in terminal to manage gateway settings
- **Node Device Capabilities** - 9 capabilities (21 commands) exposed to AI via WebSocket node protocol
- **Token URL Display** - Captures auth token from onboarding, shows it with a copy button
- **Web Dashboard** - Embedded WebView loads the dashboard with authentication token
- **View Logs** - Real-time gateway log viewer with search/filter (tokens redacted)
- **Onboarding** - Configure API keys and binding directly in-app
- **Optional Packages** - Install Go (Golang), Homebrew, and OpenSSH as optional dev tools
- **Settings** - Auto-start, battery optimization, system info, package status, re-run setup, privilege paths
- **Foreground Service** - Keeps the gateway alive in the background with uptime tracking
- **Setup Notifications** - Progress bar notifications during environment setup
- **Browser Control** - Full browser + agent browsing with approval gating (fork)
- **Memory, Goals, Jobs, Tasks, Workspace, Voice** - On-device personal systems, EN + BN (fork)
- **Privilege Paths** - Shizuku, root, ADB, accessibility, notifications, all-files, app control (fork)

### Optional Packages

| Package | Install Method | Size |
|---------|---------------|------|
| **Go (Golang)** | `apt install golang` | ~150 MB |
| **Homebrew** | Official installer (with root workaround) | ~500 MB |
| **OpenSSH** | `apt install openssh-server` | ~10 MB |

Accessible from the setup wizard package cards, the dashboard
"Packages" card, or Settings > System Info.

### Node Device Capabilities

The Flutter app connects to the gateway as a **node**, exposing
Android hardware to the AI. Permissions are requested proactively
when the node is enabled.

| Capability | Commands | Permission |
|------------|----------|------------|
| **Camera** | `camera.snap`, `camera.clip`, `camera.list` | Camera |
| **Canvas** | `canvas.navigate`, `canvas.eval`, `canvas.snapshot` | None (WebView; implemented in the fork) |
| **Flash** | `flash.on`, `flash.off`, `flash.toggle`, `flash.status` | Camera (torch) |
| **Location** | `location.get` | Location |
| **Screen** | `screen.record` | MediaProjection consent |
| **Sensor** | `sensor.read`, `sensor.list` | Body Sensors |
| **Haptic** | `haptic.vibrate` | None |
| **Battery** | `battery.status` | None |
| **Serial** | `serial.list`, `serial.connect`, `serial.disconnect`, `serial.write`, `serial.read` | USB device consent |

That is **9 capabilities / 21 commands**. Before each gateway start
the app patches `openclaw.json` with:

```json5
{
  gateway: {
    nodes: {
      commands: { allow: ["camera.snap", "screen.record", "..."], deny: [] },
      pairing: { autoApproveLocal: true }
    }
  }
}
```

#### Using a capability from the AI

1. Open the app, go to **Node** and toggle it on. Grant the Android permissions when prompted.
2. Wait for the badge to read **paired**. The node auto-approves on localhost.
3. Ask the assistant for something that maps to a command, e.g. *"take a photo with the back camera"* (`camera.snap`) or *"what's my location?"* (`location.get`).
4. Verify from a shell if needed:

```bash
openclawx nodes list                 # should list the Android device
openclawx nodes describe --node <id> # shows effective invoke commands
```

Camera, screen, sensor, flash and location commands need the app in
the foreground - the app is brought forward automatically when a
request arrives, so keep the screen unlocked. Camera clips and screen
recordings are capped at 60 seconds.

### Termux CLI
- **One-Command Setup** - Installs proot-distro, Ubuntu, Node.js 22, and OpenClaw
- **Bionic Bypass** - Fixes `os.networkInterfaces()` crash on Android's Bionic libc
- **Smart Loading** - Shows spinner until the gateway is ready
- **Pass-through Commands** - Run any OpenClaw command via `openclawx`

---

## CLI Usage

```bash
# First-time setup (installs proot + Ubuntu + Node.js + OpenClaw)
openclawx setup

# Check installation status
openclawx status

# Start OpenClaw gateway
openclawx start

# Run onboarding to configure API keys
openclawx onboard

# Enter Ubuntu shell
openclawx shell

# Any OpenClaw command works directly
openclawx doctor
openclawx gateway --verbose
```

### Optional X/Twitter Workflows With TweetClaw

OpenClaw-Termux Pro can install regular OpenClaw plugins inside the
Android Ubuntu runtime. For X/Twitter automation, install TweetClaw
after setup:

```bash
openclawx plugins install @xquik/tweetclaw
openclawx plugins inspect tweetclaw --runtime
openclawx skills info tweetclaw
```

See [TweetClaw Mobile X/Twitter Workflows](docs/tweetclaw-mobile-workflows.md)
for Android credential handling, `tools.alsoAllow`, approval
boundaries, and battery optimization notes.

---

## Architecture

```
┌───────────────────────────────────────────────────┐
│                Flutter App (Dart)                 │
│  ┌──────────┐ ┌──────────┐ ┌──────────────┐       │
│  │ Terminal │ │ Gateway  │ │ Web Dashboard│       │
│  │ Emulator │ │ Controls │ │   (WebView)  │       │
│  └─────┬────┘ └─────┬────┘ └──────┬───────┘       │
│  ┌──────────┐ ┌──────────┐ ┌──────────────┐       │
│  │ Browser  │ │ Memory / │ │  Privilege   │       │
│  │ + Agent  │ │ Goals /  │ │  Paths       │       │
│  │          │ │ Jobs ... │ │  (Shizuku..) │       │
│  └─────┬────┘ └─────┬────┘ └──────┬───────┘       │
│        │            │             │               │
│  ┌─────┴────────────┴─────────────┴─────────────┐ │
│  │           Native Bridge (Kotlin)             │ │
│  └─────────────────┬────────────────────────────┘ │
│                    │                              │
│  ┌─────────────────┴────────────────────────────┐ │
│  │         Node Provider (WebSocket)            │ │
│  │  Camera · Flash · Location · Screen          │ │
│  │  Sensor · Haptic · Canvas · Battery · Serial │ │
│  └─────────────────┬────────────────────────────┘ │
└────────────────────┼──────────────────────────────┘
                     │
┌────────────────────┼──────────────────────────────┐
│  proot-distro      │              Ubuntu          │
│  ┌─────────────────┴──────────────────────────┐   │
│  │   Node.js 22.23 + Bionic Bypass            │   │
│  │   ┌─────────────────────────────────────┐  │   │
│  │   │  OpenClaw AI Gateway                │  │   │
│  │   │  http://localhost:18789             │  │   │
│  │   │  <- Node WS: 21 device commands     │  │   │
│  │   └─────────────────────────────────────┘  │   │
│  │   Optional: Go, Homebrew                   │   │
│  └────────────────────────────────────────────┘   │
└───────────────────────────────────────────────────┘
```

---

## Structure

One line per directory; the full map (every file) is in
[docs/STRUCTURE.md](docs/STRUCTURE.md).

```
openclaw-termux-pro/
├── .github/workflows/   # flutter-build.yml (APK/AAB + Release on v*), npm-publish.yml (neutralized)
├── assets/              # README screenshots + app icon (upstream)
├── bin/                 # openclawx CLI entry point
├── docs/                # All documentation (features, guides, audit, matrix, sources)
├── flutter_app/         # The Android app
│   ├── android/         # Gradle config, manifest, Kotlin native layer, resources
│   ├── assets/          # Bundled assets (bionic bypass, resolv.conf, fonts, icon)
│   ├── lib/             # Dart source (109 files)
│   │   ├── l10n/        # English + Bangla strings
│   │   ├── models/      # Data models (gateway, node, browser, memory, goals, jobs, tasks, docs)
│   │   ├── providers/   # State (setup, gateway, node, browser, memory, goals, jobs, tasks, workspace, voice, privilege)
│   │   ├── screens/     # 23 screens (incl. browser, memory, goals, jobs, tasks, workspace, voice, privilege)
│   │   ├── services/    # Business logic
│   │   │   ├── accessibility/  # UI automation facade
│   │   │   ├── browser_control/ # Browser engine, tabs, domain verifier, vault, agent
│   │   │   ├── capabilities/    # Node capability handlers (9 capabilities)
│   │   │   ├── connectors/      # Web search + GitHub connectors
│   │   │   ├── goals/           # Goals service
│   │   │   ├── memory/          # Memory service + database
│   │   │   ├── notifications/   # Notification listener + rules
│   │   │   ├── privilege/       # Danger gate, Shizuku/root/ADB, app control, clipboard, share
│   │   │   ├── scheduler/       # Scheduled jobs + Workmanager dispatcher
│   │   │   ├── storage/         # Safe all-files storage
│   │   │   ├── tasks/           # Long-task service
│   │   │   ├── voice/           # Speech + TTS
│   │   │   └── workspace/       # Workspace docs service
│   │   └── widgets/     # Reusable widgets
│   └── test/            # 25 test files (502 tests)
├── lib/                 # Termux CLI (index, installer, bionic bypass, postinstall, tests)
├── scripts/             # fetch-proot-binaries.sh, build-apk.sh
├── install-termux.sh    # Fork Termux installer (from GitHub)
├── install.sh           # Upstream installer (installs upstream from npm; kept untouched)
├── package.json         # Node package (name stays openclaw-termux; version 1.0.0)
├── AGENTS.md            # Contributor/agent guide + fork notes
├── CHANGELOG.md         # Release history
└── LICENSE              # MIT (upstream, kept)
```

---

## Configuration

### Onboarding

When running onboarding (in-app or via `openclawx onboarding`):

- **Binding**: Select `Loopback (127.0.0.1)` for non-rooted devices
- **API Keys**: Add your Gemini/OpenAI/Claude keys
- **Token URL**: The app automatically captures and stores the auth token URL (e.g. `http://localhost:18789/#token=...`)

### Gateway Port

The gateway listens on **18789** by default. To change it, set `gateway.port` in `openclaw.json`:

```bash
openclawx config set gateway.port 19000
```

Or edit `/root/.openclaw/openclaw.json` inside the proot environment:

```json5
{ gateway: { mode: "local", port: 19000 } }
```

Restart the gateway afterwards. The app reads `gateway.port` on every start and uses it for the health check, the dashboard URL, the node WebSocket connection and the notification, so the whole app follows your port.

Upstream precedence is `--port` > `OPENCLAW_GATEWAY_PORT` > `gateway.port` > `18789`.

### SSH Remote Access

SSH lets you reach the Ubuntu proot environment from a computer on the same network. The server runs **inside proot**, so you get the same root shell the gateway uses.

**Setup, in order:**

1. Install OpenSSH: **Settings > Packages > OpenSSH** (or `openclawx shell` then `apt install -y openssh-server`).
2. Open the **SSH** screen in the app.
3. Tap **Set Root Password** and choose a strong password (at least 8 characters). **This step is mandatory** - the server refuses to start without it.
4. Tap **Start SSH**. The screen then shows the exact `ssh` command to run, with a copy button.
5. From your computer, run the command shown, for example:

```bash
ssh root@192.168.1.42 -p 8022
```

**What the defaults are and why:**

| Setting | Value | Reason |
|---------|-------|--------|
| Port | `8022` | Non-privileged; proot cannot bind port 22 |
| User | `root` | proot fakes root; there is no other account |
| `PermitRootLogin` | `yes` | Required, since root is the only user |
| `PermitEmptyPasswords` | `no` | Prevents a passwordless root shell |
| `ListenAddress` | `0.0.0.0` | Binds all interfaces so it survives VPN/Wi-Fi changes |

> **Security:** because `ListenAddress` is `0.0.0.0`, anyone on your Wi-Fi can reach port 8022. Your root password is the only thing protecting the device - use a strong one, and stop the SSH server when you are done. On untrusted networks (cafes, hotels, offices) leave it off.

### Local Models with Ollama

Ollama runs open models on your own hardware, so no API key and no cloud round-trip. Run the daemon on a machine on your network (a phone is usually too slow for larger models):

```bash
# On your PC / server
ollama serve
ollama pull qwen3:8b
```

Then in the app: **Providers > Ollama**, leave the API key blank, and set the base URL to your host:

```
http://192.168.1.10:11434
```

> **Do not add `/v1`.** OpenClaw talks to Ollama's native `/api/chat` endpoint. The `/v1` OpenAI-compatible path breaks tool calling and models emit raw tool-call JSON as text. The app strips a trailing `/v1` for you.

Ollama Cloud works too - use `https://ollama.com` as the base URL with a real API key.

### Battery Optimization

> **Important:** Disable battery optimization for the app to keep the gateway alive in the background.

**For the Flutter app:** Settings > Battery Optimization > tap to disable

**For Termux:** Android Settings > Apps > Termux > Battery > **Unrestricted**

---

## Dashboard

Access the web dashboard at the token URL shown in the app (e.g. `http://localhost:18789/#token=...`).

The Flutter app automatically loads the dashboard with your auth token via the built-in WebView.

| Command | Description |
|---------|-------------|
| `/status` | Check gateway status |
| `/think high` | Enable high-quality thinking |
| `/reset` | Reset session |

---

## Troubleshooting

Short version; the full troubleshooting (Termux + app) and FAQ are in
[docs/USER-GUIDE.md](docs/USER-GUIDE.md).

### Gateway won't start

```bash
openclawx status
openclawx setup
openclawx onboard
```

### "os.networkInterfaces" error

Bionic Bypass not configured. Run setup again:

```bash
openclawx setup
```

### Process killed in background

Disable battery optimization for the app (or for Termux) in Android settings.

### Permission denied

```bash
termux-setup-storage
```

### Files deleted or missing after using the app

Upstream versions before v1.8.4 automatically requested full storage access and could follow symlinks into `/sdcard` during cleanup. **This has been fixed** - storage permission is no longer auto-requested, symlinks are not followed during deletion, and a path boundary check prevents any deletion outside the app's private directory. If you were affected upstream, see [#67](https://github.com/mithun50/openclaw-termux/issues/67).

To revoke storage permission: Android Settings > Apps > OpenClaw-Termux Pro > Permissions > Files and media > Don't allow.

---

## Honest limits (v1.0.0)

- No APK was built in the fork sandbox (Gradle/JVM TCP is blocked there); the first real APK comes from the GitHub Actions workflow.
- No device test, no live LLM call during fork development.
- The Kotlin native layer (privilege channels, Shizuku, accessibility, notification listener, share intake, WebView screenshot, the new guards) has never been compiled; the first compile is the CI build.
- Browser screenshots are unverified until a device pass (the agent falls back to a DOM snapshot).
- Gateway-command jobs queue but do not execute against the live gateway.
- Connectors are agent-facing with no dedicated UI screen.
- Long tasks pause when the app closes (they resume, they do not run in the background).
- Remote node connections use cleartext `ws://` with no wss option.
- Downloaded binaries are trusted on HTTPS alone (no SHA-256 verification).
- Release builds without signing secrets fall back to the debug keystore.
- Bangla UI strings are not native-speaker reviewed.

The full list, with the device-pass checklist, is in
[docs/CAPABILITIES-MATRIX.md](docs/CAPABILITIES-MATRIX.md).

---

## Documentation

| Doc | What it is |
|-----|-----------|
| [docs/USER-GUIDE.md](docs/USER-GUIDE.md) | Full user guide, English + Bangla |
| [docs/FEATURES.md](docs/FEATURES.md) | Complete feature list |
| [docs/BUILD-GUIDE.md](docs/BUILD-GUIDE.md) | Build from source, GitHub upload, releases, signing, CI |
| [docs/CAPABILITIES-MATRIX.md](docs/CAPABILITIES-MATRIX.md) | Every capability x (Flutter app / Termux CLI) + device-pass list |
| [docs/PRIVACY.md](docs/PRIVACY.md) | What stays on-device, what leaves it, where credentials live |
| [docs/STRUCTURE.md](docs/STRUCTURE.md) | Full project-tree map |
| [docs/SOURCES.md](docs/SOURCES.md) | Attribution for every sourced item |
| [docs/AUDIT.md](docs/AUDIT.md) | Codebase audit + integrator resolutions |
| [docs/ROOTING-ONEPLUS-10R.md](docs/ROOTING-ONEPLUS-10R.md) | Rooting guidance for the OnePlus 10R 5G |
| [docs/MASTER-PROMPT.md](docs/MASTER-PROMPT.md) | Reusable prompt for rebuilding/extending this fork |
| [docs/tweetclaw-mobile-workflows.md](docs/tweetclaw-mobile-workflows.md) | TweetClaw X/Twitter workflows (upstream) |
| [docs/handoff-browser-control.md](docs/handoff-browser-control.md) | Browser workstream build record |
| [docs/handoff-muse-like.md](docs/handoff-muse-like.md) | Muse-like workstream build record |
| [docs/handoff-privilege.md](docs/handoff-privilege.md) | Privilege workstream build record |

---

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

Read [AGENTS.md](AGENTS.md) first: it has the house rules (no em/en dashes, no credential logging, version sync, verify with `flutter analyze` + `flutter test` + `npm test` + `npx eslint .`).

---

## Attribution

**Upstream author:** Mithun Gowda B - GitHub: [@mithun50](https://github.com/mithun50) - Email: [mithungowda.b7411@gmail.com](mailto:mithungowda.b7411@gmail.com) - Upstream repo: [mithun50/openclaw-termux](https://github.com/mithun50/openclaw-termux) - Upstream OpenClaw: [openclaw/openclaw](https://github.com/openclaw/openclaw)

**Fork:** OpenClaw-Termux Pro v1.0.0. Fork repository, releases and issues live under the fork owner's GitHub account (placeholder `YOUR-GITHUB-USER` until published).

---

## License

MIT License - see [LICENSE](LICENSE) file for details.
