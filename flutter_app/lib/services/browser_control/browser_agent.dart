import 'dart:async';
import 'dart:convert';

import '../../models/browser_step.dart';
import 'browser_engine.dart';
import 'credential_vault.dart';
import 'domain_verifier.dart';

/// Called before a consequential step runs. Return true to approve the
/// step, false to refuse it. The [reason] explains why approval is needed.
typedef BrowserApprovalCallback = Future<bool> Function(
  BrowserStep step,
  String reason,
);

/// Outcome of one step: its recorded result plus an optional stop signal
/// for the whole plan.
class _StepOutcome {
  final BrowserStepResult result;
  final AgentStopReason? stop;

  const _StepOutcome(this.result, {this.stop});
}

/// Agent-driven step-by-step browsing.
///
/// A plan is a list of [BrowserStep]s executed one at a time through a
/// [BrowserEngineInterface]. Safety is enforced here, not in the UI:
///
/// - Every consequential step (form submit, credential fill, a click that
///   navigates or submits) needs approval through [BrowserApprovalCallback]
///   before it runs.
/// - Payment/buy/checkout steps are refused outright. There are no
///   auto-payments, ever.
/// - The plan stops on a blocked domain, a payment page, a detected login
///   failure, the step limit (default 30), or an engine error.
///
/// Step results never contain typed text or credentials.
class BrowserAgent {
  static const int defaultMaxSteps = 30;

  /// Longest a single wait step may sleep, in milliseconds.
  static const int maxWaitMs = 30000;

  /// Maximum characters kept from an extracted page.
  static const int maxExtractChars = 8000;

  final BrowserEngineInterface _engine;
  final CredentialVault? _vault;
  final int _defaultMaxSteps;

  bool _stopped = false;

  BrowserAgent({
    required BrowserEngineInterface engine,
    CredentialVault? vault,
    int defaultMaxSteps = defaultMaxSteps,
  })  : _engine = engine,
        _vault = vault,
        _defaultMaxSteps = defaultMaxSteps;

  bool get isStopped => _stopped;

  /// Requests the running plan to stop after the current step.
  void stop() {
    _stopped = true;
  }

  /// Runs [plan] step by step. [onApprovalRequired] is called for every
  /// consequential step; when it is null, consequential steps are refused.
  /// [onStepResult] is called after each step completes.
  Future<BrowserPlanResult> runPlan(
    BrowserPlan plan, {
    BrowserApprovalCallback? onApprovalRequired,
    void Function(BrowserStepResult result)? onStepResult,
  }) async {
    final startedAt = DateTime.now();
    _stopped = false;
    final results = <BrowserStepResult>[];

    final errors = validatePlan(plan);
    if (errors.isNotEmpty) {
      final summary = 'Plan rejected: ${errors.join('; ')}';
      return BrowserPlanResult(
        goal: plan.goal,
        results: results,
        stopReason: AgentStopReason.agentError,
        summary: summary,
        startedAt: startedAt,
        finishedAt: DateTime.now(),
      );
    }

    final maxSteps =
        plan.maxSteps > 0 ? plan.maxSteps : _defaultMaxSteps;
    AgentStopReason stopReason = AgentStopReason.completed;

    for (var i = 0; i < plan.steps.length; i++) {
      if (_stopped) {
        stopReason = AgentStopReason.userStopped;
        _appendSkipped(plan.steps, results, i);
        break;
      }
      if (i >= maxSteps) {
        stopReason = AgentStopReason.stepLimit;
        _appendSkipped(plan.steps, results, i);
        break;
      }
      final step = plan.steps[i];
      final outcome = await _runStep(
        step,
        i,
        onApprovalRequired: onApprovalRequired,
      );
      results.add(outcome.result);
      onStepResult?.call(outcome.result);
      if (outcome.stop != null) {
        stopReason = outcome.stop!;
        _appendSkipped(plan.steps, results, i + 1);
        break;
      }
    }

    final finishedAt = DateTime.now();
    return BrowserPlanResult(
      goal: plan.goal,
      results: results,
      stopReason: stopReason,
      summary: buildSummary(plan.goal, results, stopReason),
      startedAt: startedAt,
      finishedAt: finishedAt,
    );
  }

