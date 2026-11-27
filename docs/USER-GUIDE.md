# User Guide - OpenClaw-Termux Pro

Two parts: English first, then Bangla (বাংলা). Both cover the same
ground: installing, first run, the gateway, browser control, the
personal systems (memory, goals, jobs, tasks, workspace, voice), the
privilege paths, troubleshooting and FAQ.

---

# Part 1 - English

## Which install method?

There are two ways to run OpenClaw-Termux Pro. Both give you the same
OpenClaw gateway; they differ in what surrounds it.

| | Termux install (MAIN method) | Android app (EXTRA method) |
|---|---|---|
| What you get | The `openclawx` command in Termux, running the gateway inside Ubuntu under proot | The full Flutter app: gateway + terminal + dashboard + browser + node device capabilities + privilege paths |
| Install | One-liner in Termux (below) | Download the APK from GitHub Releases and install it |
| Best for | Users who live in Termux, or who want the lightest setup | Users who want the browser, the node capabilities (camera, GPS, sensors) and the privilege paths |
| Needs | Termux from F-Droid | Android 10+ |

If you are unsure, start with the Termux install: it is the fastest
way to a working gateway. You can add the app later; both can exist on
the same phone (they keep separate Ubuntu environments).

## Method 1 - Termux install (main)

### Prerequisites

1. **Termux from F-Droid, NOT the Play Store.** The Play Store
   version is outdated and cannot run the packages this needs.
   Install from https://f-droid.org/packages/com.termux/ (or the
   F-Droid app). If you already have the Play Store Termux, uninstall
   it first - the two cannot coexist.
2. **Storage permission** (only if the gateway needs `/sdcard`):

```bash
termux-setup-storage
```

3. **Battery optimisation off for Termux**: Android Settings > Apps >
   Termux > Battery > **Unrestricted**. Otherwise Android kills
   Termux in the background and the gateway dies with it.
4. About 500 MB free storage (Ubuntu rootfs + Node.js + OpenClaw).

### Step 1 - Run the installer

Replace `YOUR-GITHUB-USER` with the fork owner's GitHub username
(the repo is published under that account; see the README for the
current value).

One-liner:

```bash
REPO_URL=https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro \
  curl -fsSL https://raw.githubusercontent.com/YOUR-GITHUB-USER/openclaw-termux-pro/main/install-termux.sh | bash
```

Or the git-clone alternative:

```bash
pkg update -y && pkg install -y git
git clone https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
cd openclaw-termux-pro
bash install-termux.sh
```

The installer installs `nodejs-lts`, `git` and `proot-distro`,
clones the fork repo (or reuses the checkout you already have), and
installs the `openclawx` command from the local checkout. It never
installs from npm: `npm install -g openclaw-termux` would install
UPSTREAM, not this fork.

If you run the installer with the placeholder URL still in place, it
stops and tells you to set your repo URL first. That is deliberate:
the placeholder repo does not exist.

### Step 2 - Setup

```bash
openclawx setup
```

This installs proot-distro, Ubuntu, Node.js 22 and OpenClaw, installs
the Bionic bypass (fixes an Android crash in Node.js), and sets up a
Termux wake-lock. It downloads roughly 500 MB and takes several
minutes on first run. Do not close Termux while it runs.

### Step 3 - Onboarding

```bash
openclawx onboard
```

Answer the prompts: pick **Loopback (127.0.0.1)** for the binding,
and add at least one AI provider API key (Anthropic, OpenAI, Google
Gemini, OpenRouter, DeepSeek, xAI, MiniMax, NVIDIA NIM - whichever
you use). You can also run Ollama on another machine and point the
gateway at it; see the Ollama section in the README.

### Step 4 - Start the gateway

```bash
openclawx start
```

Wait for the spinner to finish. The gateway listens on
http://127.0.0.1:18789 by default (or the port you set as
`gateway.port`).

### Step 5 - Verify

```bash
openclawx status
```

Open the dashboard in your phone browser at the token URL printed by
the gateway (it looks like
`http://localhost:18789/#token=<redacted>...`). You should see the
OpenClaw control UI. Try `/status` in the chat box.

### Everyday commands

```bash
openclawx status    # is everything installed and running?
openclawx start     # start the gateway
openclawx shell     # open an Ubuntu shell (OpenClaw ready)
openclawx onboard   # re-run onboarding (add/change API keys)
openclawx doctor    # OpenClaw self-check
openclawx gateway --verbose   # gateway with verbose logs
```

Any other command passes straight through to `openclaw` inside
proot, so the OpenClaw docs (docs.openclaw.ai) apply directly.

## Method 2 - Android app install (extra)

1. On your phone, open the fork repo's **Releases** page:
   `https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/releases`
2. Download the APK for your phone. Most modern phones want
   `OpenClaw-Termux-Pro-v1.0.0-arm64-v8a.apk`. Unsure? Take the
   `-universal.apk` (larger, works everywhere).
3. Tap the downloaded file to install. Your phone will ask you to
   allow installs from the browser; allow it for this install.
4. Open **OpenClaw-Termux Pro** and tap **Begin Setup**. The wizard
   downloads Ubuntu + Node.js + OpenClaw (~500 MB).
5. After setup, optionally install Go, Homebrew or OpenSSH from the
   package cards.
6. Run **Onboarding** from the dashboard to add API keys.
7. Tap **Start Gateway** on the dashboard.

Releases are published when the maintainer pushes a version tag
(`v1.0.0`); the Actions workflow builds the APKs and attaches them to
the Release. The in-app update checker (Settings > Check for Updates)
points at the fork repo's releases, not upstream's.

To update: install the new APK over the old one. Do NOT uninstall
first - uninstalling deletes the Ubuntu environment and all your
config.

## First-run setup (app)

1. **Begin Setup** - downloads and installs everything. Keep the app
   open; a notification shows progress.
2. **Battery optimisation** - the app asks you to exempt it. Say yes,
   or Android will kill the gateway in the background.
3. **Onboarding** - add API keys and pick the Loopback binding.
4. **Start Gateway** - the dashboard card shows the status and the
   tokenised dashboard URL with a copy button.
5. **Node** (optional) - turn on the node from the dashboard or
   Settings to let the gateway use your phone's camera, GPS, sensors
   and screen. Grant the Android permissions when asked, and wait for
   the badge to read **paired**.

## The gateway

The gateway is the OpenClaw AI server running inside Ubuntu on your
phone. Everything else - the app, the dashboard, the node - talks to
it.

