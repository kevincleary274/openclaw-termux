# Build Guide - OpenClaw-Termux Pro

How to build the app from source, publish the fork on GitHub, and
ship releases. Read this before your first build: the proot binaries
step trips up everyone once.

## Requirements

| Tool | Version | Notes |
|------|---------|-------|
| Flutter | 3.50.0 stable | CI pins this exact version; local builds should match |
| Java | 17 | Temurin in CI |
| Android SDK | API 36 (compileSdk), API 29 min | Installed via Android Studio or `sdkmanager` |
| Node.js | 22+ | For the CLI side and `npm test` |
| Git | any | For the GitHub upload |

## Build from source (Flutter APK/AAB)

### 1. Get the source

```bash
git clone https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
cd openclaw-termux-pro
```

(Replace `YOUR-GITHUB-USER` with your GitHub username. Until the fork
is published, use the source zip instead - see "Publish the fork on
GitHub" below.)

### 2. Fetch the proot binaries (required)

`flutter_app/android/app/src/main/jniLibs/` is gitignored and empty in
a fresh clone. An APK built without these libraries installs but fails
setup with `CANNOT LINK EXECUTABLE`. Fetch them first:

```bash
bash scripts/fetch-proot-binaries.sh
```

This downloads proot, libtalloc and libandroid-shmem .debs from
packages.termux.dev for arm64-v8a, armeabi-v7a and x86_64 and copies
the four required libraries per ABI into `src/main/jniLibs/`
(`libproot.so`, `libprootloader.so`, `libtalloc.so`,
`libandroid-shmem.so`, plus `libprootloader32.so` when the package
ships it). Verify with:

```bash
ls flutter_app/android/app/src/main/jniLibs/*/libproot.so
```

### 3. Get dependencies and verify

```bash
cd flutter_app
flutter pub get
flutter analyze          # must report 0 errors (31 pre-existing infos on Flutter 3.50)
flutter test             # must be green (502 tests in v1.0.0)
cd ..
npm test                 # 18 tests: version consistency + style checks
npx eslint .             # must be clean
```

### 4. Build

```bash
# Release APK (fat, all ABIs) + per-ABI APKs + AAB, one wrapper:
bash scripts/build-apk.sh

# Or the individual Flutter commands:
cd flutter_app
flutter build apk --release                 # fat APK
flutter build apk --release --split-per-abi # per-ABI APKs
flutter build appbundle --release           # AAB for the Play Store
flutter build apk --debug                   # debug APK
```

Outputs land in `flutter_app/build/app/outputs/` (`flutter-apk/` for
APKs, `bundle/release/` for the AAB).

### 5. Install on a device

```bash
adb install -r flutter_app/build/app/outputs/flutter-apk/app-release.apk
```

Use `adb install -r`, never uninstall: uninstalling destroys the
~500 MB rootfs and all user config.

## Release signing (key.properties)

Without signing secrets, release builds fall back to the debug
keystore. That is fine for personal use but not for distribution: a
debug-signed release cannot be upgraded to a properly signed one
later without uninstalling (and losing the rootfs).

To sign releases, create a keystore once:

```bash
keytool -genkeypair -v -keystore release.jks -alias openclawpro \
  -keyalg RSA -keysize 2048 -validity 10000
```

Then create `flutter_app/android/key.properties` (gitignored, never
committed):

```properties
storePassword=<your store password>
keyPassword=<your key password>
keyAlias=openclawpro
storeFile=<absolute path to release.jks>
```

For CI signing, add the same values as GitHub repository secrets
(`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`)
and the workflow signs the release builds. `KEYSTORE_BASE64` is the
base64 of the .jks file (`base64 -w0 release.jks`).

## Publish the fork on GitHub

REQUIRED MANUAL STEP: the Muse GitHub App token cannot create repos
(403 "Resource not accessible by integration", proven on another
project). The user publishes the fork himself. Do not attempt repo
creation from an agent.

### 1. Create the empty repo

On github.com, create a new repository:

- Name: `openclaw-termux-pro` (recommended)
- Visibility: public if you want the one-liner installer to work for
  anyone; private if you want it just for yourself (see below).
- Do NOT initialise with a README, .gitignore or license. The repo
  must be EMPTY, because the fork tree already contains all of those.

### 2. Push the fork tree (zip-extract path)

```bash
# Extract the source zip somewhere, then:
cd openclaw-termux-pro
git init
git add .
git commit -m "OpenClaw-Termux Pro v1.0.0 (fork of mithun50/openclaw-termux)"
git branch -M main
git remote add origin https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
git push -u origin main
```

If you cloned upstream before and your local copy's `origin` still
points at `mithun50/openclaw-termux`, replace it instead of adding a
second remote:

```bash
git remote set-url origin https://github.com/YOUR-GITHUB-USER/openclaw-termux-pro.git
git push -u origin main
```

What `.gitignore` already excludes from the push: `node_modules/`,
`flutter_app/build/`, `.dart_tool/`, `local.properties`,
`key.properties`, keystores (`*.jks`, `*.keystore`), the proot
binaries under `src/main/jniLibs/`, and `dist/`. CI fetches the proot
binaries itself, so the repo does not need them.

### 3. Replace the placeholder username

The fork ships with `YOUR-GITHUB-USER` as the GitHub username in four
places. After publishing, replace it with your real username:

| File | What to change |
|------|----------------|
| `flutter_app/lib/constants.dart` | `githubUrl`, `githubApiLatestRelease`, `releasesUrl`, `issuesUrl` |
| `package.json` | `repository.url`, `homepage`, `bugs.url` |
| `flutter_app/lib/screens/settings_screen.dart` | GitHub subtitle text |
| `install-termux.sh` | `DEFAULT_REPO_URL` + the one-liner in the header comment |

Then commit and push. Until you do this, the in-app update checker
reports that the check is not configured (it fails gracefully, it does
not crash), and the Termux installer refuses to run with the
placeholder (it prints instructions instead).

### 4. Public vs private

- **Public** (recommended): the one-liner installer works for anyone,
  and the in-app update checker works without a token.
- **Private**: the one-liner needs a token for raw downloads, because
  `raw.githubusercontent.com` for a private repo requires
  authentication. Use a fine-grained personal access token with
  read-only access to this repo, and download the installer with the
  token in the header:

```bash
curl -fsSL -H "Authorization: token YOUR_TOKEN" \
  https://raw.githubusercontent.com/YOUR-GITHUB-USER/openclaw-termux-pro/main/install-termux.sh -o install-termux.sh
bash install-termux.sh
```

Do not put the token in a public place. The git-clone path also works
for private repos (clone with your credentials, then run the script
from the checkout).

## Release publishing

Releases are built by GitHub Actions and attached to a GitHub Release
automatically when you push a version tag:

1. Bump the version in all three places (they must agree; `npm test`
   asserts this):
   - `package.json`: `"version": "1.1.0"`
   - `flutter_app/pubspec.yaml`: `version: 1.1.0+2` (also bump the
     `+build` number)
   - `flutter_app/lib/constants.dart`: `version = '1.1.0'`
2. Add a CHANGELOG.md section headed `## v1.1.0` (the release notes
   are pulled from it).
3. Commit and push to `main`.
4. Tag and push the tag:

```bash
git tag v1.1.0
git push origin v1.1.0
```

The workflow builds the debug APK, the release APKs (fat + per-ABI)
and the AAB, then creates the Release `OpenClaw-Termux Pro v1.1.0`
with the release APKs and the AAB attached (the debug APK stays a
workflow artifact only). Release notes come from the matching
CHANGELOG section.

Tag the version-bump commit: the workflow's path filter needs the
tagged commit to touch `flutter_app/**`, `package.json`,
`CHANGELOG.md` or the workflow file itself.

## CI

`.github/workflows/flutter-build.yml` runs on push (branches + `v*`
tags), PRs and manual dispatch:

- Java 17, Flutter 3.50.0 (pinned to match local verification)
- Gradle + pub caching
- Optional release signing from secrets (see above)
- Fetches + verifies the proot binaries (fails the build when any of
  the four required libraries per ABI is missing or placeholder-sized;
  `libprootloader32.so` is reported but optional)
- `flutter analyze --no-fatal-infos`, `flutter test`
- Debug APK + release APKs + AAB, uploaded as artifacts (30 days)
- PR comments with download links
- Release job on `v*` tags (see above)

`.github/workflows/npm-publish.yml` is neutralized for the fork: it is
manual-dispatch-only and runs lint + `npm test` without publishing.
The fork is not published to npm (the package name is still upstream's
`openclaw-termux`); the Termux installer installs from the GitHub repo
instead.

## The CLI side (Node)

```bash
npm install        # install dependencies (chalk, inquirer, ora + eslint)
npm test           # 18 tests: module loading, version consistency, port default, dash style
npm run lint       # eslint
```

`package.json` declares `"os": ["android", "linux"]`. On Windows dev
machines `npm install` fails with EBADPLATFORM; use
`npm install --force` there (local dev only).

## Version scheme

The fork uses semver (`1.0.0`, `1.1.0`, ...) instead of upstream's
date-based versions (`2026.10.20`). The `+build` number in
`pubspec.yaml` increments on every release (`1.0.0+1`, `1.0.0+2`, ...).
`npm test` asserts the three version files agree.
