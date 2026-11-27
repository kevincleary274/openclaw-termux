# OpenClaw-Termux Pro - Features

Complete feature list of the fork, accurate to the shipped v1.0.0
code. Upstream features are listed first, then everything the fork
adds. Honest limits are marked inline and collected in
`docs/CAPABILITIES-MATRIX.md`.

## Upstream features (kept)

### Flutter app

- One-tap setup: downloads the Ubuntu 24.04 rootfs, Node.js 22.23.2
  and OpenClaw automatically, with step progress and a foreground
  service holding a wake lock.
- Built-in terminal: full PTY terminal emulator (xterm) into proot
  bash, with an extra-keys toolbar, copy/paste and clickable URLs.
- Gateway controls: start/stop, status, health checks, auto-restart
  (max 5, capped backoff), uptime tracking, foreground service.
- Dashboard URL capture: the tokenised dashboard URL is captured from
  gateway stdout (any-port regex, box-drawing/ANSI tolerant) and shown
  with a copy button.
- Web dashboard: embedded WebView loading the tokenised dashboard URL.
- AI providers: API keys and model selection for 9 providers
  (Anthropic, OpenAI, Google Gemini, OpenRouter, NVIDIA NIM, DeepSeek,
  xAI, MiniMax, Ollama with editable base URL and no key required).
- Onboarding: runs `openclaw onboard` in a PTY terminal.
- Configure: runs `openclaw configure` in a PTY terminal.
- SSH remote access: OpenSSH server inside proot (port 8022), root
  password setup, pre-flight shadow check, copyable connect commands.
- Optional packages: Go (~150 MB), Homebrew (~500 MB), OpenSSH
  (~10 MB), installable from the setup wizard or the Packages screen.
- Logs: gateway log viewer with search/filter, copy-all, screenshot.
  Stored log lines have `#token=...` fragments redacted (fork fix).
- Settings: auto-start, battery optimisation, storage permission,
  node toggle, system info, snapshot export/import, update check,
  project links.
- Snapshot export/import: backs up the gateway config and preferences
  to Downloads or the app documents directory. The fork redacts the
  gateway auth token and all provider API keys from the exported
  config (see `docs/AUDIT.md`, P0).
- Update check: compares the installed version against the latest
  GitHub release tag.
- Custom gateway port: `gateway.port` in openclaw.json is honoured
  everywhere (health checks, dashboard URL, node WebSocket,
  notification). Precedence: `--port` > `OPENCLAW_GATEWAY_PORT` >
  `gateway.port` > 18789.
- Node protocol: the app connects to the gateway as a node over
  WebSocket with Ed25519 challenge/response auth, pairing, a 45s
  watchdog and auto-reconnect.

### Node device capabilities (9 capabilities, 21 commands)

| Capability | Commands | Permission |
|------------|----------|------------|
| Camera | `camera.snap`, `camera.clip`, `camera.list` | Camera |
| Canvas | `canvas.navigate`, `canvas.eval`, `canvas.snapshot` | None (WebView) |
| Flash | `flash.on`, `flash.off`, `flash.toggle`, `flash.status` | Camera (torch) |
| Location | `location.get` | Location |
| Screen | `screen.record` | MediaProjection consent each time |
| Sensor | `sensor.read`, `sensor.list` | Body Sensors |
| Haptic | `haptic.vibrate` | None |
| Battery | `battery.status` | None |
| Serial | `serial.list`, `serial.connect`, `serial.disconnect`, `serial.write`, `serial.read` | USB device consent / BLE |

Camera clips and screen recordings are capped at 60 seconds (fork
fix). Camera, screen, sensor, flash and location commands bring the
app to the foreground first.

### Termux CLI (`openclawx`)

- `openclawx setup`: installs proot-distro, Ubuntu, Node.js 22 and
  OpenClaw, plus the Bionic bypass and a Termux wake-lock script.
- `openclawx status`: installation status.
- `openclawx start`: starts the gateway with a spinner until ready.
- `openclawx shell` / `openclawx ubuntu`: Ubuntu shell.
- `openclawx onboard`: pass-through to `openclaw onboard`.
- Any other command passes through to `openclaw` inside proot
  (`openclawx doctor`, `openclawx gateway --verbose`, ...).
- Bionic bypass: fixes the `os.networkInterfaces()` crash on Android's
  Bionic libc.
- TweetClaw plugin support for X/Twitter workflows (see
  `docs/tweetclaw-mobile-workflows.md`).

## Fork additions

### Browser control (new in v1.0.0)

Full in-app browser with agent-driven browsing, on the dashboard as
**Browser**.

- Multi-tab browsing (up to 20 tabs) with per-tab history, persisted
  across restarts.
- Address bar with a security indicator (domain safety verdict on
  every navigation).
- Domain verification before any credential entry and on every
  navigation: safe / warn / blocked verdicts, with a built-in
  blocklist for seed-phrase and giveaway lures.
- Credential vault: saved logins in flutter_secure_storage (Android
  Keystore), exact-registered-domain fill only, refusal on
  payment/checkout pages, card numbers never saved (Luhn-checked
  rejection).
- Agent browsing: step-by-step plans (navigate, click, type, submit,
  wait, screenshot, extract, fill) with a 30-step default limit.
- Approval gating: consequential steps (form submit, credential fill,
  clicks) need explicit approval in the app; approvals auto-refuse
  after 120 seconds; no approval handler means refusal.
- No auto-payments, ever: payment/buy/checkout steps are refused
  outright, with no approval prompt.
- Downloads: intercepted by extension, fetched with `http`, saved to
  the app private documents directory, capped at 100 MB, file names
  sanitized.