- **Dashboard**: the web UI at the token URL. The app embeds it
  (Web Dashboard card); Termux users open it in a browser.
- **Port**: 18789 by default. Change it with
  `openclawx config set gateway.port 19000` (Termux) or by editing
  `gateway.port` in openclaw.json, then restart the gateway. The app
  follows the configured port everywhere.
- **Logs**: the app's Logs screen shows gateway output with search.
  Token fragments are redacted from stored logs.
- **Restart**: stop and start from the dashboard (app) or
  `openclawx start` (Termux). The gateway auto-restarts up to 5 times
  if it crashes.
- **Config file**: `/root/.openclaw/openclaw.json` inside the Ubuntu
  environment. The app edits it for you (Providers screen, node
  policy); Termux users can edit it from `openclawx shell`.

## Browser control

Dashboard > **Browser**. A full browser with an agent that can browse
for you.

- **Browse**: type a URL or a search in the address bar. The shield
  icon shows the domain safety verdict (safe / warn / blocked).
- **Tabs**: up to 20 tabs, with history. Tabs survive app restarts.
- **Saved logins**: tap the key icon to save the login for the
  current page (stored encrypted in the Android Keystore) or fill a
  saved one. Filling only happens on an exact domain match, and never
  on payment/checkout pages. Card numbers are never saved.