  static void _appendSkipped(
    List<BrowserStep> steps,
    List<BrowserStepResult> results,
    int fromIndex,
  ) {
    for (var i = fromIndex; i < steps.length; i++) {
      results.add(
        BrowserStepResult(
          stepIndex: i,
          type: steps[i].type,
          status: BrowserStepStatus.skipped,
          message: 'Skipped: the plan stopped early',
        ),
      );
    }
  }

  /// Human-readable one-line summary of a finished run.
  static String buildSummary(
    String goal,
    List<BrowserStepResult> results,
    AgentStopReason stopReason,
  ) {
    final completed = results
        .where((r) => r.status == BrowserStepStatus.completed)
        .length;
    final refused = results
        .where((r) => r.status == BrowserStepStatus.refused)
        .length;
    final failed = results
        .where((r) => r.status == BrowserStepStatus.failed)
        .length;
    final reasonText = switch (stopReason) {
      AgentStopReason.completed => 'all steps ran',
      AgentStopReason.blockedDomain => 'stopped: blocked domain',
      AgentStopReason.paymentPage => 'stopped: payment page',
      AgentStopReason.loginFailed => 'stopped: login failed',
      AgentStopReason.stepLimit => 'stopped: step limit reached',
      AgentStopReason.refused => 'stopped: a step was refused',
      AgentStopReason.userStopped => 'stopped by the user',
      AgentStopReason.agentError => 'stopped: agent error',
    };
    return 'Goal "$goal": $completed completed, $refused refused, '
        '$failed failed out of ${results.length} steps; $reasonText.';
  }

  /// Validates a plan before it runs. Returns a list of problems; an
  /// empty list means the plan is valid.
  static List<String> validatePlan(BrowserPlan plan) {
    final errors = <String>[];
    if (plan.steps.isEmpty) errors.add('Plan has no steps');
    for (var i = 0; i < plan.steps.length; i++) {
      final step = plan.steps[i];
      final label = 'Step ${i + 1} (${step.type.name})';
      switch (step.type) {
        case BrowserStepType.navigate:
          if (step.url == null || step.url!.trim().isEmpty) {
            errors.add('$label: navigate needs a URL');
          }
        case BrowserStepType.click:
          if ((step.selector == null || step.selector!.isEmpty) &&
              (step.text == null || step.text!.isEmpty)) {
            errors.add('$label: click needs a selector or visible text');
          }
        case BrowserStepType.type:
          if (step.selector == null || step.selector!.isEmpty) {
            errors.add('$label: type needs a selector');
          }
          if (step.text == null) {
            errors.add('$label: type needs text to type');
          }
        case BrowserStepType.submit:
        case BrowserStepType.screenshot:
        case BrowserStepType.extract:
        case BrowserStepType.fillLogin:
          break;
        case BrowserStepType.wait:
          if (step.waitMs < 0) {
            errors.add('$label: wait time must not be negative');
          }
          if (step.waitMs > maxWaitMs * 2) {
            errors.add('$label: wait time exceeds ${maxWaitMs * 2} ms');
          }
      }
      if (step.timeoutMs <= 0) {
        errors.add('$label: timeout must be positive');
      }
    }
    return errors;
  }

  /// True when the step type always needs approval, before any element
  /// inspection. Clicks are decided at runtime by [clickNeedsApproval].
  static bool stepRequiresApproval(BrowserStep step) {
    return step.type == BrowserStepType.submit ||
        step.type == BrowserStepType.fillLogin;
  }

  /// True when a click target needs approval: links, submit controls, or
  /// buttons whose text names a consequential action.
  static bool clickNeedsApproval(Map<String, dynamic> element) {
    if (element['isLink'] == true) return true;
    if (element['isSubmit'] == true) return true;
    final text = (element['text'] as String? ?? '').toLowerCase();
    const actionPhrases = [
      'sign in',
      'log in',
      'login',
      'sign up',
      'register',
      'continue',
      'next',
      'submit',
      'save',
      'delete',
      'confirm',
      'send',
      'apply',
      'accept',
      'agree',
      'download',
      'install',
      'subscribe',
      'add to cart',
      'remove',
    ];
    for (final phrase in actionPhrases) {
      if (text.contains(phrase)) return true;
    }
    return false;
  }

