# Sources and Attribution

Every sourced item in OpenClaw-Termux Pro, in one place. All fork code
itself is original work written for this fork; nothing is copied from
another project without attribution. Upstream code is kept under its
original MIT license with its authorship intact.

## Upstream projects

| Item | Source | License | What it is here |
|------|--------|---------|-----------------|
| openclaw-termux | https://github.com/mithun50/openclaw-termux (fork point: commit `5a4f3256b0d0ad6b8d6122ad16944bdb0d5d09cf`, Nov 12, 2026) | MIT | The entire baseline: Flutter app, Kotlin native layer, Termux CLI, scripts, workflows, docs, assets |
| OpenClaw | https://github.com/openclaw/openclaw | MIT | The AI gateway this app runs (installed at setup time, not vendored) |
| OpenClaw docs | https://docs.openclaw.ai | - | Config key reference (notably `gateway.nodes.commands.allow` / `.deny`) |

The upstream author is Mithun Gowda B
(mithungowda.b7411@gmail.com). The fork keeps his name and email in
`AppConstants` and in the README; the fork's own repository, releases
and issues live under the fork owner's GitHub account (placeholder
`YOUR-GITHUB-USER` until published).

## Flutter packages (pub.dev)

Direct dependencies from `flutter_app/pubspec.yaml`, with the resolved
versions from `flutter_app/pubspec.lock` at v1.0.0:

| Package | Version | Used for |
|---------|---------|----------|
| xterm | 4.0.0 | Terminal emulator widget |
| flutter_pty | 0.4.2 | PTY for the terminal screens |
| webview_flutter | 4.14.1 | Web dashboard + browser control WebView |
| dio | 5.11.1 | Rootfs/Node downloads |
| http | 1.6.0 | Update check, browser downloads, connectors |
| provider | 6.1.5+1 | State management |
| shared_preferences | 2.5.5 | App settings, node identity, browser tabs |
| path_provider | 2.1.6 | App directories |
| permission_handler | 11.4.0 | Runtime permission requests |
| url_launcher | 6.3.2 | Opening external links |
| web_socket_channel | 3.0.3 | Node WebSocket transport |
| cryptography | 2.9.0 | Ed25519 node identity signing |
| google_fonts | 6.3.3 | Inter font (downloaded at runtime) |
| uuid | 4.6.0 | Request IDs, doc/entry IDs |
| camera | 0.11.4 | `camera.snap` / `camera.clip` |
| geolocator | 12.0.0 | `location.get` |
| flutter_blue_plus | 1.36.8 | BLE serial (Nordic UART) |
| usb_serial | 0.5.2 | USB serial |
| flutter_secure_storage | 11.2.0 | Browser credential vault, connector tokens (Android Keystore) |
| sqflite | 2.4.6 | Memory + goals databases |
| path | 1.9.1 | Path manipulation |
| flutter_local_notifications | 23.0.2 | Job/task notifications |
| workmanager | 0.10.10 | Scheduled background jobs |
| flutter_tts | 4.2.5 | Text-to-speech (Voice screen) |
| speech_to_text | 7.5.0 | Speech recognition (Voice screen) |
| share_plus | 13.3.1 | Share sheet for workspace/memory export |

Dev dependencies: `flutter_test` (SDK), `flutter_lints` 5.0.0.

Transitive dependencies are listed in full in
`flutter_app/pubspec.lock`.

## Android / Gradle dependencies

| Artifact | Version | Used for |
|----------|---------|----------|
| org.apache.commons:commons-compress | 1.26.0 | Tar extraction (rootfs, .deb) |
| org.tukaani:xz | 1.9 | XZ decompression |
| com.github.luben:zstd-jni | 1.5.6-4 | Zstd decompression |
| dev.rikka.shizuku:api | 13.1.5 | Shizuku client API |
| dev.rikka.shizuku:provider | 13.1.5 | ShizukuProvider (IPC handshake) |

Shizuku docs: https://shizuku.rikka.app/ (developer guide and API
reference). The Shizuku app itself (v13.6.0 at the time of writing) is
a separate install from GitHub / Google Play; this repo only ships the
client libraries.

## Node.js packages (npm)

Direct dependencies from `package.json`:

| Package | Constraint | Used for |
|---------|-----------|----------|
| chalk | ^5.3.0 | CLI colours |
| inquirer | ^9.2.12 | CLI prompts |
| ora | ^7.0.1 | CLI spinners |

Dev dependencies: `eslint` ^9.17.0, `@eslint/js` ^9.17.0, `globals`
^15.14.0. Locked versions are in `package-lock.json`.

## Network APIs used by the app

| API / endpoint | Used by | Notes |
|----------------|---------|-------|
| GitHub REST API (`api.github.com/repos/<user>/<repo>/releases/latest`) | Update checker | Public, unauthenticated; points at the fork repo once published |
| GitHub REST API (via connector) | GitHub connector | Needs a user-provided personal access token, stored in secure storage |
| DuckDuckGo Instant Answer API (`api.duckduckgo.com`) | Web search connector | Public, unauthenticated, unversioned; response shape can drift |
| Ubuntu CDNs (`cdimage.ubuntu.com`) | Setup | Ubuntu base rootfs tarball |
| nodejs.org (`nodejs.org/dist/`) | Setup | Node.js binary tarball |
| packages.termux.dev | proot fetch script | proot / libtalloc / libandroid-shmem .deb packages |
| deb.nodesource.com | Termux CLI installer | NodeSource setup script (Termux path only) |
| Google Fonts | `google_fonts` | Inter font, downloaded at runtime on first use |
| Provider APIs (Anthropic, OpenAI, Google, OpenRouter, NVIDIA, DeepSeek, xAI, MiniMax, Ollama) | Gateway | Used by the OpenClaw gateway, not directly by the app; see `docs/PRIVACY.md` |

## Android documentation

- AccessibilityService: https://developer.android.com/reference/android/accessibilityservice/AccessibilityService
- NotificationListenerService: https://developer.android.com/reference/android/service/notification/NotificationListenerService
- PixelCopy: https://developer.android.com/reference/android/view/PixelCopy
- MANAGE_EXTERNAL_STORAGE / all-files access: https://developer.android.com/training/data-storage/manage-all-files
- WorkManager: https://developer.android.com/topic/libraries/architecture/workmanager
- Shizuku: https://shizuku.rikka.app/

## Rooting guide sources

See the Sources section in `docs/ROOTING-ONEPLUS-10R.md`:

- DroidRooter, "How to Root OnePlus Devices in 2026":
  https://www.droidrooter.com/blog/oneplus-root-guide-2026
- GetDroidTips, "How to Root OnePlus 10R 5G using Magisk without TWRP":
  https://www.getdroidtips.com/root-oneplus-10r-5g/
- YTECHB, "How to Root OnePlus 10R and Unlock Bootloader":
  https://www.ytechb.com/how-to-root-oneplus-10r-and-unlock-bootloader/
- AndroidBiits, "How to Unlock Bootloader in OnePlus 10R CPH2411 Easily":
  https://androidbiits.com/unlock-bootloader-oneplus-10r-cph2411-easily/
- Magisk releases: https://github.com/topjohnwu/Magisk/releases

## Fonts and assets

- DejaVu Sans Mono (`flutter_app/assets/fonts/`): free font, see its
  own license in the upstream repo.
- Inter (via `google_fonts`): SIL Open Font License 1.1.
- App icon and README screenshots under `assets/` are upstream
  artwork, kept as-is.