- **Agent**: tap the agent panel, type a goal ("go to example.com and
  find the contact page"), tap Run. The agent works in steps
  (navigate, click, type, submit, wait, screenshot, extract, fill).
  Consequential steps ask for your approval first - approve or reject
  in the card that appears. Approvals expire after 120 seconds.
- **No auto-payments**: the agent refuses any payment, buy or
  checkout step outright. It will never spend money.
- **Screenshots**: the agent can capture the page as an image. This
  uses a native capture channel that has not been verified on a
  device yet; if capture fails, the agent falls back to a text
  snapshot of the page and tells you so.
- **Downloads**: files download into the app's private folder, capped
  at 100 MB.

From the gateway side, the same browser answers the `canvas.navigate`,
`canvas.eval` and `canvas.snapshot` node commands. Open the browser
screen once first, so the engine is running.

## Memory, goals, jobs, tasks, workspace, voice

All six live on the dashboard under **Browser and Personal**. All data
stays on your phone; nothing is uploaded.

### Memory

Dashboard > **Memory**. Notes the assistant can recall later.

- Add a memory with a category: fact, preference, note, other.
- Search across all memories.
- Export to JSON (copy it, or share it with the share sheet) and
  import it back. Wipe all memories from the menu if you want a clean
  slate.

### Goals

Dashboard > **Goals**. Things you are working toward.

- Create a goal with a target and a deadline, track progress 0-100,
  add milestones.
- Status: active, paused, done. Pause a goal instead of deleting it
  when life gets in the way.

### Scheduled jobs

Dashboard > **Scheduled jobs**. Things that should happen later,
without you.

- One-off jobs (run once at a time) and periodic jobs (repeat every
  N minutes, minimum 15 minutes - Android enforces this).
- Three kinds: **notification** (shows a message), **gateway
  command** (asks the gateway to run a command), **workflow note**
  (appends to the job log).
- Honest limit: gateway-command jobs queue the command and notify
  you; they do not execute against the live gateway yet. The gateway
  cannot be reached from the background job runner in this version.
- Android may delay jobs when the phone is idle (Doze mode) or kill
  them if battery optimisation is on for the app. Exempt the app to
  keep jobs reliable.

### Long tasks

Dashboard > **Long tasks**. Multi-step work that survives restarts.

- A task is a list of steps: shell commands, HTTP calls, waits,
  notifications, notes.
- Run a task and watch each step complete. If the app closes
  mid-task, the task pauses and you can resume it from the last
  finished step.
- Tasks run while the app is open; they do not continue in the
  background.

### Workspace

Dashboard > **Workspace**. Markdown notes and documents.

- Templates: note, plan, checklist, blank.
- Docs are files on your phone. Export opens the system share sheet
  so you can send a doc anywhere.

### Voice

Dashboard > **Voice**. Talk to the assistant, and hear it talk back.

- Tap **Listen** and speak (English or Bangla). The first tap asks
  for microphone permission.
- Tap **Speak** to hear text read aloud. Rate and pitch sliders
  adjust the voice.
- The globe icon switches the UI language between English and Bangla.
- Bangla speech recognition needs a Bangla voice pack on your phone;
  without it, recognition falls back to the device default.

## Privilege paths

Settings > **Privilege and access**. These give the agent more power
over your own phone. Every path is **opt-in, default-off, and
reversible**: nothing here turns itself on, and you can turn any of
them off again from the same screen.

What each path exposes, in plain language:

| Path | What it exposes | How to enable | How to disable |
|------|-----------------|---------------|----------------|
| **Shizuku** | Lets the agent run shell commands as the Android shell user (uid 2000) - more powerful than a normal app, less than root. No root needed. | Install the Shizuku app, start its server over wireless debugging, grant this app permission inside Shizuku. The privilege screen walks you through it. | Stop the Shizuku server, or revoke the permission in the Shizuku app. |
| **Root** | Lets the agent run commands as root (full control of the phone). Only works if YOU rooted the phone yourself. | Root the phone yourself (see `docs/ROOTING-ONEPLUS-10R.md`), then grant root when Magisk asks. | Unroot, or revoke in Magisk. The app never roots the phone itself. |
| **ADB** | Shows whether USB/wireless debugging is on, and how to pair. The app never runs commands over ADB itself. | Turn on wireless debugging in Developer options. | Turn debugging off. |
| **Accessibility automation** | Lets the agent tap, swipe and type on your screen for you. | Enable the service in Android Settings > Accessibility, then turn on the in-app toggle. Every action still asks your approval first. | Turn off the in-app toggle, or disable the service in Settings. |
| **Notification listener** | Lets the app read your notifications and act on rules you define (log them, save a note, trigger a workflow). | Enable notification access in Settings when the app asks. | Turn off notification access for the app. |
| **All-files access** | Lets the agent read/write/delete files in folders you approve. | Grant all-files access in Settings, then approve a folder on the privilege screen. | Revoke all-files access, or remove the folder approval. |
| **App control** | Lets the agent list, launch and uninstall apps (with your approval each time; system apps and this app itself are protected). | Turn on the toggle on the privilege screen. | Turn it off. |
| **Clipboard** | Lets the agent read and write the clipboard while the app is in the foreground. | Turn on the toggle. | Turn it off. |
| **Share intake** | Lets other apps share text/links into the agent's queue. | Share something into OpenClaw-Termux Pro from any app. | Nothing to disable; the queue is local and you can clear it. |

Safety rules that always apply, on every path:

- Dangerous commands are **blocked outright**, even with approval:
  wiping the filesystem, formatting disks, writing to raw devices,
  piping downloads into a shell, and similar.
- Caution-rated commands need your explicit approval. If no approval
  screen is available, the answer is no.
- When both Shizuku and root are available, Shizuku is used first
  (least privilege).
- Storage deletes refuse symlinks, refuse to leave the approved
  folder, and refuse system folders.

## Troubleshooting

### Termux

- **"command not found: openclawx"** - the install did not finish.
  Re-run the installer. Check `npm install -g` printed no errors.
- **"Setup not complete. Run: openclawx setup"** - run
  `openclawx setup` first.
- **Gateway starts but the dashboard never loads** - check
  `openclawx status`, then `openclawx start` again and watch for
  errors. A port conflict (something else on 18789) shows up in the
  logs; change `gateway.port` if needed.
- **"os.networkInterfaces" error** - the Bionic bypass is missing.
  Re-run `openclawx setup`.
- **Termux is killed in the background** - set Termux battery to
  **Unrestricted** (Android Settings > Apps > Termux > Battery), and
  keep Termux in the recent-apps list. Some phones (Xiaomi, Huawei,
  Samsung with aggressive power saving) need extra steps in their own
  battery settings.
- **"Permission denied" writing to /sdcard** - run
  `termux-setup-storage` and grant the permission.
- **proot/Ubuntu setup fails** - check free storage (500 MB+), check
  the network, then re-run `openclawx setup`. If it keeps failing,
  try `proot-distro install ubuntu` by hand to see the raw error.
- **Installer refuses with "Set your fork repo URL first"** - you
  ran it with the placeholder URL. Set `REPO_URL` to the real fork
  repo (see Method 1, Step 1).

### App

- **Setup fails with CANNOT LINK EXECUTABLE** - the APK was built
  without the proot binaries. Download the APK from GitHub Releases
  (CI fetches the binaries) or, if you built it yourself, run
  `bash scripts/fetch-proot-binaries.sh` and rebuild.
- **Gateway will not start** - check the Logs screen. Common causes:
  setup incomplete (re-run setup from Settings), port in use (change
  `gateway.port`), storage full.
- **Gateway dies after a few minutes** - battery optimisation. Exempt
  the app (Settings > Battery Optimization in the app, or Android
  Settings > Apps > OpenClaw-Termux Pro > Battery > Unrestricted).
- **Node will not pair** - make sure the gateway is running, the node
  is enabled, and you are on localhost (remote gateways need the
  host/port/token filled in). Check the node logs on the Node screen.
- **Dashboard asks for a token** - the app normally captures the token
  automatically. If it did not, copy the token URL from the dashboard
  card, or re-run onboarding.
- **Update check says "not configured"** - the fork repo URL is still
  the placeholder. The maintainer needs to replace `YOUR-GITHUB-USER`
  in `constants.dart` (see `docs/BUILD-GUIDE.md`).
- **Browser screenshots fail** - the native capture channel is
  unverified; the agent falls back to a text snapshot. This is
  expected until a device pass confirms capture works.
- **Scheduled jobs run late or not at all** - Android Doze and
  battery optimisation delay WorkManager jobs. Exempt the app, and
  remember periodic jobs have a 15-minute minimum.
- **Voice listen does nothing** - grant microphone permission, and
  check your phone has the speech locale installed (Bangla needs a
  Bangla voice pack).

## FAQ

**Is this the same as upstream openclaw-termux?**
No. This is a fork: same upstream foundation (kept, with
attribution), plus browser control, Muse-like personal systems,
privilege paths, security fixes, and its own release line. It
installs as a separate app (`com.openclawtermuxpro.app`) and can
coexist with upstream on one phone.

**Do I need root?**
No. Everything core works without root. Root is one optional
privilege path among several; Shizuku covers most of the same ground
without rooting.

**Does it work offline?**
The gateway, the terminal and all on-device features work offline.
AI answers need the internet (unless you use a local Ollama model),
because the provider APIs are remote.

**Where do my API keys go?**
Into openclaw.json inside the app's private directory (app) or the
Ubuntu home (Termux). They are sent only to the provider you
configured, as part of gateway requests. Snapshots no longer contain
them.

**Can the agent spend money?**
No. The browser agent refuses payment/buy/checkout steps outright,
and the credential vault never stores card numbers.

**Can I use the app and Termux at the same time?**
Yes, but they are separate environments: separate Ubuntu installs,
separate gateways, separate configs. Do not run both gateways on the
same port; change one port if you run both.


---

# Part 2 - বাংলা (Bangla)

## কোন ইনস্টল পদ্ধতি বেছে নেবেন?

OpenClaw-Termux Pro চালানোর দুটি উপায় আছে। দুটিতেই একই OpenClaw
গেটওয়ে চলে; পার্থক্য শুধু চারপাশের জিনিসপত্রে।

| | Termux ইনস্টল (প্রধান পদ্ধতি) | Android অ্যাপ (অতিরিক্ত পদ্ধতি) |
|---|---|---|
| যা পাবেন | Termux-এ `openclawx` কমান্ড; গেটওয়ে চলে proot-এর ভেতরে Ubuntu-তে | সম্পূর্ণ Flutter অ্যাপ: গেটওয়ে + টার্মিনাল + ড্যাশবোর্ড + ব্রাউজার + নোড সুবিধা (ক্যামেরা, GPS, সেন্সর) + প্রিভিলেজ পথ |
| ইনস্টল | Termux-এ এক লাইনের কমান্ড (নিচে দেখুন) | GitHub Releases থেকে APK ডাউনলোড করে ইনস্টল |
| যাদের জন্য ভালো | যারা Termux ব্যবহার করেন, বা সবচেয়ে হালকা সেটআপ চান | যারা ব্রাউজার, নোড সুবিধা আর প্রিভিলেজ পথ চান |
| দরকার | F-Droid থেকে Termux | Android 10 বা তার বেশি |

নিশ্চিত না হলে Termux ইনস্টল দিয়ে শুরু করুন: এটাই সবচেয়ে দ্রুত
চালু গেটওয়ে পাওয়ার উপায়। পরে অ্যাপটাও যোগ করতে পারবেন; একই ফোনে
দুটোই থাকতে পারে (দুটোর আলাদা Ubuntu পরিবেশ থাকে)।

## পদ্ধতি ১ - Termux ইনস্টল (প্রধান)

### আগে যা লাগবে

1. **F-Droid থেকে Termux, Play Store থেকে নয়।** Play Store-এর
   সংস্করণ পুরনো এবং এতে দরকারি প্যাকেজ চলে না। ইনস্টল করুন
   https://f-droid.org/packages/com.termux/ থেকে (অথবা F-Droid
   অ্যাপ দিয়ে)। Play Store-এর Termux আগে থেকে থাকলে প্রথমে সেটা
   আনইনস্টল করুন - দুটো একসাথে থাকতে পারে না।
