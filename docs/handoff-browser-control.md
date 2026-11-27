# Handoff: Browser Control (workstream 2)

Browser control for OpenClaw-Termux Pro: a full in-app browser with
multi-tab state, domain verification, a secure credential vault,
agent-driven browsing with approval gating, and a real canvas capability
for the node gateway. No auto-payments, ever.

Status: implemented and verified in the sandbox (scoped analyze 0 issues,
185/185 browser tests passing, full suite 497/497). Not device-tested;
see "What needs a real-device pass" below.

Integrator update (Nov 16, 2026): the screenshot gap in section
"Known limits" item 1 is now closed in code. A Kotlin MethodChannel
(`openclaw_pro/webview_screenshot`, `WebViewScreenshot.kt`) captures
the visible WebView with PixelCopy, `BrowserEngine.takeScreenshot()`
calls it and maps any failure to `BrowserScreenshotUnsupported`, and
`MainActivity` registers the channel. It is UNVERIFIED: the Kotlin
has never been compiled or run (no Gradle build in the sandbox) and
needs a device pass before screenshots can be claimed to work. The
provider is registered in `lib/app.dart` and the Browser screen has a
dashboard entry; see the integrator report for the full wiring list.

## Files

Created under `flutter_app/`:

| File | Lines | What it is |
|------|-------|------------|
| `lib/services/browser_control/browser_engine.dart` | 532 | WebViewController wrapper: navigate/back/forward/reload, JS eval, cookies, downloads, domain check on every navigation |
| `lib/services/browser_control/tab_manager.dart` | 204 | Multi-tab state + SharedPreferences JSON persistence |
| `lib/services/browser_control/domain_verifier.dart` | 422 | URL safety verdicts (safe / warn / blocked), pure Dart |
| `lib/services/browser_control/credential_vault.dart` | 334 | Saved logins in flutter_secure_storage, exact-domain fill, payment-page refusal |
| `lib/services/browser_control/browser_agent.dart` | 1036 | Step-by-step agent browsing: approval gating, payment refusal, stop conditions |
| `lib/models/browser_tab.dart` | 155 | Tab model with per-tab history + JSON |
| `lib/models/browser_step.dart` | 295 | Step/plan/result models + JSON |
| `lib/providers/browser_provider.dart` | 346 | ChangeNotifier wiring engine + tabs + vault + agent, owns the approval flow |
| `lib/screens/browser_screen.dart` | 651 | Browser UI: address bar + security indicator, tab bar, toolbar, WebView, agent panel, saved logins |

Rewritten:

| File | Lines | What changed |
|------|-------|--------------|
| `lib/services/capabilities/canvas_capability.dart` | 194 | Was a NOT_IMPLEMENTED stub. Now implements `canvas.navigate` / `canvas.eval` / `canvas.snapshot` for real via the browser engine |

Tests under `flutter_app/test/browser/` (185 tests, all passing):

| File | Tests |
|------|-------|
| `domain_verifier_test.dart` | 47 |
| `tab_manager_test.dart` | 21 |
| `credential_vault_test.dart` | 28 |
| `browser_agent_test.dart` | 48 |
| `browser_engine_test.dart` | 25 |
| `canvas_capability_test.dart` | 16 |

No other files were touched. `pubspec.yaml` / `pubspec.lock` untouched
(everything needed was already a dependency). Nothing committed or pushed.

## Wiring for the integrator

### 1. Register the provider in `lib/app.dart`

Add the import:

```dart
import 'providers/browser_provider.dart';
```

Add to the `providers:` list in `OpenClawApp.build`, next to the other
providers:

```dart
ChangeNotifierProvider(create: (_) => BrowserProvider()),
```

No proxy wiring is needed: `BrowserProvider` is self-contained. It
constructs its engine/tabs/vault/agent lazily and calls `init()` from
`BrowserScreen`; the provider is safe to construct at app start because
the engine constructor does no platform work (the WebView controller and
cookie manager are created in `init()`).

### 2. Dashboard navigation entry

Suggested entry in `lib/screens/dashboard_screen.dart`, following the
existing card pattern (same shape as the Terminal / Web Dashboard cards):