  /// True when the element text or link target names a payment action.
  /// Matching is word-based so "PayPal" (a login button) does not match
  /// the word "pay", while a "Pay now" button does.
  static bool textLooksLikePaymentAction(String text) {
    final lower = text.toLowerCase();
    const paymentPhrases = [
      'buy now',
      'buy',
      'checkout',
      'check out',
      'purchase',
      'pay now',
      'place order',
      'complete purchase',
      'order now',
      'confirm payment',
      'make payment',
      'proceed to payment',
    ];
    for (final phrase in paymentPhrases) {
      final pattern = RegExp(
        '\\b${RegExp.escape(phrase)}\\b',
      );
      if (pattern.hasMatch(lower)) return true;
    }
    return false;
  }

  /// True when a link target points at a payment or checkout flow.
  static bool hrefLooksLikePayment(String href) {
    final lower = href.toLowerCase();
    const paymentHrefSignals = [
      '/checkout',
      '/payment',
      '/buy',
      'place-order',
      'complete-purchase',
      '/order-now',
    ];
    for (final signal in paymentHrefSignals) {
      if (lower.contains(signal)) return true;
    }
    return false;
  }

  /// True when a form field looks like a payment/card field.
  static bool fieldLooksLikePayment(Map<String, dynamic> field) {
    final haystack = [
      field['type'],
      field['name'],
      field['id'],
      field['autocomplete'],
      field['placeholder'],
    ]
        .whereType<String>()
        .join(' ')
        .toLowerCase();
    const paymentFieldSignals = [
      'card',
      'cc-number',
      'cc-exp',
      'cc-csc',
      'cc-csc',
      'cvv',
      'cvc',
      'expiry',
      'expiration',
      'cardnumber',
    ];
    for (final signal in paymentFieldSignals) {
      if (haystack.contains(signal)) return true;
    }
    return false;
  }

  /// True when page text signals a failed login attempt.
  static bool detectLoginFailure(String pageText) {
    final lower = pageText.toLowerCase();
    const failureSignals = [
      'incorrect password',
      'wrong password',
      'invalid password',
      'password is incorrect',
      'login failed',
      'log in failed',
      'sign in failed',
      'invalid credentials',
      'incorrect email or password',
      'wrong email or password',
      'invalid username or password',
      'authentication failed',
      'account not found',
      'too many login attempts',
    ];
    for (final signal in failureSignals) {
      if (lower.contains(signal)) return true;
    }
    return false;
  }

  /// Builds a minimal plan from a free-text goal: a URL in the goal
  /// becomes a navigate step, otherwise the goal becomes a web search.
  /// Anything more complex needs an explicit plan from the caller.
  static BrowserPlan planFromGoal(String goal) {
    final trimmed = goal.trim();
    if (trimmed.isEmpty) {
      return const BrowserPlan(goal: '', steps: []);
    }
    final urlMatch = RegExp(
      r'(https?://\S+|www\.\S+|[a-z0-9-]+\.[a-z]{2,}(?:/\S*)?)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (urlMatch != null) {
      final url = urlMatch.group(0)!;
      return BrowserPlan(
        goal: trimmed,
        steps: [BrowserStep.navigate(BrowserEngine.normalizeUrl(url))],
      );
    }
    final query = trimmed
        .replaceFirst(RegExp(r'^(search for|search|find|look up)\s+', caseSensitive: false), '')
        .trim();
    return BrowserPlan(
      goal: trimmed,
      steps: [
        BrowserStep.navigate(
          'https://duckduckgo.com/?q=${Uri.encodeQueryComponent(query)}',
        ),
      ],
    );
  }

  /// Encodes [value] as a JavaScript string literal. Uses JSON encoding
  /// so quotes, backslashes, and newlines can never break out of the
  /// string and inject script.
  static String escapeJsString(String value) => jsonEncode(value);

  // Markers let test fakes (and log readers) tell one script's intent
  // from another without parsing JavaScript.

  static String pageTextScript() =>
      '/*OC_PAGE_TEXT*/ (document.body ? document.body.innerText : "")';

  static String pageInfoScript() =>
      '/*OC_PAGE_INFO*/ JSON.stringify({'
      'url: window.location.href, '
      'title: document.title, '
      'text: (document.body ? document.body.innerText : "").slice(0, 2000)'
      '})';