2. **স্টোরেজ অনুমতি** (শুধু গেটওয়ের `/sdcard` দরকার হলে):

```bash
termux-setup-storage
```

3. **Termux-এর ব্যাটারি অপটিমাইজেশন বন্ধ করুন**: Android Settings >
   Apps > Termux > Battery > **Unrestricted**। তা না হলে Android
   ব্যাকগ্রাউন্ডে Termux বন্ধ করে দেবে আর গেটওয়েও বন্ধ হয়ে যাবে।
4. প্রায় ৫০০ MB ফাঁকা জায়গা (Ubuntu rootfs + Node.js + OpenClaw)।

### ধাপ ১ - ইনস্টলার চালান

`YOUR-GITHUB-USER`-এর জায়গায় ফর্ক মালিকের GitHub ইউজারনেম বসান
(রেপো সেই অ্যাকাউন্টের অধীনে প্রকাশিত; বর্তমান মান README-তে দেখুন)।

এক লাইনের কমান্ড:

```bash
REPO_URL=https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro \
  curl -fsSL https://raw.githubusercontent.com/YOUR-GITHUB-USER/openclaw-termux-pro/main/install-termux.sh | bash
```

অথবা git-clone পদ্ধতি:

```bash
pkg update -y && pkg install -y git
git clone https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
cd openclaw-termux-pro
bash install-termux.sh
```

ইনস্টলার `nodejs-lts`, `git` আর `proot-distro` ইনস্টল করে, ফর্ক
রেপো ক্লোন করে (অথবা আগের চেকআউট ব্যবহার করে), আর স্থানীয়
চেকআউট থেকে `openclawx` কমান্ড ইনস্টল করে। এটি কখনো npm থেকে
ইনস্টল করে না: `npm install -g openclaw-termux` চালালে আপস্ট্রিম
ইনস্টল হবে, এই ফর্ক নয়।

প্লেসহোল্ডার URL দিয়ে চালালে ইনস্টলার থেমে যাবে এবং প্রথমে রেপো
URL সেট করতে বলবে। এটা ইচ্ছাকৃত: প্লেসহোল্ডার রেপোর অস্তিত্ব নেই।

### ধাপ ২ - সেটআপ

```bash
openclawx setup
```

এটি proot-distro, Ubuntu, Node.js 22 আর OpenClaw ইনস্টল করে, Bionic
বাইপাস বসায় (Android-এ Node.js-এর একটি ক্র্যাশ ঠিক করে), আর Termux
ওয়েক-লক সেট করে। প্রথমবার প্রায় ৫০০ MB ডাউনলোড হয় এবং কয়েক মিনিট
লাগে। চলার সময় Termux বন্ধ করবেন না।

### ধাপ ৩ - অনবোর্ডিং

```bash
openclawx onboard
```

প্রশ্নগুলোর উত্তর দিন: বাইন্ডিং হিসেবে **Loopback (127.0.0.1)**
বেছে নিন, আর অন্তত একটি AI প্রোভাইডারের API কি যোগ করুন
(Anthropic, OpenAI, Google Gemini, OpenRouter, DeepSeek, xAI,
MiniMax, NVIDIA NIM - যেটা ব্যবহার করেন)। অন্য মেশিনে Ollama
চালিয়ে গেটওয়ে সেদিকে নির্দেশ করাও যায়; README-তে Ollama অংশ
দেখুন।

### ধাপ ৪ - গেটওয়ে চালু করুন

```bash
openclawx start
```

স্পিনার শেষ হওয়া পর্যন্ত অপেক্ষা করুন। গেটওয়ে সাধারণত
http://127.0.0.1:18789 -এ শোনে (অথবা `gateway.port`-এ যে পোর্ট
সেট করেছেন)।

### ধাপ ৫ - যাচাই করুন

```bash
openclawx status
```

ফোনের ব্রাউজারে গেটওয়ের দেওয়া টোকেন URL খুলুন (দেখতে এরকম:
`http://localhost:18789/#token=<redacted>...`)। OpenClaw কন্ট্রোল UI
দেখা উচিত। চ্যাট বক্সে `/status` লিখে পরীক্ষা করুন।

### প্রতিদিনের কমান্ড

```bash
openclawx status    # সব ইনস্টল আছে ও চলছে কি না?
openclawx start     # গেটওয়ে চালু করুন
openclawx shell     # Ubuntu শেল খুলুন (OpenClaw প্রস্তুত)
openclawx onboard   # অনবোর্ডিং আবার চালান (API কি যোগ/বদল)
openclawx doctor    # OpenClaw নিজে পরীক্ষা
openclawx gateway --verbose   # বিস্তারিত লগসহ গেটওয়ে
```

অন্য যেকোনো কমান্ড সরাসরি proot-এর ভেতরে `openclaw`-এর কাছে যায়,
তাই OpenClaw ডকস (docs.openclaw.ai) সরাসরি প্রযোজ্য।

## পদ্ধতি ২ - Android অ্যাপ ইনস্টল (অতিরিক্ত)

1. ফোনে ফর্ক রেপোর **Releases** পাতা খুলুন:
   `https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro/releases`
2. আপনার ফোনের জন্য APK ডাউনলোড করুন। বেশিরভাগ নতুন ফোনের জন্য
   `OpenClaw-Termux-Pro-v1.0.0-arm64-v8a.apk`। নিশ্চিত না হলে
   `-universal.apk` নিন (বড়, সব জায়গায় চলে)।
3. ডাউনলোড করা ফাইলে ট্যাপ করে ইনস্টল করুন। ফোন ব্রাউজার থেকে
   ইনস্টলের অনুমতি চাইবে; এই ইনস্টলের জন্য অনুমতি দিন।