```dart
import 'browser_screen.dart';

// inside the dashboard list of navigation cards:
onTap: () => Navigator.of(context).push(
  MaterialPageRoute(builder: (_) => const BrowserScreen()),
),
```

Suggested label: "Browser". Suggested icon: `Icons.public` or
`Icons.language`. The screen is self-contained; no arguments needed.

### 3. Canvas capability: no wiring change needed

`NodeProvider` already registers `CanvasCapability` with the commands
`canvas.navigate`, `canvas.eval`, `canvas.snapshot` and calls `handle`
directly. The rewrite keeps the same `name`, `commands`,
`checkPermission` / `requestPermission` (both still return true: a
WebView needs no Android runtime permission) and the same
`NodeFrame.response('', error: {...})` error shape as the other
capabilities.

One behaviour note: the canvas needs a live browser engine. The engine
is found through `BrowserEngineRegistry`, which `BrowserProvider`
registers when the browser screen starts. If the gateway sends a canvas
command before the browser has ever opened, the capability returns an
honest `CANVAS_UNAVAILABLE` error telling the user to open the browser
first. If the integrator wants canvas to work without opening the
browser screen, create a `BrowserEngine`, call `init()`, and register it
in `BrowserEngineRegistry` at app start (for example from
`NodeProvider`); the capability will pick it up automatically.

## AndroidManifest additions

NONE. The manifest already declares `INTERNET`, which is all the
WebView and the download client need.

## Permissions needed

NONE beyond existing. The browser uses no Android runtime permission:
no location, no camera, no storage permission (downloads and screenshots
stay in the app private documents directory, never shared storage).
`flutter_secure_storage` uses the Android Keystore and needs no
permission declaration.

## Strings inventory

All user-visible strings are inline literals in the listed files
(the codebase has no localization setup, so this follows the existing
convention). Strings worth knowing about when reviewing copy:

Browser screen (`lib/screens/browser_screen.dart`):
- App bar title: "Browser"
- Address bar hint: "Search or enter a URL"; button: "Go"
- Toolbar tooltips: "Back", "Forward", "Reload", "Fill saved login",
  "Saved logins", "Agent panel", "New tab", "Clear", "Dismiss"
- Tab count: "N tab(s)"
- Download banner: "Download saved: <path>"
- Agent panel: "Agent", goal hint "Goal, e.g. go to example.com",
  buttons "Run" / "Stop", running text "Agent is running..."
- Approval card: "Approval needed", "Approve", "Reject"
- Saved logins dialog: "Saved logins", "No saved logins yet. Save one
  for the current page from the button below.", "Close",
  "Save for this page", per-row delete tooltip "Delete login"
- Save login dialog: "Save login", "Saved under the current page domain
  in secure storage. Card numbers are never saved.",
  "Username or email", "Password", "Cancel", "Save"
- Security tooltip: the verdict reason, or "Secure connection"

Provider / engine / agent (banners, errors, step results):
- "Blocked <url>: <reason>", "Download failed for <url>: <error>",
  "Tab limit reached (20 tabs)", "Browser failed to start: <error>",
  "Navigation failed: <error>", "Agent run failed: <error>"
- Agent summaries: `Goal "<goal>": N completed, N refused, N failed
  out of N steps; <stop reason>.`
- Payment refusal: "Payment/buy/checkout action refused: no auto-payments"
- Screenshot fallback: "Screenshot unavailable on this WebView build;
  captured a DOM snapshot instead"

Canvas error codes (gateway-visible, in `canvas_capability.dart`):
- `CANVAS_UNAVAILABLE` - no browser engine is running yet
- `DOMAIN_BLOCKED` - the navigate URL failed domain verification
- `INVALID_PARAMS` - missing `url` / `script` parameter
- `SNAPSHOT_UNSUPPORTED` - no native screenshot channel yet (see below)
- `CANVAS_ERROR` - engine error, message in the error payload
- `UNKNOWN_COMMAND` - unknown canvas command

## Safety rules (implemented, all tested)

- Domain verification runs before ANY credential entry and on every
  navigation (engine delegate + agent + canvas + vault).
- Credential fill only on an exact registered-domain match. Subdomains
  of the same registered domain match; lookalikes never do.
