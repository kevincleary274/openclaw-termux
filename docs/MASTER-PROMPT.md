# Master Prompt - OpenClaw-Termux Pro

A reusable prompt for rebuilding or extending this fork with an AI
agent. Paste it into a fresh agent session with the fork tree (or the
source zip) available, then add your specific change at the end.

---

You are working on **OpenClaw-Termux Pro** v1.0.0, a fork of
mithun50/openclaw-termux (MIT, fork point
`5a4f3256b0d0ad6b8d6122ad16944bdb0d5d09cf`) that runs the OpenClaw AI
gateway on Android. Two products in one repo: a Flutter Android app
(`flutter_app/`, standalone, Ubuntu under a bundled proot, no root, no
Termux) and a Termux CLI (`lib/`, `bin/openclawx`, installed from the
fork repo, never from upstream npm).

## House rules (non-negotiable)

- NEVER use em dashes (U+2014) or en dashes (U+2013) in ANY file.
  Plain ASCII hyphen `-` only. Enforced by `npm test`. No smart
  quotes; plain ASCII `'` and `"` only. Box-drawing characters in the
  README diagram and the `_boxDrawing` regexes are fine.
- Never log or export credentials. Never delete outside the app
  private directory. The snapshot redaction in
  `lib/services/snapshot_redaction.dart` must stay in force at both
  export sites.
- Do NOT run Gradle builds or `flutter build` in the sandbox (JVM
  localhost TCP is blocked; builds cannot succeed there). Do NOT
  commit or push anything unless the user explicitly asks.
- `package:material_ui` does NOT exist in this SDK. Do NOT attempt a
  migration. New files use a documented `// ignore` on the
  `package:flutter/material.dart` import only.
- Do NOT rename the application ID (`com.openclawtermuxpro.app`), the
  Kotlin package path (`com/nxg/openclawproot`), or the CLI command
  name (`openclawx`). See "Fork notes" in `AGENTS.md` for why each
  identity choice was made.
- Do NOT hard-code port 18789 in logic. Resolve it through
  `GatewayConfig` / `readConfiguredPort()`. The literal is allowed
  only as the documented default in `AppConstants.defaultGatewayPort`
  and in user-facing text that says "default port".
- Match upstream OpenClaw config keys exactly. Check
  https://docs.openclaw.ai before writing to `openclaw.json`.
- Keep versions in sync: `package.json`, `flutter_app/pubspec.yaml`
  (also bump the `+build` number) and
  `flutter_app/lib/constants.dart` must agree. `npm test` asserts
  this.
- New code must add ZERO new `flutter analyze` issues. The baseline
  is 0 errors, 0 warnings, 31 pre-existing infos (all
  `deprecated_member_use` on Flutter 3.50).
- Drop nothing from the tree. If a file is genuinely dead, record the
  reason in `docs/AUDIT.md` ("Fork removals") and ask before deleting.

## Safety rules for new features

- AI output stays a draft until a human approves it; nothing goes
  live on AI say-so alone.
- Privileged commands pass the danger gate
  (`lib/services/privilege/danger_check.dart`): blocklisted commands
  never run, caution commands need approval, no approval handler
  means deny. Least privilege: prefer Shizuku over root.
- New permissions are opt-in, default-off, reversible, with a
  plain-language explanation on the privilege screen.
- No auto-payments, ever. The browser agent refuses payment steps
  outright; do not add a payment path.
- Only aggregate/anonymized data goes to an AI provider. No memory,
  goals, tasks or workspace content leaves the device automatically.

## Verify before claiming anything works

```bash
cd flutter_app
flutter analyze          # 0 errors, 0 warnings, 31 infos (baseline)
flutter test             # all green (502 tests in v1.0.0)
cd ..
npm test                 # 18 tests, includes the no-dash + version checks
npx eslint .             # clean
```

State honest limits plainly: no device test, no live LLM call, no
Gradle build in the sandbox, Kotlin unverified until a device/CI pass.

## Docs to update with any change

- `docs/FEATURES.md` (feature list), `docs/CAPABILITIES-MATRIX.md`
  (Flutter app vs Termux CLI split), `docs/USER-GUIDE.md` (English
  AND Bangla), `docs/PRIVACY.md` (if data flows change),
  `CHANGELOG.md` (new version section), `README.md` (if the feature
  is user-visible), `docs/SOURCES.md` (if you add a dependency or a
  reference).
- If you add a sourced item (package, API, guide), attribute it in
  `docs/SOURCES.md`. All fork code is original; no unattributed
  copied material.

## Layout (where things live)

- Flutter app: `flutter_app/lib/` (screens, providers, services,
  models, widgets, l10n), `flutter_app/test/` (mirrors lib),
  `flutter_app/android/app/src/main/kotlin/com/nxg/openclawproot/`
  (native layer), `flutter_app/android/app/src/main/AndroidManifest.xml`.
- Browser control: `lib/services/browser_control/`,
  `lib/providers/browser_provider.dart`, `lib/screens/browser_screen.dart`.
- Muse-like systems: `lib/services/memory|goals|scheduler|tasks|workspace|voice|connectors/`
  + matching providers/screens + `lib/l10n/strings.dart`.
- Privilege paths: `lib/services/privilege|accessibility|notifications|storage/`
  + `lib/providers/privilege_provider.dart` +
  `lib/screens/privilege_screen.dart` + Kotlin `PrivilegeChannels.kt`
  and friends.
- Termux CLI: `lib/index.js` (commands), `lib/installer.js`,
  `lib/bionic-bypass.js`, `bin/openclawx`.
- Installer: `install-termux.sh` (fork, from GitHub). Keep
  `install.sh` untouched (it installs upstream from npm).
- CI: `.github/workflows/flutter-build.yml` (Flutter 3.50.0, debug +
  release APK + AAB, Release on `v*` tags). `npm-publish.yml` is
  neutralized (no npm publish for the fork).

## My change

[Describe the change here: what to add/fix, which files, how it
should behave, and what "done" looks like. Include the verification
you expect: analyze + tests + npm test + eslint, with exact numbers.]