4. **OpenClaw-Termux Pro** খুলুন আর **Begin Setup** ট্যাপ করুন।
   উইজার্ড Ubuntu + Node.js + OpenClaw ডাউনলোড করবে (~৫০০ MB)।
5. সেটআপের পর চাইলে প্যাকেজ কার্ড থেকে Go, Homebrew বা OpenSSH
   ইনস্টল করুন।
6. ড্যাশবোর্ড থেকে **Onboarding** চালিয়ে API কি যোগ করুন।
7. ড্যাশবোর্ডে **Start Gateway** ট্যাপ করুন।

মেইনটেইনার ভার্সন ট্যাগ (`v1.0.0`) পুশ করলে রিলিজ প্রকাশিত হয়;
Actions ওয়ার্কফ্লো APK বানিয়ে Release-এ যুক্ত করে। অ্যাপের ভেতরের
আপডেট পরীক্ষা (Settings > Check for Updates) ফর্ক রেপোর রিলিজের
দিকেই নির্দেশ করে, আপস্ট্রিমের দিকে নয়।

আপডেট করতে: নতুন APK পুরনোটার ওপরে ইনস্টল করুন। আগে আনইনস্টল
করবেন না - আনইনস্টল করলে Ubuntu পরিবেশ আর সব সেটিং মুছে যাবে।

## প্রথমবারের সেটআপ (অ্যাপ)

1. **Begin Setup** - সবকিছু ডাউনলোড ও ইনস্টল হয়। অ্যাপ খোলা
   রাখুন; নোটিফিকেশনে অগ্রগতি দেখা যায়।
2. **ব্যাটারি অপটিমাইজেশন** - অ্যাপ ছাড় দেওয়ার অনুমতি চাইবে। হ্যাঁ
   বলুন, না হলে Android ব্যাকগ্রাউন্ডে গেটওয়ে বন্ধ করে দেবে।
3. **Onboarding** - API কি যোগ করুন আর Loopback বাইন্ডিং বেছে নিন।
4. **Start Gateway** - ড্যাশবোর্ড কার্ডে অবস্থা আর টোকেনসহ
   ড্যাশবোর্ড URL দেখা যাবে, কপি বোতামসহ।
5. **Node** (ঐচ্ছিক) - ড্যাশবোর্ড বা Settings থেকে নোড চালু করলে
   গেটওয়ে আপনার ফোনের ক্যামেরা, GPS, সেন্সর আর স্ক্রিন ব্যবহার করতে
   পারবে। চাইলে Android অনুমতিগুলো দিন, আর ব্যাজে **paired** লেখা
   দেখা পর্যন্ত অপেক্ষা করুন।

## গেটওয়ে

গেটওয়ে হলো আপনার ফোনে Ubuntu-র ভেতরে চলা OpenClaw AI সার্ভার।
বাকি সবকিছু - অ্যাপ, ড্যাশবোর্ড, নোড - এর সাথেই কথা বলে।

- **ড্যাশবোর্ড**: টোকেন URL-এর ওয়েব UI। অ্যাপে এটা ভেতরেই আছে
  (Web Dashboard কার্ড); Termux ব্যবহারকারীরা ব্রাউজারে খুলবেন।
- **পোর্ট**: সাধারণত 18789। বদলাতে
  `openclawx config set gateway.port 19000` চালান (Termux) অথবা
  openclaw.json-এ `gateway.port` সম্পাদনা করুন, তারপর গেটওয়ে
  রিস্টার্ট করুন। অ্যাপ সব জায়গায় সেট করা পোর্ট মেনে চলে।
- **লগ**: অ্যাপের Logs স্ক্রিনে গেটওয়ে আউটপুট দেখা যায়, সার্চসহ।
  সংরক্ষিত লগে টোকেন অংশ ঢেকে দেওয়া হয়।
- **রিস্টার্ট**: ড্যাশবোর্ড থেকে থামিয়ে চালু করুন (অ্যাপ) অথবা
  `openclawx start` (Termux)। ক্র্যাশ হলে গেটওয়ে নিজে ৫ বার পর্যন্ত
  আবার চালু হওয়ার চেষ্টা করে।
- **কনফিগ ফাইল**: Ubuntu পরিবেশের ভেতরে
  `/root/.openclaw/openclaw.json`। অ্যাপ আপনার হয়ে এটা সম্পাদনা করে
  (Providers স্ক্রিন, নোড নীতি); Termux ব্যবহারকারীরা
  `openclawx shell` থেকে সম্পাদনা করতে পারেন।

## ব্রাউজার নিয়ন্ত্রণ

ড্যাশবোর্ড > **Browser**। একটি সম্পূর্ণ ব্রাউজার, সাথে এমন এজেন্ট যে
আপনার হয়ে ব্রাউজ করতে পারে।

- **ব্রাউজ**: অ্যাড্রেস বারে URL বা সার্চ লিখুন। ঢালের আইকন ডোমেইন
  নিরাপত্তা রায় দেখায় (safe / warn / blocked)।
- **ট্যাব**: সর্বোচ্চ ২০টি ট্যাব, ইতিহাসসহ। অ্যাপ বন্ধ করে খুললেও
  ট্যাব থাকে।
- **সংরক্ষিত লগইন**: কি আইকনে ট্যাপ করে বর্তমান পাতার লগইন সংরক্ষণ
  করুন (Android Keystore-এ এনক্রিপ্ট করা থাকে) অথবা সংরক্ষিত লগইন
  পূরণ করুন। পূরণ শুধু হুবহু ডোমেইন মিললেই হয়, আর পেমেন্ট/চেকআউট
  পাতায় কখনো হয় না। কার্ড নম্বর কখনো সংরক্ষণ করা হয় না।