- Credential auto-fill is refused on payment/checkout pages (URL
  signals + page-content signals).
- Payment/card fields are never stored (Luhn-checked rejection on save)
  and never filled (field inspection before any type/fill step).
- Payment/buy/checkout agent steps are REFUSED outright, with no
  approval prompt. No auto-payments, ever.
- Consequential steps (form submit, credential fill, link/submit/action
  clicks) require explicit approval through the provider's
  approve/reject prompt. No approval callback means refusal.
  Approvals auto-refuse after 120 seconds.
- Passwords and typed text never appear in logs, step results, or
  summaries. Nothing in these files prints a credential.
- Downloads and screenshots stay in the app private directory.
  Download file names are sanitized (no path separators, no leading
  dots) and downloads are capped at 100 MB.
- The agent stops on: blocked domain, payment page, detected login
  failure, step limit (default 30), approval refusal, user stop, or
  engine error. A single failed step does NOT stop the plan.

## Known limits and what needs a real-device pass

1. **Screenshots are not implemented at the pixel level.**
   `webview_flutter` 4.14.1 exposes no screenshot API on any platform
   (verified against the published package sources). `takeScreenshot()`
   throws the typed `BrowserScreenshotUnsupported` error; the agent's
   screenshot step falls back to a DOM snapshot and says so in the
   result; `canvas.snapshot` returns `SNAPSHOT_UNSUPPORTED`. To get
   real screenshots, add a small Kotlin MethodChannel that calls
   `WebView.capturePicture()` / draws the WebView to a bitmap, and
   point `BrowserEngine.takeScreenshot()` at it. Until then, do not
   claim screenshot support.
2. **WebView behaviour is unverified on a device.** The engine,
   provider, and screen compile and analyze clean, but no WebView has
   run here: page load, back/forward, the navigation delegate, the
   download intercept, and the JavaScript click/type/submit/fill
   snippets all need a device pass against real pages.
3. **Downloads are unverified on a device.** The download path
   (extension intercept, `http` fetch, save to app documents
   `Downloads/`) is unit-tested with a mock client, but no real file
   has been downloaded through the WebView delegate.
4. **No widget test for the browser screen.** A smoke test would need a
   WebView platform mock; the platform interface ships no reusable
   mock, so per the brief this was not pursued. The screen is covered
   by analyze + the provider/agent tests underneath it. A device
   click-through is the right verification instead.
5. **Domain verifier is heuristic, not a reputation service.** The
   blocklist is a small built-in pattern list (seed-phrase / giveaway
   lures). The registered-domain split uses a small two-part-suffix
   list (co.uk, com.au, com.bd, ...); unknown multi-part public
   suffixes fall back to last-two-labels, which is fail-closed for
   credential matching (a wrong split can only refuse a fill, never
   grant one to another domain).
6. **Agent JavaScript is generic.** The click/type/submit/fill
   snippets use standard DOM APIs plus the native value-setter trick
   for React-style inputs. Heavily scripted or shadow-DOM pages may
   need site-specific selectors; that is expected agent behaviour, not
   a defect.
7. **The `material.dart` ignore.** `lib/screens/browser_screen.dart`
   carries a `// ignore: deprecated_member_use` on its
   `package:flutter/material.dart` import, with an explanatory comment.
   Flutter 3.50 deprecates that import project-wide (31 pre-existing
   infos across the repo) in favour of `package:material_ui`, which
   this app does not depend on and which this workstream was told not
   to add. The ignore keeps the scoped analyze at zero new issues.
   Remove it when the project migrates to material_ui.

## Verification (this workstream)

- Scoped analyze (engine, models, provider, screen, canvas, tests):
  **No issues found.**
- Full `flutter analyze`: **31 issues**, all pre-existing
  `material.dart` deprecation infos (same count as the baseline).
- `flutter test test/browser`: **185/185 passed.**
- Full `flutter test`: **497/497 passed** (includes sibling
  workstreams' tests; no regressions).
- House rules: no em/en dashes and no smart quotes in any new or
  edited file (checked programmatically). No Gradle or `flutter build`
  run, per the brief. Nothing committed or pushed.