- Screenshots: real pixel capture through a native Kotlin channel
  (`openclaw_pro/webview_screenshot`, PixelCopy). UNVERIFIED: needs a
  device pass. When capture is unavailable the agent falls back to a
  DOM snapshot and says so.
- Canvas capability implemented for real: `canvas.navigate`,
  `canvas.eval`, `canvas.snapshot` now work through the browser engine
  (upstream was a NOT_IMPLEMENTED stub). Needs the browser engine
  running; otherwise returns an honest `CANVAS_UNAVAILABLE` error.

### Muse-like capabilities (new in v1.0.0)

Six on-device systems, all reachable from the dashboard. Nothing from
memory, goals, tasks or workspace is sent to any AI provider
automatically; only the user's prompt plus explicitly approved context
leaves the device. UI strings are English + Bangla (real Bangla).

- **Memory**: persistent notes with categories (fact, preference,
  note, other), full-text search, sqflite storage, JSON export/import
  with copy and share-sheet support.
- **Goals**: goals with progress (0-100), status (active, paused,
  done), milestones, sqflite storage.
- **Scheduled jobs**: one-off and periodic background jobs via
  WorkManager (15-minute minimum interval for periodic jobs). Three
  kinds: notification, gateway command, workflow note. Gateway-command
  jobs queue the command text to `pending_gateway_commands.json` and
  notify; they do NOT execute against the live gateway yet (the
  gateway is not reachable from the background isolate).
- **Long tasks**: multi-step tasks (shell, HTTP, wait, notification,
  note steps) that persist across restarts; interrupted tasks resume
  from the last persisted step. Tasks run in the app process and pause
  when the app closes.
- **Workspace**: Markdown documents with templates (note, plan,
  checklist, blank), stored as files on-device, export via the system
  share sheet.
- **Voice**: speech-to-text listening and text-to-speech speaking in
  English and Bangla (bn-BD needs a Bangla voice pack on the device),
  rate/pitch controls, locale switcher (globe icon).
- **Connectors** (agent-facing, no UI screen in v1.0.0): a registry
  plus two built-ins - web search (DuckDuckGo Instant Answer API) and
  GitHub (public API; token stored in secure storage).

### Privilege paths (new in v1.0.0)

Opt-in device-level access on the user's own phone, all default-off
and reversible from **Settings > Privilege and access**. "Jailbreaks"
here means device-level access only, never bypassing AI safety.

- **Danger gate**: every privileged command passes a blocklist
  (hard-blocked: `rm -rf /`, `mkfs`, `dd` to a device, writes to
  `/dev/sd*`/`nvme*`/`mmcblk*`, fork bombs, `curl|sh`, ...) plus a
  caution list that needs explicit approval. No approval handler
  means deny (fail closed). Least privilege: Shizuku is preferred
  over root when both are ready.
- **Shizuku**: shell-level (uid 2000) commands without root, via the
  Shizuku app + a user service. Status, setup guide, permission flow.
- **Root**: detection (fake-shell testable) and `su -c` execution on
  devices the user rooted themselves. The app never roots the device.
  See `docs/ROOTING-ONEPLUS-10R.md` for the OnePlus 10R guide.
- **ADB**: wireless/USB debugging status + pairing guides. The app
  never executes code over ADB itself.
- **App control**: list installed apps, launch, open settings,
  uninstall (approval + danger check + system-package denylist; never
  this app itself).
- **Accessibility automation**: tap, swipe, type, back, home, open
  app - each action opt-in and approval-gated. The service ignores
  accessibility events; it acts on request, it does not observe the
  screen.
- **Notification listener**: captures notifications into a ring
  buffer (200) with a rules engine (match package/title/text, then
  log, note, or workflow hook). Skips this app's own notifications.
- **All-files access**: opt-in folder approval with boundary checks,
  symlink refusal on delete (checked on the lexical path before
  resolving), traversal refusal, system-root refusal, 5000-entry
  recursive delete cap.
- **Clipboard**: read/write + capped on-device history.
- **Share intake**: ACTION_SEND text/links from other apps land in a
  share queue for the agent (cold start and warm).

### Security and audit fixes (new in v1.0.0)

From the fork audit (`docs/AUDIT.md`, section 9):

- P0 fixed: snapshot exports no longer leak the gateway auth token or
  provider API keys (redaction + tests).
- P1 fixed: dashboard token no longer shown in notification text;
  rootfs file access has a path-traversal guard; tar extraction
  rejects Zip-Slip entries.
- P2 fixed: hard-coded 18789 fallbacks routed through GatewayConfig;
  terminal uname reports the real architecture; build-apk.sh checks
  the correct jniLibs path; SSH port validated and root password
  needs 8+ characters; gateway token redacted from stored logs;
  camera/screen recording durations capped.
- P3 fixed: robust version comparison, Battery tile on the node
  screen, haptic pattern waits, sensor message, CI
  libprootloader32 reporting.

### Fork identity

- App name OpenClaw-Termux Pro, version 1.0.0 (semver, not upstream
  date versions), application ID `com.openclawtermuxpro.app` (coexists
  with upstream on one device).
- GitHub URLs repointed to the fork repo placeholder
  (`YOUR-GITHUB-USER/openclaw-termux-pro`); the update checker fails
  gracefully until the placeholder is replaced.
- CLI banner shows the fork name; the `openclawx` command name is
  unchanged.
- Fork Termux installer `install-termux.sh`: installs from the fork
  GitHub repo (clone + local `npm install -g`), never from upstream
  npm.
- GitHub Actions: Flutter 3.50.0, debug + release APK + AAB, Release
  created on version tags. npm publish workflow neutralized (the fork
  is not published to npm).