  static String inspectClickScript({String? selector, String? text}) {
    final sel = escapeJsString(selector ?? '');
    final txt = escapeJsString(text ?? '');
    return '/*OC_CLICK_INSPECT*/ (() => {'
        'const sel = $sel; const txt = $txt; let el = null;'
        'if (sel) { el = document.querySelector(sel); }'
        'else if (txt) {'
        'const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT);'
        'let node;'
        'while ((node = walker.nextNode())) {'
        'const t = (node.innerText || "").trim();'
        'if (t && t.toLowerCase().includes(txt.toLowerCase())) { el = node; break; }'
        '}'
        '}'
        'if (!el) return JSON.stringify({found: false});'
        'const tag = (el.tagName || "").toLowerCase();'
        'return JSON.stringify({found: true, tag: tag, '
        'href: el.getAttribute("href") || "", '
        'text: (el.innerText || "").trim().slice(0, 200), '
        'type: el.getAttribute("type") || "", '
        'isLink: tag === "a" && !!el.getAttribute("href"), '
        'isSubmit: (el.getAttribute("type") || "").toLowerCase() === "submit"'
        '});'
        '})()';
  }

  static String clickScript({String? selector, String? text}) {
    final sel = escapeJsString(selector ?? '');
    final txt = escapeJsString(text ?? '');
    return '/*OC_CLICK*/ (() => {'
        'const sel = $sel; const txt = $txt; let el = null;'
        'if (sel) { el = document.querySelector(sel); }'
        'else if (txt) {'
        'const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT);'
        'let node;'
        'while ((node = walker.nextNode())) {'
        'const t = (node.innerText || "").trim();'
        'if (t && t.toLowerCase().includes(txt.toLowerCase())) { el = node; break; }'
        '}'
        '}'
        'if (!el) return "not-found";'
        'el.click(); return "clicked";'
        '})()';
  }

  static String inspectFieldScript(String selector) {
    final sel = escapeJsString(selector);
    return '/*OC_FIELD_INSPECT*/ (() => {'
        'const el = document.querySelector($sel);'
        'if (!el) return JSON.stringify({found: false});'
        'return JSON.stringify({found: true, '
        'tag: (el.tagName || "").toLowerCase(), '
        'type: el.getAttribute("type") || "", '
        'name: el.getAttribute("name") || "", '
        'id: el.id || "", '
        'autocomplete: el.getAttribute("autocomplete") || "", '
        'placeholder: el.getAttribute("placeholder") || ""'
        '});'
        '})()';
  }

  static String typeScript(String selector, String value) {
    final sel = escapeJsString(selector);
    final val = escapeJsString(value);
    return '/*OC_TYPE*/ (() => {'
        'const el = document.querySelector($sel);'
        'if (!el) return "not-found";'
        'const setter = Object.getOwnPropertyDescriptor('
        'window.HTMLInputElement.prototype, "value").set;'
        'setter.call(el, $val);'
        'el.dispatchEvent(new Event("input", {bubbles: true}));'
        'el.dispatchEvent(new Event("change", {bubbles: true}));'
        'return "typed";'
        '})()';
  }

  static String submitScript() =>
      '/*OC_SUBMIT*/ (() => {'
      'const form = document.querySelector("form");'
      'if (form) {'
      'const btn = form.querySelector("[type=submit]");'
      'if (btn) { btn.click(); return "submitted-via-button"; }'
      'if (typeof form.requestSubmit === "function") { form.requestSubmit(); return "submitted-via-form"; }'
      'form.submit(); return "submitted-via-form";'
      '}'
      'const btn = document.querySelector("[type=submit]");'
      'if (btn) { btn.click(); return "submitted-via-button"; }'
      'return "no-form";'
      '})()';

  static String fillLoginScript(String username, String password) {
    final user = escapeJsString(username);
    final pass = escapeJsString(password);
    return '/*OC_FILL_LOGIN*/ (() => {'
        'function setVal(el, v) {'
        'const proto = el.tagName === "TEXTAREA"'
        ' ? window.HTMLTextAreaElement.prototype'
        ' : window.HTMLInputElement.prototype;'
        'const setter = Object.getOwnPropertyDescriptor(proto, "value").set;'
        'setter.call(el, v);'
        'el.dispatchEvent(new Event("input", {bubbles: true}));'
        'el.dispatchEvent(new Event("change", {bubbles: true}));'
        '}'
        'const userEl = document.querySelector('
        '"input[type=email], input[name*=user i], input[name*=email i], '
        'input[name*=login i], input[autocomplete=username]");'
        'const passEl = document.querySelector("input[type=password]");'
        'let u = false, p = false;'
        'if (userEl) { setVal(userEl, $user); u = true; }'
        'if (passEl) { setVal(passEl, $pass); p = true; }'
        'return JSON.stringify({usernameFilled: u, passwordFilled: p});'
        '})()';
  }

