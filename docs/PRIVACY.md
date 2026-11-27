# Privacy - OpenClaw-Termux Pro

What stays on your device, what leaves it, and where credentials live.
This is a statement of what the code actually does in v1.0.0, not a
legal policy. The upstream privacy policy is kept at
`docs/privacy-policy.html`.

## What stays on-device

- **Memory, goals, tasks, workspace docs**: stored on-device only
  (sqflite databases and files under the app private directory).
  Nothing from them is sent to any AI provider automatically.
- **Browser data**: tabs, history and downloads stay in the app
  private directory. Downloads never go to shared storage.
- **Voice**: speech recognition and text-to-speech use the OS speech
  services on the device. (Note: some Android speech services send
  audio to the cloud; that is the OS service's behaviour, not this
  app's.)
- **Notification captures**: kept in an in-memory ring buffer (200
  entries) and in local rule logs; never uploaded.
- **Share intake**: shared text/links sit in a local queue for the
  agent.
- **Logs**: gateway logs are stored in memory (500-line ring buffer)
  and shown in the Logs screen. Stored lines have `#token=...`
  fragments redacted.
- **No analytics SDK**: the app ships no analytics, crash reporting
  or tracking SDK.

## What goes to an AI provider

Only the user's prompt plus explicitly approved context leaves the
device, and only to the provider the user configured (Anthropic,
OpenAI, Google, OpenRouter, NVIDIA, DeepSeek, xAI, MiniMax, or a
self-hosted Ollama). Concretely:

- When you ask the assistant something, your message goes to the
  configured provider - that is what an AI gateway does.
- When you ask for a node capability (take a photo, read my location,
  record my screen), the resulting data (photo, coordinates,
  recording) is sent to the provider as part of the conversation, so
  the assistant can answer. Camera, screen, sensor, flash and
  location commands bring the app to the foreground first, so you see
  it happening.
- Memory, goals, tasks and workspace content are NOT attached to
  provider requests automatically. If you want the assistant to use
  them, you share them explicitly.
- The browser agent's page content goes to the provider only as part
  of the agent run you started. Passwords and typed text never appear
  in logs, step results or summaries.

## Where credentials live (stated as it is)

| Credential | Where | Protection |
|------------|-------|------------|
| Node Ed25519 private key | SharedPreferences (`node_ed25519_private`, base64) | App-private XML, plaintext on disk, NOT encrypted. Excluded from Android backup and device transfer |
| Node device token, gateway token (manual entry), dashboard URL (contains the gateway token) | SharedPreferences | Same as above |
| Gateway auth token + all provider API keys | `/root/.openclaw/openclaw.json` inside the rootfs (app private directory) | Plaintext file in the app private directory. NOT excluded from Android backup (it lives under filesDir, which backup includes by default) |
| Browser saved logins | flutter_secure_storage | Android Keystore-backed encryption |
| GitHub connector token | flutter_secure_storage | Android Keystore-backed encryption |
| Root password (SSH) | Not stored | Passed once through the method channel to `chpasswd` inside proot |

Honest gaps:

- The node private key and tokens in SharedPreferences are not
  encrypted at rest. They are app-private (other apps cannot read
  them without root) and excluded from backup, but a rooted device or
  a backup extraction could read them. Moving them to
  flutter_secure_storage is a follow-up, not done in v1.0.0.
- openclaw.json is included in Android backup by default because it
  lives under filesDir. If you back up the app, the backup contains
  your gateway token and provider API keys. Keep your backups
  private.
- API keys briefly appear in a proot command line when a provider is
  saved (the key is JSON-encoded into a Node one-liner). Processes
  inside proot that can read the process list could see it.

## Snapshots (fixed in the fork)

Snapshots are written to shared storage (`$sdcard/Download/`) when
storage permission is granted, so any app with storage access could
read them. Upstream snapshots embedded the raw openclaw.json, leaking
the gateway token and all provider API keys despite comments claiming
otherwise (see `docs/AUDIT.md`, P0). The fork redacts the config
before embedding: `gateway.auth.token`, `gateway.auth.password` and
every `models.providers.*.apiKey` are stripped; non-secret config is
kept. Restoring a snapshot means re-entering the gateway token and
provider keys. The redaction is covered by
`test/snapshot_redaction_test.dart`.

## Network calls the app makes

| Call | Destination | Data sent |
|------|-------------|-----------|
| Gateway health checks | `http://127.0.0.1:<port>` (localhost) | Nothing sensitive |
| Node WebSocket | `ws://<host>:<port>` | Gateway auth token (cleartext; fine on localhost, exposed on a network path for remote gateways - no wss option yet) |
| Update check | `api.github.com` (fork repo) | No credentials; GitHub sees your IP |
| Rootfs / Node.js downloads | `cdimage.ubuntu.com`, `nodejs.org` | Nothing sensitive |
| proot binaries | `packages.termux.dev` | Nothing sensitive |
| Inter font | Google Fonts | Nothing sensitive (font request) |
| Web search connector | `api.duckduckgo.com` | Your search query |
| GitHub connector | `api.github.com` | Your query + your token (when configured) |
| Provider APIs | Per-provider hosts | Your prompts + approved context (via the gateway) |

## Permissions and what they expose

See `docs/USER-GUIDE.md` (Privilege paths) for the plain-language
explanation of each privilege path, and `docs/handoff-privilege.md`
for the full permission table. The short version: every powerful
permission (Shizuku, root, accessibility, notification listener,
all-files access, storage) is opt-in, default-off, and reversible
from Settings. Storage permission, when granted, also bind-mounts
`/storage` and `/sdcard` into proot, so the gateway and its agent can
read and write shared storage - grant it only if you need that.