- **এজেন্ট**: এজেন্ট প্যানেলে ট্যাপ করুন, লক্ষ্য লিখুন ("example.com
  এ গিয়ে কন্ট্যাক্ট পাতা খুঁজুন"), Run ট্যাপ করুন। এজেন্ট ধাপে ধাপে
  কাজ করে (navigate, click, type, submit, wait, screenshot, extract,
  fill)। গুরুত্বপূর্ণ ধাপে প্রথমে আপনার অনুমতি চাওয়া হয় - আসা
  কার্ডে অনুমোদন বা প্রত্যাখ্যান করুন। অনুমতি ১২০ সেকেন্ড পর মেয়াদ
  শেষ হয়।
- **স্বয়ংক্রিয় পেমেন্ট নেই**: এজেন্ট কোনো পেমেন্ট, কেনা বা
  চেকআউট ধাপ সরাসরি প্রত্যাখ্যান করে। এটি কখনো টাকা খরচ করবে না।
- **স্ক্রিনশট**: এজেন্ট পাতার ছবি তুলতে পারে। এটি একটি নেটিভ
  ক্যাপচার চ্যানেল ব্যবহার করে যা এখনো ডিভাইসে যাচাই হয়নি; ক্যাপচার
  ব্যর্থ হলে এজেন্ট পাতার টেক্সট স্ন্যাপশট নেয় এবং আপনাকে জানায়।
- **ডাউনলোড**: ফাইল অ্যাপের ব্যক্তিগত ফোল্ডারে ডাউনলোড হয়,
  সর্বোচ্চ ১০০ MB।

গেটওয়ের দিক থেকে, একই ব্রাউজার `canvas.navigate`, `canvas.eval` আর
`canvas.snapshot` নোড কমান্ডের উত্তর দেয়। প্রথমে একবার ব্রাউজার
স্ক্রিন খুলুন, যাতে ইঞ্জিন চালু থাকে।

## মেমোরি, লক্ষ্য, নির্ধারিত কাজ, দীর্ঘ কাজ, ওয়ার্কস্পেস, ভয়েস

ছয়টিই ড্যাশবোর্ডে **Browser and Personal**-এর নিচে আছে। সব ডেটা
আপনার ফোনেই থাকে; কিছুই আপলোড হয় না।

### মেমোরি

ড্যাশবোর্ড > **Memory**। পরে মনে রাখার মতো নোট।

- বিভাগসহ মেমোরি যোগ করুন: fact, preference, note, other।
- সব মেমোরিতে সার্চ করুন।
- JSON-এ এক্সপোর্ট করুন (কপি করুন, বা শেয়ার শিট দিয়ে শেয়ার
  করুন) আর আবার ইমপোর্ট করুন। মেনু থেকে সব মেমোরি মুছে ফেলা যায়।

### লক্ষ্য

ড্যাশবোর্ড > **Goals**। যেসব লক্ষ্যে কাজ করছেন।

- লক্ষ্য তৈরি করুন, লক্ষ্য ও সময়সীমা দিন, অগ্রগতি ০-১০০ ট্র্যাক
  করুন, মাইলস্টোন যোগ করুন।
- অবস্থা: active, paused, done। মুছে ফেলার বদলে লক্ষ্য pause করুন।

### নির্ধারিত কাজ

ড্যাশবোর্ড > **Scheduled jobs**। পরে নিজে থেকে হওয়ার মতো কাজ।

- একবারের কাজ (একটি সময়ে চলে) আর পর্যায়ক্রমিক কাজ (প্রতি N
  মিনিটে পুনরাবৃত্তি, সর্বনিম্ন ১৫ মিনিট - Android এটা বাধ্য করে)।
- তিন ধরনের: **notification** (বার্তা দেখায়), **gateway command**
  (গেটওয়েকে কমান্ড চালাতে বলে), **workflow note** (জব লগে যোগ
  করে)।
- সৎ সীমা: gateway-command জব কমান্ড সারিতে রেখে আপনাকে জানায়;
  এটি এখনো লাইভ গেটওয়ের বিরুদ্ধে চলে না। ব্যাকগ্রাউন্ড জব রানার
  থেকে এই সংস্করণে গেটওয়ের কাছে পৌঁছানো যায় না।
- ফোন অলস থাকলে (Doze মোড) Android জব দেরি করাতে পারে, বা ব্যাটারি
  অপটিমাইজেশন চালু থাকলে বন্ধ করে দিতে পারে। অ্যাপকে ছাড় দিন।

### দীর্ঘ কাজ

ড্যাশবোর্ড > **Long tasks**। একাধিক ধাপের কাজ যা রিস্টার্টের পরও
থাকে।

- একটি কাজ হলো ধাপের তালিকা: শেল কমান্ড, HTTP কল, অপেক্ষা,
  নোটিফিকেশন, নোট।
- কাজ চালান আর প্রতিটি ধাপ সম্পূর্ণ হতে দেখুন। মাঝখানে অ্যাপ বন্ধ
  হলে কাজ থেমে যায় আর শেষ সম্পূর্ণ ধাপ থেকে আবার শুরু করা যায়।
- কাজ অ্যাপ খোলা থাকতে চলে; ব্যাকগ্রাউন্ডে চলে না।

### ওয়ার্কস্পেস

ড্যাশবোর্ড > **Workspace**। Markdown নোট আর ডকুমেন্ট।

- টেমপ্লেট: note, plan, checklist, blank।
- ডক ফোনে ফাইল হিসেবে থাকে। এক্সপোর্ট করলে সিস্টেম শেয়ার শিট খোলে,
  যাতে ডক যেকোনো জায়গায় পাঠাতে পারেন।

### ভয়েস

ড্যাশবোর্ড > **Voice**। সহকারীর সাথে কথা বলুন, আর তার কথা শুনুন।

- **Listen** ট্যাপ করে কথা বলুন (ইংরেজি বা বাংলা)। প্রথম ট্যাপে
  মাইক্রোফোন অনুমতি চাওয়া হয়।
- **Speak** ট্যাপ করে লেখা শুনুন। গতি আর স্বর স্লাইডার দিয়ে বদলান।
- গ্লোব আইকন UI ভাষা ইংরেজি আর বাংলার মধ্যে বদলায়।
- বাংলা বক্তৃতা শনাক্তকরণের জন্য ফোনে বাংলা ভয়েস প্যাক দরকার; না
  থাকলে ডিভাইসের ডিফল্ট ব্যবহৃত হয়।

## প্রিভিলেজ পথ

Settings > **Privilege and access**। এগুলো এজেন্টকে আপনার নিজের
ফোনের ওপর আরও ক্ষমতা দেয়। প্রতিটি পথ **ঐচ্ছিক, ডিফল্টে বন্ধ, আর
বাতিলযোগ্য**: এখানে কিছুই নিজে থেকে চালু হয় না, আর একই স্ক্রিন
থেকে যেকোনোটি আবার বন্ধ করা যায়।

প্রতিটি পথ সাধারণ ভাষায় কী উন্মুক্ত করে:

| পথ | যা উন্মুক্ত করে | চালু করার উপায় | বন্ধ করার উপায় |
|------|-----------------|---------------|----------------|
| **Shizuku** | এজেন্টকে Android শেল ব্যবহারকারী (uid 2000) হিসেবে শেল কমান্ড চালাতে দেয় - সাধারণ অ্যাপের চেয়ে শক্তিশালী, রুটের চেয়ে কম। রুট দরকার নেই। | Shizuku অ্যাপ ইনস্টল করুন, ওয়্যারলেস ডিবাগিং দিয়ে সার্ভার চালু করুন, Shizuku-র ভেতরে এই অ্যাপকে অনুমতি দিন। প্রিভিলেজ স্ক্রিন ধাপে ধাপে দেখিয়ে দেয়। | Shizuku সার্ভার বন্ধ করুন, অথবা Shizuku অ্যাপে অনুমতি বাতিল করুন। |
| **Root** | এজেন্টকে রুট হিসেবে কমান্ড চালাতে দেয় (ফোনের সম্পূর্ণ নিয়ন্ত্রণ)। শুধু তখনই কাজ করে যদি আপনি নিজে ফোন রুট করে থাকেন। | নিজে ফোন রুট করুন (`docs/ROOTING-ONEPLUS-10R.md` দেখুন), তারপর Magisk চাইলে রুট অনুমতি দিন। | আনরুট করুন, অথবা Magisk-এ বাতিল করুন। অ্যাপ নিজে কখনো ফোন রুট করে না। |
| **ADB** | USB/ওয়্যারলেস ডিবাগিং চালু আছে কি না দেখায়, আর পেয়ার করার উপায় বলে। অ্যাপ নিজে ADB দিয়ে কখনো কমান্ড চালায় না। | Developer options-এ ওয়্যারলেস ডিবাগিং চালু করুন। | ডিবাগিং বন্ধ করুন। |
| **Accessibility automation** | এজেন্টকে আপনার হয়ে স্ক্রিনে ট্যাপ, সোয়াইপ আর টাইপ করতে দেয়। | Android Settings > Accessibility-তে সার্ভিস চালু করুন, তারপর অ্যাপের ভেতরের টগল চালু করুন। প্রতিটি কাজের আগে তবুও আপনার অনুমতি লাগে। | অ্যাপের টগল বন্ধ করুন, অথবা Settings-এ সার্ভিস বন্ধ করুন। |
| **Notification listener** | অ্যাপকে আপনার নোটিফিকেশন পড়তে আর আপনার ঠিক করা নিয়মে কাজ করতে দেয় (লগ করা, নোট সংরক্ষণ, ওয়ার্কফ্লো চালানো)। | অ্যাপ চাইলে নোটিফিকেশন অ্যাক্সেস দিন। | অ্যাপের নোটিফিকেশন অ্যাক্সেস বন্ধ করুন। |
| **All-files access** | এজেন্টকে আপনার অনুমোদিত ফোল্ডারে ফাইল পড়া/লেখা/মোছা করতে দেয়। | Settings-এ all-files access দিন, তারপর প্রিভিলেজ স্ক্রিনে ফোল্ডার অনুমোদন করুন। | All-files access বাতিল করুন, অথবা ফোল্ডার অনুমোদন সরান। |
| **App control** | এজেন্টকে অ্যাপ তালিকা দেখা, চালানো আর আনইনস্টল করতে দেয় (প্রতিবার আপনার অনুমতিসহ; সিস্টেম অ্যাপ আর এই অ্যাপ নিজে সুরক্ষিত)। | প্রিভিলেজ স্ক্রিনে টগল চালু করুন। | বন্ধ করুন। |
| **Clipboard** | অ্যাপ সামনে থাকতে এজেন্টকে ক্লিপবোর্ড পড়া আর লেখা করতে দেয়। | টগল চালু করুন। | বন্ধ করুন। |
| **Share intake** | অন্য অ্যাপ থেকে টেক্সট/লিংক এজেন্টের সারিতে পাঠাতে দেয়। | যেকোনো অ্যাপ থেকে OpenClaw-Termux Pro-তে শেয়ার করুন। | বন্ধ করার কিছু নেই; সারি স্থানীয় আর আপনি খালি করতে পারেন। |

সব পথে সবসময় প্রযোজ্য নিরাপত্তা নিয়ম:

- বিপজ্জনক কমান্ড **সরাসরি ব্লক করা হয়**, অনুমতি দিলেও: ফাইলসিস্টেম
  মোছা, ডিস্ক ফরম্যাট, কাঁচা ডিভাইসে লেখা, ডাউনলোড পাইপ করে শেলে
  চালানো, আর এ ধরনের কাজ।
- সতর্কতামূলক কমান্ডে আপনার স্পষ্ট অনুমতি লাগে। অনুমতির স্ক্রিন না
  থাকলে উত্তর হলো না।
- Shizuku আর রুট দুটোই থাকলে Shizuku আগে ব্যবহৃত হয় (সর্বনিম্ন
  ক্ষমতা)।
- স্টোরেজ মোছায় সিমলিংক মানা হয় না, অনুমোদিত ফোল্ডারের বাইরে যাওয়া
  যায় না, আর সিস্টেম ফোল্ডার ছোঁয়া যায় না।

## সমস্যা সমাধান

### Termux

- **"command not found: openclawx"** - ইনস্টল শেষ হয়নি। ইনস্টলার
  আবার চালান। `npm install -g` কোনো ত্রুটি দেখিয়েছে কি না দেখুন।
- **"Setup not complete. Run: openclawx setup"** - প্রথমে
  `openclawx setup` চালান।
- **গেটওয়ে চালু হয় কিন্তু ড্যাশবোর্ড খোলে না** - `openclawx status`
  দেখুন, তারপর `openclawx start` আবার চালিয়ে ত্রুটি দেখুন। 18789
  পোর্টে অন্য কিছু চললে লগে দেখা যাবে; দরকার হলে `gateway.port`
  বদলান।
- **"os.networkInterfaces" ত্রুটি** - Bionic বাইপাস নেই। `openclawx
  setup` আবার চালান।
- **Termux ব্যাকগ্রাউন্ডে বন্ধ হয়ে যায়** - Termux ব্যাটারি
  **Unrestricted** করুন (Android Settings > Apps > Termux >
  Battery), আর Termux সাম্প্রতিক অ্যাপে রাখুন। কিছু ফোনে (Xiaomi,
  Huawei, Samsung) নিজস্ব ব্যাটারি সেটিংসেও অতিরিক্ত ধাপ লাগে।
- **/sdcard-এ লিখতে "Permission denied"** - `termux-setup-storage`
  চালান আর অনুমতি দিন।
- **proot/Ubuntu সেটআপ ব্যর্থ** - ফাঁকা জায়গা দেখুন (৫০০ MB+),
  নেটওয়ার্ক দেখুন, তারপর `openclawx setup` আবার চালান। বারবার
  ব্যর্থ হলে `proot-distro install ubuntu` হাতে চালিয়ে কাঁচা ত্রুটি
  দেখুন।
- **ইনস্টলার "Set your fork repo URL first" বলে থেমে যায়** - আপনি
  প্লেসহোল্ডার URL দিয়ে চালিয়েছেন। `REPO_URL` আসল ফর্ক রেপোতে সেট
  করুন (পদ্ধতি ১, ধাপ ১ দেখুন)।

### অ্যাপ

- **CANNOT LINK EXECUTABLE দিয়ে সেটআপ ব্যর্থ** - APK proot বাইনারি
  ছাড়া বানানো হয়েছিল। GitHub Releases থেকে APK ডাউনলোড করুন (CI
  বাইনারি আনে) অথবা নিজে বানালে
  `bash scripts/fetch-proot-binaries.sh` চালিয়ে আবার বানান।
- **গেটওয়ে চালু হয় না** - Logs স্ক্রিন দেখুন। সাধারণ কারণ: সেটআপ
  অসম্পূর্ণ (Settings থেকে সেটআপ আবার চালান), পোর্ট ব্যবহারে আছে
  (`gateway.port` বদলান), স্টোরেজ ভর্তি।
- **কয়েক মিনিট পর গেটওয়ে বন্ধ হয়ে যায়** - ব্যাটারি অপটিমাইজেশন।
  অ্যাপকে ছাড় দিন (অ্যাপে Settings > Battery Optimization, অথবা
  Android Settings > Apps > OpenClaw-Termux Pro > Battery >
  Unrestricted)।
- **নোড পেয়ার হয় না** - গেটওয়ে চলছে কি না দেখুন, নোড চালু আছে কি
  না দেখুন, আর localhost-এ আছেন কি না দেখুন (রিমোট গেটওয়েতে
  host/port/token পূরণ করতে হয়)। Node স্ক্রিনে নোড লগ দেখুন।
- **ড্যাশবোর্ড টোকেন চায়** - অ্যাপ সাধারণত টোকেন নিজে ধরে নেয়। না
  ধরলে ড্যাশবোর্ড কার্ড থেকে টোকেন URL কপি করুন, অথবা অনবোর্ডিং
  আবার চালান।
- **আপডেট পরীক্ষায় "not configured"** - ফর্ক রেপো URL এখনো
  প্লেসহোল্ডার। মেইনটেইনারকে `constants.dart`-এ `YOUR-GITHUB-USER`
  বদলাতে হবে (`docs/BUILD-GUIDE.md` দেখুন)।
- **ব্রাউজার স্ক্রিনশট ব্যর্থ** - নেটিভ ক্যাপচার চ্যানেল এখনো
  যাচাই হয়নি; এজেন্ট টেক্সট স্ন্যাপশটে ফিরে যায়। ডিভাইস যাচাই না
  হওয়া পর্যন্ত এটাই প্রত্যাশিত।
- **নির্ধারিত জব দেরিতে চলে বা চলে না** - Android Doze আর ব্যাটারি
  অপটিমাইজেশন WorkManager জব দেরি করায়। অ্যাপকে ছাড় দিন, আর মনে
  রাখুন পর্যায়ক্রমিক জবের সর্বনিম্ন ১৫ মিনিট।
- **ভয়েস শুনে কিছু হয় না** - মাইক্রোফোন অনুমতি দিন, আর ফোনে
  বক্তৃতা লোকেল ইনস্টল আছে কি না দেখুন (বাংলার জন্য বাংলা ভয়েস
  প্যাক লাগে)।

## সাধারণ প্রশ্ন

**এটা কি আপস্ট্রিম openclaw-termux-এর মতোই?**
না। এটা একটি ফর্ক: একই আপস্ট্রিম ভিত্তি (স্বীকৃতিসহ রাখা হয়েছে),
সাথে ব্রাউজার নিয়ন্ত্রণ, Muse-ধরনের ব্যক্তিগত সিস্টেম, প্রিভিলেজ
পথ, নিরাপত্তা সংশোধন, আর নিজস্ব রিলিজ লাইন। এটি আলাদা অ্যাপ হিসেবে
ইনস্টল হয় (`com.openclawtermuxpro.app`) আর একই ফোনে আপস্ট্রিমের
পাশে থাকতে পারে।

**রুট দরকার কি?**
না। মূল সবকিছু রুট ছাড়াই চলে। রুট কয়েকটি ঐচ্ছিক প্রিভিলেজ পথের
একটি; Shizuku রুট ছাড়াই বেশিরভাগ একই কাজ করে।

**অফলাইনে চলে কি?**
গেটওয়ে, টার্মিনাল আর সব অন-ডিভাইস ফিচার অফলাইনে চলে। AI উত্তরের
জন্য ইন্টারনেট লাগে (স্থানীয় Ollama মডেল ব্যবহার না করলে), কারণ
প্রোভাইডার API দূরবর্তী।

**আমার API কি কোথায় যায়?**
অ্যাপের ব্যক্তিগত ডিরেক্টরিতে openclaw.json-এ (অ্যাপ) অথবা Ubuntu
হোমে (Termux)। এগুলো শুধু আপনার সেট করা প্রোভাইডারের কাছেই যায়,
গেটওয়ে অনুরোধের অংশ হিসেবে। স্ন্যাপশটে এখন আর এগুলো থাকে না।

**এজেন্ট কি টাকা খরচ করতে পারে?**
না। ব্রাউজার এজেন্ট পেমেন্ট/কেনা/চেকআউট ধাপ সরাসরি প্রত্যাখ্যান
করে, আর ক্রেডেনশিয়াল ভল্ট কখনো কার্ড নম্বর সংরক্ষণ করে না।

**অ্যাপ আর Termux একসাথে ব্যবহার করতে পারি কি?**
হ্যাঁ, তবে দুটো আলাদা পরিবেশ: আলাদা Ubuntu ইনস্টল, আলাদা গেটওয়ে,
আলাদা কনফিগ। দুটো গেটওয়ে একই পোর্টে চালাবেন না; দুটো চালালে একটির
পোর্ট বদলে নিন।