  Future<_StepOutcome> _runStep(
    BrowserStep step,
    int index, {
    BrowserApprovalCallback? onApprovalRequired,
  }) async {
    final stopwatch = Stopwatch()..start();
    BrowserStepResult finish(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) {
      return BrowserStepResult(
        stepIndex: index,
        type: step.type,
        status: status,
        message: message,
        screenshotBase64: screenshotBase64,
        extractedText: extractedText,
        durationMs: stopwatch.elapsedMilliseconds,
      );
    }

    try {
      switch (step.type) {
        case BrowserStepType.navigate:
          return await _runNavigate(step, index, finish);
        case BrowserStepType.click:
          return await _runClick(step, index, finish, onApprovalRequired);
        case BrowserStepType.type:
          return await _runType(step, index, finish);
        case BrowserStepType.submit:
          return await _runSubmit(step, index, finish, onApprovalRequired);
        case BrowserStepType.wait:
          final waitMs = step.waitMs.clamp(0, maxWaitMs);
          await Future<void>.delayed(Duration(milliseconds: waitMs));
          return _StepOutcome(finish(
            BrowserStepStatus.completed,
            'Waited ${waitMs}ms',
          ));
        case BrowserStepType.screenshot:
          return await _runScreenshot(step, index, finish);
        case BrowserStepType.extract:
          return await _runExtract(step, index, finish);
        case BrowserStepType.fillLogin:
          return await _runFillLogin(step, index, finish, onApprovalRequired);
      }
    } on BrowserBlockedException catch (e) {
      return _StepOutcome(
        finish(BrowserStepStatus.refused, 'Blocked domain: ${e.reason}'),
        stop: AgentStopReason.blockedDomain,
      );
    } on TimeoutException {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'Step timed out after ${step.timeoutMs}ms',
      ));
    } on StateError catch (e) {
      return _StepOutcome(
        finish(BrowserStepStatus.failed, 'Engine error: $e'),
        stop: AgentStopReason.agentError,
      );
    } catch (e) {
      return _StepOutcome(finish(BrowserStepStatus.failed, 'Step error: $e'));
    }
  }

  Future<_StepOutcome> _runNavigate(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
  ) async {
    final url = BrowserEngine.normalizeUrl(step.url!);
    final verdict = DomainVerifier.verify(url);
    if (verdict.isBlocked) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Blocked domain: ${verdict.reason ?? 'blocked'}',
        ),
        stop: AgentStopReason.blockedDomain,
      );
    }
    await _engine
        .navigate(url)
        .timeout(Duration(milliseconds: step.timeoutMs));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final current = _engine.currentUrlSync;
    if (current != null) {
      final currentUri = Uri.tryParse(current);
      if (currentUri != null &&
          PaymentPageDetector.isPaymentUrl(currentUri)) {
        return _StepOutcome(
          finish(
            BrowserStepStatus.refused,
            'Landed on a payment page; the plan stops here',
          ),
          stop: AgentStopReason.paymentPage,
        );
      }
    }
    final warning =
        verdict.isWarn ? ' (warning: ${verdict.reason})' : '';
    return _StepOutcome(finish(
      BrowserStepStatus.completed,
      'Opened $url$warning',
    ));
  }

  Future<_StepOutcome> _runClick(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
    BrowserApprovalCallback? onApprovalRequired,
  ) async {
    final inspectRaw = await _engine
        .evaluateJavaScript(
          inspectClickScript(selector: step.selector, text: step.text),
        )
        .timeout(Duration(milliseconds: step.timeoutMs));
    final element = _parseJsonObject(inspectRaw) ?? <String, dynamic>{};
    if (element['found'] != true) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'Click target not found',
      ));
    }
    final elementText = (element['text'] as String? ?? '').trim();
    final elementHref = element['href'] as String? ?? '';
    if (textLooksLikePaymentAction(elementText) ||
        textLooksLikePaymentAction(step.text ?? '') ||
        hrefLooksLikePayment(elementHref)) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Payment/buy/checkout action refused: no auto-payments',
        ),
        stop: AgentStopReason.refused,
      );
    }
    if (clickNeedsApproval(element)) {
      final approved = await _requestApproval(
        step,
        onApprovalRequired,
        'This click may navigate or submit: "${elementText.isEmpty ? step.label : elementText}"',
      );
      if (!approved) {
        return _StepOutcome(
          finish(BrowserStepStatus.refused, 'Click refused at approval'),
          stop: AgentStopReason.refused,
        );
      }
    }
    final clicked = await _engine
        .evaluateJavaScript(
          clickScript(selector: step.selector, text: step.text),
        )
        .timeout(Duration(milliseconds: step.timeoutMs));
    if (clicked.toString() != 'clicked') {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'Click target disappeared before the click ran',
      ));
    }
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final blocked = _currentPageBlocked();
    if (blocked != null) {
      return _StepOutcome(
        finish(BrowserStepStatus.refused, 'Blocked domain: $blocked'),
        stop: AgentStopReason.blockedDomain,
      );
    }
    if (_currentPageIsPayment()) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Click landed on a payment page; the plan stops here',
        ),
        stop: AgentStopReason.paymentPage,
      );
    }
    return _StepOutcome(finish(
      BrowserStepStatus.completed,
      'Clicked "${elementText.isEmpty ? step.label : elementText}"',
    ));
  }

  Future<_StepOutcome> _runType(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
  ) async {
    final inspectRaw = await _engine
        .evaluateJavaScript(inspectFieldScript(step.selector!))
        .timeout(Duration(milliseconds: step.timeoutMs));
    final field = _parseJsonObject(inspectRaw) ?? <String, dynamic>{};
    if (field['found'] != true) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'Field not found: ${step.selector}',
      ));
    }
    if (fieldLooksLikePayment(field)) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Payment/card fields are never filled by the agent',
        ),
        stop: AgentStopReason.refused,
      );
    }
    // Never include the typed text in the result: it may be a password.
    final typed = await _engine
        .evaluateJavaScript(typeScript(step.selector!, step.text ?? ''))
        .timeout(Duration(milliseconds: step.timeoutMs));
    if (typed.toString() != 'typed') {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'Could not type into ${step.selector}',
      ));
    }
    return _StepOutcome(finish(
      BrowserStepStatus.completed,
      'Typed into ${step.selector}',
    ));
  }

  Future<_StepOutcome> _runSubmit(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
    BrowserApprovalCallback? onApprovalRequired,
  ) async {
    final approved = await _requestApproval(
      step,
      onApprovalRequired,
      'This submits a form on ${_engine.currentUrlSync ?? 'the current page'}',
    );
    if (!approved) {
      return _StepOutcome(
        finish(BrowserStepStatus.refused, 'Form submit refused at approval'),
        stop: AgentStopReason.refused,
      );
    }
    if (_currentPageIsPayment()) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Submit refused: the current page is a payment page',
        ),
        stop: AgentStopReason.paymentPage,
      );
    }
    final submitted = await _engine
        .evaluateJavaScript(submitScript())
        .timeout(Duration(milliseconds: step.timeoutMs));
    if (submitted.toString() == 'no-form') {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'No form or submit button on this page',
      ));
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final pageText = await _readPageText(step.timeoutMs);
    if (pageText != null && detectLoginFailure(pageText)) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.failed,
          'Login failed: the page reports wrong credentials',
        ),
        stop: AgentStopReason.loginFailed,
      );
    }
    if (_currentPageIsPayment()) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Submit landed on a payment page; the plan stops here',
        ),
        stop: AgentStopReason.paymentPage,
      );
    }
    return _StepOutcome(finish(
      BrowserStepStatus.completed,
      'Form submitted',
    ));
  }

  Future<_StepOutcome> _runScreenshot(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
  ) async {
    try {
      final bytes = await _engine
          .takeScreenshot()
          .timeout(Duration(milliseconds: step.timeoutMs));
      return _StepOutcome(finish(
        BrowserStepStatus.completed,
        'Screenshot captured (${bytes.length} bytes)',
        screenshotBase64: base64Encode(bytes),
      ));
    } on BrowserScreenshotUnsupported {
      // Honest fallback: no pixel data exists, so capture a DOM snapshot
      // and say so plainly in the result.
      final info = await _readPageInfo(step.timeoutMs);
      final text = info?['text'] as String? ?? '';
      return _StepOutcome(finish(
        BrowserStepStatus.completed,
        'Screenshot unavailable on this WebView build; '
        'captured a DOM snapshot instead',
        extractedText: text,
      ));
    }
  }

  Future<_StepOutcome> _runExtract(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
  ) async {
    final text = await _readPageText(step.timeoutMs);
    if (text == null) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'Could not read page text',
      ));
    }
    final trimmed = text.length > maxExtractChars
        ? text.substring(0, maxExtractChars)
        : text;
    return _StepOutcome(finish(
      BrowserStepStatus.completed,
      'Extracted ${trimmed.length} characters of page text',
      extractedText: trimmed,
    ));
  }

  Future<_StepOutcome> _runFillLogin(
    BrowserStep step,
    int index,
    BrowserStepResult Function(
      BrowserStepStatus status,
      String message, {
      String? screenshotBase64,
      String? extractedText,
    }) finish,
    BrowserApprovalCallback? onApprovalRequired,
  ) async {
    final currentUrl = _engine.currentUrlSync;
    if (currentUrl == null || currentUrl.isEmpty) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'No page loaded to fill a login into',
      ));
    }
    final approved = await _requestApproval(
      step,
      onApprovalRequired,
      'This fills the saved login for $currentUrl',
    );
    if (!approved) {
      return _StepOutcome(
        finish(
          BrowserStepStatus.refused,
          'Credential fill refused at approval',
        ),
        stop: AgentStopReason.refused,
      );
    }
    if (_vault == null) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'No credential vault is configured',
      ));
    }
    // The vault enforces exact-domain matching and payment-page refusal.
    final login = await _vault.getLoginForUrl(currentUrl);
    if (login == null) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'No saved login for this domain, or auto-fill is refused here',
      ));
    }
    final filledRaw = await _engine
        .evaluateJavaScript(
          fillLoginScript(login.username, login.password),
        )
        .timeout(Duration(milliseconds: step.timeoutMs));
    final filled = _parseJsonObject(filledRaw) ?? <String, dynamic>{};
    if (filled['usernameFilled'] != true &&
        filled['passwordFilled'] != true) {
      return _StepOutcome(finish(
        BrowserStepStatus.failed,
        'No login fields found on this page',
      ));
    }
    return _StepOutcome(finish(
      BrowserStepStatus.completed,
      'Filled the saved login for ${login.domain}',
    ));
  }

  /// Asks for approval; without a callback the step is refused.
  Future<bool> _requestApproval(
    BrowserStep step,
    BrowserApprovalCallback? onApprovalRequired,
    String reason,
  ) async {
    if (onApprovalRequired == null) return false;
    return onApprovalRequired(step, reason);
  }

  /// Reads the visible page text, or null when it cannot be read.
  Future<String?> _readPageText(int timeoutMs) async {
    try {
      final raw = await _engine
          .evaluateJavaScript(pageTextScript())
          .timeout(Duration(milliseconds: timeoutMs));
      if (raw == null) return null;
      return raw.toString();
    } catch (_) {
      return null;
    }
  }

  /// Reads the page info object (url, title, text snippet).
  Future<Map<String, dynamic>?> _readPageInfo(int timeoutMs) async {
    try {
      final raw = await _engine
          .evaluateJavaScript(pageInfoScript())
          .timeout(Duration(milliseconds: timeoutMs));
      return _parseJsonObject(raw);
    } catch (_) {
      return null;
    }
  }

  /// The block reason for the current page, or null when it is not blocked.
  String? _currentPageBlocked() {
    final current = _engine.currentUrlSync;
    if (current == null || current.isEmpty) return null;
    final verdict = DomainVerifier.verify(current);
    if (verdict.isBlocked) return verdict.reason ?? 'Blocked domain';
    return null;
  }

  bool _currentPageIsPayment() {
    final current = _engine.currentUrlSync;
    if (current == null || current.isEmpty) return false;
    final uri = Uri.tryParse(current);
    if (uri == null) return false;
    return PaymentPageDetector.isPaymentUrl(uri);
  }

  /// Parses a JS evaluation result into a JSON object. WebView returns
  /// strings for JSON.stringify results, but some platforms return a
  /// decoded map, so both are accepted.
  static Map<String, dynamic>? _parseJsonObject(Object? value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    if (value is String) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
