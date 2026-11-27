/// The kinds of steps an agent browsing plan can contain.
enum BrowserStepType {
  /// Load a URL in the current tab.
  navigate,

  /// Click an element, found by CSS selector or by visible text.
  click,

  /// Type text into an element found by CSS selector.
  type,

  /// Submit the nearest form (or press Enter in the focused field).
  submit,

  /// Wait a fixed number of milliseconds.
  wait,

  /// Capture a screenshot of the current page.
  screenshot,

  /// Extract the visible text of the current page.
  extract,

  /// Fill the login form with the saved login for the current domain.
  /// Always requires approval, and only runs after exact-domain verification.
  fillLogin,
}

/// One step of an agent browsing plan.
class BrowserStep {
  /// What the step does.
  final BrowserStepType type;

  /// CSS selector for click/type steps.
  final String? selector;

  /// Visible text to match for click steps (used when [selector] is null).
  final String? text;

  /// URL for navigate steps.
  final String? url;

  /// Human-readable description shown in the approval prompt and results.
  final String? description;

  /// How long to wait, for wait steps. Defaults to 1000 ms.
  final int waitMs;

  /// Per-step timeout in milliseconds. Defaults to 15000 ms.
  final int timeoutMs;

  const BrowserStep({
    required this.type,
    this.selector,
    this.text,
    this.url,
    this.description,
    this.waitMs = 1000,
    this.timeoutMs = 15000,
  });

  const BrowserStep.navigate(String url, {String? description})
      : this(type: BrowserStepType.navigate, url: url, description: description);

  const BrowserStep.click({String? selector, String? text, String? description})
      : this(
          type: BrowserStepType.click,
          selector: selector,
          text: text,
          description: description,
        );

  const BrowserStep.typeInto(String selector, String text,
      {String? description})
      : this(
          type: BrowserStepType.type,
          selector: selector,
          text: text,
          description: description,
        );

  const BrowserStep.submit({String? description})
      : this(type: BrowserStepType.submit, description: description);

  const BrowserStep.wait({int waitMs = 1000, String? description})
      : this(
          type: BrowserStepType.wait,
          waitMs: waitMs,
          description: description,
        );

  const BrowserStep.screenshot({String? description})
      : this(type: BrowserStepType.screenshot, description: description);

  const BrowserStep.extract({String? description})
      : this(type: BrowserStepType.extract, description: description);

  const BrowserStep.fillLogin({String? description})
      : this(type: BrowserStepType.fillLogin, description: description);

  /// Short label used by the UI and the approval prompt.
  String get label {
    final detail = description ??
        (url ?? text ?? selector ?? type.name);
    return '${type.name}: $detail';
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'type': type.name,
      if (selector != null) 'selector': selector,
      if (text != null) 'text': text,
      if (url != null) 'url': url,
      if (description != null) 'description': description,
      'waitMs': waitMs,
      'timeoutMs': timeoutMs,
    };
  }

  factory BrowserStep.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? 'navigate';
    final type = BrowserStepType.values.firstWhere(
      (entry) => entry.name == rawType,
      orElse: () => BrowserStepType.navigate,
    );
    return BrowserStep(
      type: type,
      selector: json['selector'] as String?,
      text: json['text'] as String?,
      url: json['url'] as String?,
      description: json['description'] as String?,
      waitMs: json['waitMs'] as int? ?? 1000,
      timeoutMs: json['timeoutMs'] as int? ?? 15000,
    );
  }
}

/// Outcome of a single executed step.
enum BrowserStepStatus {
  /// The step ran to completion.
  completed,

  /// The step was refused by a safety rule (payment, blocked domain, ...).
  refused,

  /// The step failed (element not found, timeout, engine error, ...).
  failed,

  /// The step was skipped because the plan stopped early.
  skipped,
}

/// The recorded result of one executed step.
class BrowserStepResult {
  final int stepIndex;
  final BrowserStepType type;
  final BrowserStepStatus status;
  final String message;
  final String? screenshotBase64;
  final String? extractedText;
  final int durationMs;

  const BrowserStepResult({
    required this.stepIndex,
    required this.type,
    required this.status,
    required this.message,
    this.screenshotBase64,
    this.extractedText,
    this.durationMs = 0,
  });

  bool get isOk => status == BrowserStepStatus.completed;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'stepIndex': stepIndex,
      'type': type.name,
      'status': status.name,
      'message': message,
      if (screenshotBase64 != null) 'screenshotBase64': screenshotBase64,
      if (extractedText != null) 'extractedText': extractedText,
      'durationMs': durationMs,
    };
  }
}

/// Why a plan stopped before running every step.
enum AgentStopReason {
  /// Every step ran.
  completed,

  /// A step targeted a blocked or suspicious domain.
  blockedDomain,

  /// The browser landed on a payment/checkout page.
  paymentPage,

  /// A login attempt failed (wrong credentials or similar signal).
  loginFailed,

  /// The plan hit the step limit.
  stepLimit,

  /// The user rejected an approval prompt, or a step was refused.
  refused,

  /// The user stopped the run.
  userStopped,

  /// The engine reported an error.
  agentError,
}

/// A list of steps plus the goal they serve.
class BrowserPlan {
  final String goal;
  final List<BrowserStep> steps;

  /// Maximum steps to run. Defaults to 30.
  final int maxSteps;

  const BrowserPlan({
    required this.goal,
    required this.steps,
    this.maxSteps = 30,
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'goal': goal,
      'maxSteps': maxSteps,
      'steps': steps.map((step) => step.toJson()).toList(),
    };
  }

  factory BrowserPlan.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'];
    final steps = rawSteps is List
        ? rawSteps
            .whereType<Map<String, dynamic>>()
            .map(BrowserStep.fromJson)
            .toList()
        : <BrowserStep>[];
    return BrowserPlan(
      goal: json['goal'] as String? ?? '',
      steps: steps,
      maxSteps: json['maxSteps'] as int? ?? 30,
    );
  }
}

/// The full result of running a plan.
class BrowserPlanResult {
  final String goal;
  final List<BrowserStepResult> results;
  final AgentStopReason stopReason;
  final String summary;
  final DateTime startedAt;
  final DateTime finishedAt;

  const BrowserPlanResult({
    required this.goal,
    required this.results,
    required this.stopReason,
    required this.summary,
    required this.startedAt,
    required this.finishedAt,
  });

  int get completedCount => results
      .where((result) => result.status == BrowserStepStatus.completed)
      .length;
  int get refusedCount => results
      .where((result) => result.status == BrowserStepStatus.refused)
      .length;
  int get failedCount => results
      .where((result) => result.status == BrowserStepStatus.failed)
      .length;

  bool get allOk => stopReason == AgentStopReason.completed && failedCount == 0;

  Duration get elapsed => finishedAt.difference(startedAt);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'goal': goal,
      'stopReason': stopReason.name,
      'summary': summary,
      'startedAt': startedAt.toIso8601String(),
      'finishedAt': finishedAt.toIso8601String(),
      'results': results.map((result) => result.toJson()).toList(),
    };
  }
}
