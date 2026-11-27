import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/models/browser_step.dart';
import 'package:openclaw/services/browser_control/browser_agent.dart';
import 'package:openclaw/services/browser_control/browser_engine.dart';
import 'package:openclaw/services/browser_control/credential_vault.dart';
import 'package:openclaw/services/browser_control/domain_verifier.dart';

class FakeSecureStorageBackend implements SecureStorageBackend {
  final Map<String, String> entries = {};

  @override
  Future<void> write({required String key, required String value}) async {
    entries[key] = value;
  }

  @override
  Future<String?> read({required String key}) async => entries[key];

  @override
  Future<void> delete({required String key}) async {
    entries.remove(key);
  }

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(entries);

  @override
  Future<void> deleteAll() async {
    entries.clear();
  }
}

/// Scriptable fake engine. JavaScript intent is detected by the OC_* marker
/// comments the agent puts in every script.
class FakeBrowserEngine implements BrowserEngineInterface {
  @override
  bool isReady = true;

  @override
  String? currentUrlSync = 'https://example.com/';

  @override
  String? currentTitleSync = 'Fake page';

  @override
  DomainVerdict? currentVerdict;

  Map<String, dynamic> clickElement = {
    'found': true,
    'tag': 'button',
    'href': '',
    'text': 'Show more',
    'type': 'button',
    'isLink': false,
    'isSubmit': false,
  };
  Map<String, dynamic> fieldInfo = {
    'found': true,
    'tag': 'input',
    'type': 'text',
    'name': 'query',
    'id': 'q',
    'autocomplete': '',
    'placeholder': 'Search',
  };
  String pageText = 'Welcome to the fake page';
  String submitResult = 'submitted-via-form';
  String clickResult = 'clicked';
  String typeResult = 'typed';
  Map<String, dynamic> fillResult = {
    'usernameFilled': true,
    'passwordFilled': true,
  };
  Uint8List? screenshotBytes;
  String? urlAfterClick;
  String? urlAfterSubmit;
  Duration navigateDelay = Duration.zero;

  final List<String> navigatedUrls = [];
  final List<String> evaluatedScripts = [];

  @override
  Future<void> navigate(String url) async {
    await Future<void>.delayed(navigateDelay);
    navigatedUrls.add(url);
    currentUrlSync = url;
  }

  @override
  Future<void> goBack() async {}

  @override
  Future<void> goForward() async {}

  @override
  Future<void> reload() async {}

  @override
  Future<void> runJavaScript(String script) async {
    evaluatedScripts.add(script);
  }

  @override
  Future<Object?> evaluateJavaScript(String script) async {
    evaluatedScripts.add(script);
    if (script.contains('OC_CLICK_INSPECT')) {
      return jsonEncode(clickElement);
    }
    if (script.contains('OC_CLICK')) {
      if (urlAfterClick != null) currentUrlSync = urlAfterClick;
      return clickResult;
    }
    if (script.contains('OC_FIELD_INSPECT')) {
      return jsonEncode(fieldInfo);
    }
    if (script.contains('OC_TYPE')) return typeResult;
    if (script.contains('OC_SUBMIT')) {
      if (urlAfterSubmit != null) currentUrlSync = urlAfterSubmit;
      return submitResult;
    }
    if (script.contains('OC_PAGE_TEXT')) return pageText;
    if (script.contains('OC_PAGE_INFO')) {
      return jsonEncode({
        'url': currentUrlSync ?? '',
        'title': currentTitleSync ?? '',
        'text': pageText,
      });
    }
    if (script.contains('OC_FILL_LOGIN')) return jsonEncode(fillResult);
    return '';
  }

  @override
  Future<Uint8List> takeScreenshot() async {
    if (screenshotBytes == null) throw BrowserScreenshotUnsupported();
    return screenshotBytes!;
  }

  @override
  Future<String?> get currentTitle async => currentTitleSync;

  @override
  Future<String?> get currentUrl async => currentUrlSync;

  @override
  Future<bool> get canGoBack async => false;

  @override
  Future<bool> get canGoForward async => false;
}

void main() {
  group('BrowserAgent.validatePlan', () {
    test('accepts a valid plan', () {
      final errors = BrowserAgent.validatePlan(
        const BrowserPlan(
          goal: 'test',
          steps: [
            BrowserStep.navigate('https://example.com'),
            BrowserStep.click(selector: '#go'),
            BrowserStep.typeInto('#q', 'hello'),
            BrowserStep.submit(),
            BrowserStep.wait(waitMs: 500),
            BrowserStep.screenshot(),
            BrowserStep.extract(),
            BrowserStep.fillLogin(),
          ],
        ),
      );
      expect(errors, isEmpty);
    });

    test('rejects an empty plan', () {
      final errors = BrowserAgent.validatePlan(
        const BrowserPlan(goal: 'test', steps: []),
      );
      expect(errors, contains('Plan has no steps'));
    });

    test('rejects steps missing required fields', () {
      final errors = BrowserAgent.validatePlan(
        const BrowserPlan(
          goal: 'test',
          steps: [
            BrowserStep(type: BrowserStepType.navigate),
            BrowserStep(type: BrowserStepType.click),
            BrowserStep(type: BrowserStepType.type, text: 'x'),
            BrowserStep(type: BrowserStepType.type, selector: '#q'),
            BrowserStep(type: BrowserStepType.wait, waitMs: -1),
            BrowserStep(
              type: BrowserStepType.navigate,
              url: 'https://example.com',
              timeoutMs: 0,
            ),
          ],
        ),
      );
      expect(errors.length, 6);
    });

    test('runPlan refuses an invalid plan', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(goal: 'test', steps: []),
      );
      expect(result.stopReason, AgentStopReason.agentError);
      expect(result.results, isEmpty);
      expect(result.summary, contains('Plan rejected'));
    });
  });

  group('BrowserAgent.planFromGoal', () {
    test('extracts a URL from the goal', () {
      final plan =
          BrowserAgent.planFromGoal('go to https://example.com/page');
      expect(plan.steps.length, 1);
      expect(plan.steps.first.type, BrowserStepType.navigate);
      expect(plan.steps.first.url, 'https://example.com/page');
    });

    test('adds https to a bare domain', () {
      final plan = BrowserAgent.planFromGoal('open example.com');
      expect(plan.steps.first.url, 'https://example.com');
    });

    test('turns a question into a search', () {
      final plan = BrowserAgent.planFromGoal('search for flutter news');
      expect(
        plan.steps.first.url,
        'https://duckduckgo.com/?q=flutter+news',
      );
    });

    test('empty goal yields an empty plan', () {
      final plan = BrowserAgent.planFromGoal('  ');
      expect(plan.steps, isEmpty);
    });
  });

  group('BrowserAgent static safety helpers', () {
    test('textLooksLikePaymentAction matches payment words only', () {
      expect(BrowserAgent.textLooksLikePaymentAction('Buy now'), isTrue);
      expect(BrowserAgent.textLooksLikePaymentAction('Pay now'), isTrue);
      expect(BrowserAgent.textLooksLikePaymentAction('Checkout'), isTrue);
      expect(
        BrowserAgent.textLooksLikePaymentAction('Place order'),
        isTrue,
      );
      expect(
        BrowserAgent.textLooksLikePaymentAction('Complete purchase'),
        isTrue,
      );
      expect(BrowserAgent.textLooksLikePaymentAction('Show more'), isFalse);
      expect(BrowserAgent.textLooksLikePaymentAction('PayPal'), isFalse);
      expect(
        BrowserAgent.textLooksLikePaymentAction('Continue with PayPal'),
        isFalse,
      );
      expect(BrowserAgent.textLooksLikePaymentAction('Display'), isFalse);
    });

    test('hrefLooksLikePayment matches payment paths', () {
      expect(
        BrowserAgent.hrefLooksLikePayment('/checkout?x=1'),
        isTrue,
      );
      expect(
        BrowserAgent.hrefLooksLikePayment('/products/1'),
        isFalse,
      );
    });

    test('fieldLooksLikePayment matches card fields', () {
      expect(
        BrowserAgent.fieldLooksLikePayment({
          'name': 'cardnumber',
          'type': 'text',
        }),
        isTrue,
      );
      expect(
        BrowserAgent.fieldLooksLikePayment({'autocomplete': 'cc-csc'}),
        isTrue,
      );
      expect(
        BrowserAgent.fieldLooksLikePayment({'placeholder': 'CVV'}),
        isTrue,
      );
      expect(
        BrowserAgent.fieldLooksLikePayment({'name': 'query'}),
        isFalse,
      );
      expect(
        BrowserAgent.fieldLooksLikePayment({'name': 'address'}),
        isFalse,
      );
    });

    test('clickNeedsApproval matches links, submits, actions', () {
      expect(BrowserAgent.clickNeedsApproval({'isLink': true}), isTrue);
      expect(BrowserAgent.clickNeedsApproval({'isSubmit': true}), isTrue);
      expect(
        BrowserAgent.clickNeedsApproval({'text': 'Sign in'}),
        isTrue,
      );
      expect(
        BrowserAgent.clickNeedsApproval({'text': 'Add to cart'}),
        isTrue,
      );
      expect(
        BrowserAgent.clickNeedsApproval({'text': 'Show more'}),
        isFalse,
      );
    });

    test('detectLoginFailure matches failure phrases', () {
      expect(
        BrowserAgent.detectLoginFailure('Incorrect password, try again'),
        isTrue,
      );
      expect(
        BrowserAgent.detectLoginFailure('Invalid credentials'),
        isTrue,
      );
      expect(
        BrowserAgent.detectLoginFailure('Welcome back!'),
        isFalse,
      );
    });

    test('escapeJsString keeps quotes inside the string', () {
      final literal = BrowserAgent.escapeJsString('a"b\\c\nd');
      expect(jsonDecode(literal), 'a"b\\c\nd');
    });
  });

  group('BrowserAgent navigate steps', () {
    test('navigates to a safe URL', () async {
      final engine = FakeBrowserEngine();
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'open',
          steps: [BrowserStep.navigate('https://example.com')],
        ),
      );
      expect(result.stopReason, AgentStopReason.completed);
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(engine.navigatedUrls, ['https://example.com']);
    });

    test('refuses a blocked domain and stops the plan', () async {
      final engine = FakeBrowserEngine();
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'open',
          steps: [
            BrowserStep.navigate('https://verify-seed-phrase.evil.example'),
            BrowserStep.extract(),
          ],
        ),
      );
      expect(result.stopReason, AgentStopReason.blockedDomain);
      expect(result.results.first.status, BrowserStepStatus.refused);
      expect(result.results[1].status, BrowserStepStatus.skipped);
      expect(engine.navigatedUrls, isEmpty);
    });

    test('refuses a javascript: URL and stops the plan', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'open',
          steps: [BrowserStep.navigate('javascript:alert(1)')],
        ),
      );
      expect(result.stopReason, AgentStopReason.blockedDomain);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });

    test('stops when navigation lands on a payment page', () async {
      final engine = FakeBrowserEngine();
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'open',
          steps: [BrowserStep.navigate('https://example.com/checkout')],
        ),
      );
      expect(result.stopReason, AgentStopReason.paymentPage);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });

    test('warns but proceeds on an http URL', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'open',
          steps: [BrowserStep.navigate('http://example.com')],
        ),
      );
      expect(result.stopReason, AgentStopReason.completed);
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(result.results.first.message, contains('warning'));
    });
  });

  group('BrowserAgent click steps', () {
    test('clicks a neutral button without approval', () async {
      final engine = FakeBrowserEngine();
      final agent = BrowserAgent(engine: engine);
      var approvals = 0;
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [BrowserStep.click(selector: '#more')],
        ),
        onApprovalRequired: (step, reason) async {
          approvals++;
          return true;
        },
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(approvals, 0);
    });

    test('a link click needs approval', () async {
      final engine = FakeBrowserEngine()
        ..clickElement = {
          'found': true,
          'tag': 'a',
          'href': 'https://example.com/next',
          'text': 'Next page',
          'type': '',
          'isLink': true,
          'isSubmit': false,
        };
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [BrowserStep.click(selector: 'a.next')],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
    });

    test('denied approval refuses the click and stops the plan', () async {
      final engine = FakeBrowserEngine()
        ..clickElement = {
          'found': true,
          'tag': 'a',
          'href': 'https://example.com/next',
          'text': 'Next page',
          'type': '',
          'isLink': true,
          'isSubmit': false,
        };
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [
            BrowserStep.click(selector: 'a.next'),
            BrowserStep.extract(),
          ],
        ),
        onApprovalRequired: (step, reason) async => false,
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
      expect(result.results[1].status, BrowserStepStatus.skipped);
      // The click script must never have run.
      final clicks = engine.evaluatedScripts.where(
        (script) =>
            script.contains('OC_CLICK') && !script.contains('INSPECT'),
      );
      expect(clicks, isEmpty);
    });

    test('without an approval callback, links are refused', () async {
      final engine = FakeBrowserEngine()
        ..clickElement = {
          'found': true,
          'tag': 'a',
          'href': 'https://example.com/next',
          'text': 'Next page',
          'type': '',
          'isLink': true,
          'isSubmit': false,
        };
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [BrowserStep.click(selector: 'a.next')],
        ),
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });

    test('a buy button is refused outright, no approval asked', () async {
      final engine = FakeBrowserEngine()
        ..clickElement = {
          'found': true,
          'tag': 'button',
          'href': '',
          'text': 'Buy now',
          'type': 'button',
          'isLink': false,
          'isSubmit': false,
        };
      final agent = BrowserAgent(engine: engine);
      var approvals = 0;
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [BrowserStep.click(text: 'Buy now')],
        ),
        onApprovalRequired: (step, reason) async {
          approvals++;
          return true;
        },
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
      expect(result.results.first.message, contains('no auto-payments'));
      expect(approvals, 0);
    });

    test('a checkout link is refused outright', () async {
      final engine = FakeBrowserEngine()
        ..clickElement = {
          'found': true,
          'tag': 'a',
          'href': '/checkout',
          'text': 'Proceed',
          'type': '',
          'isLink': true,
          'isSubmit': false,
        };
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [BrowserStep.click(selector: 'a.checkout')],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });

    test('a missing element fails the step without stopping', () async {
      final engine = FakeBrowserEngine()
        ..clickElement = {'found': false};
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [
            BrowserStep.click(selector: '#missing'),
            BrowserStep.extract(),
          ],
        ),
      );
      expect(result.stopReason, AgentStopReason.completed);
      expect(result.results.first.status, BrowserStepStatus.failed);
      expect(result.results[1].status, BrowserStepStatus.completed);
    });

    test('a click landing on a blocked domain stops the plan', () async {
      final engine = FakeBrowserEngine()
        ..urlAfterClick = 'https://verify-seed-phrase.evil.example';
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'click',
          steps: [BrowserStep.click(selector: '#more')],
        ),
      );
      expect(result.stopReason, AgentStopReason.blockedDomain);
    });
  });

  group('BrowserAgent type steps', () {
    test('types into a normal field', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'type',
          steps: [BrowserStep.typeInto('#q', 'hello world')],
        ),
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
      // Typed text must never appear in results (it may be a password).
      expect(result.results.first.message, isNot(contains('hello world')));
      expect(result.summary, isNot(contains('hello world')));
    });

    test('refuses to type into a card field', () async {
      final engine = FakeBrowserEngine()
        ..fieldInfo = {
          'found': true,
          'tag': 'input',
          'type': 'text',
          'name': 'cardnumber',
          'id': 'cc',
          'autocomplete': 'cc-number',
          'placeholder': 'Card number',
        };
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'type',
          steps: [BrowserStep.typeInto('#cc', '4111111111111111')],
        ),
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
      final types = engine.evaluatedScripts
          .where((script) => script.contains('OC_TYPE'));
      expect(types, isEmpty);
    });
  });

  group('BrowserAgent submit steps', () {
    test('submit needs approval and completes when approved', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'submit',
          steps: [BrowserStep.submit()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
    });

    test('submit without a callback is refused', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'submit',
          steps: [BrowserStep.submit()],
        ),
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });

    test('login failure after submit stops the plan', () async {
      final engine = FakeBrowserEngine()
        ..pageText = 'Incorrect password. Please try again.';
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'submit',
          steps: [BrowserStep.submit(), BrowserStep.extract()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.stopReason, AgentStopReason.loginFailed);
      expect(result.results.first.status, BrowserStepStatus.failed);
      expect(result.results[1].status, BrowserStepStatus.skipped);
    });

    test('submit on a payment page is refused', () async {
      final engine = FakeBrowserEngine()
        ..currentUrlSync = 'https://example.com/checkout';
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'submit',
          steps: [BrowserStep.submit()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.stopReason, AgentStopReason.paymentPage);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });
  });

  group('BrowserAgent fillLogin steps', () {
    late FakeSecureStorageBackend backend;
    late CredentialVault vault;

    setUp(() async {
      backend = FakeSecureStorageBackend();
      vault = CredentialVault(backend: backend);
      await vault.saveLogin(
        domain: 'example.com',
        username: 'user@example.com',
        password: 's3cret',
      );
    });

    test('fills a saved login after approval', () async {
      final engine = FakeBrowserEngine()
        ..currentUrlSync = 'https://example.com/login';
      final agent = BrowserAgent(engine: engine, vault: vault);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'login',
          steps: [BrowserStep.fillLogin()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(result.results.first.message, contains('example.com'));
      expect(result.summary, isNot(contains('s3cret')));
    });

    test('fill without approval is refused', () async {
      final engine = FakeBrowserEngine()
        ..currentUrlSync = 'https://example.com/login';
      final agent = BrowserAgent(engine: engine, vault: vault);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'login',
          steps: [BrowserStep.fillLogin()],
        ),
      );
      expect(result.stopReason, AgentStopReason.refused);
      expect(result.results.first.status, BrowserStepStatus.refused);
    });

    test('fill on a mismatched domain fails', () async {
      final engine = FakeBrowserEngine()
        ..currentUrlSync = 'https://evil-example.com/login';
      final agent = BrowserAgent(engine: engine, vault: vault);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'login',
          steps: [BrowserStep.fillLogin()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.results.first.status, BrowserStepStatus.failed);
    });

    test('fill on a payment page fails', () async {
      final engine = FakeBrowserEngine()
        ..currentUrlSync = 'https://example.com/checkout';
      final agent = BrowserAgent(engine: engine, vault: vault);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'login',
          steps: [BrowserStep.fillLogin()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.results.first.status, BrowserStepStatus.failed);
    });

    test('fill without a vault fails', () async {
      final engine = FakeBrowserEngine()
        ..currentUrlSync = 'https://example.com/login';
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'login',
          steps: [BrowserStep.fillLogin()],
        ),
        onApprovalRequired: (step, reason) async => true,
      );
      expect(result.results.first.status, BrowserStepStatus.failed);
    });
  });

  group('BrowserAgent screenshot and extract steps', () {
    test('screenshot with bytes returns base64', () async {
      final engine = FakeBrowserEngine()
        ..screenshotBytes = Uint8List.fromList([1, 2, 3, 4]);
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'shot',
          steps: [BrowserStep.screenshot()],
        ),
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(
        result.results.first.screenshotBase64,
        base64Encode([1, 2, 3, 4]),
      );
    });

    test('screenshot falls back to a DOM snapshot honestly', () async {
      final engine = FakeBrowserEngine()..pageText = 'Snapshot page text';
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'shot',
          steps: [BrowserStep.screenshot()],
        ),
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(result.results.first.screenshotBase64, isNull);
      expect(
        result.results.first.message,
        contains('DOM snapshot instead'),
      );
      expect(result.results.first.extractedText, 'Snapshot page text');
    });

    test('extract returns page text', () async {
      final engine = FakeBrowserEngine()..pageText = 'Hello extract';
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'extract',
          steps: [BrowserStep.extract()],
        ),
      );
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(result.results.first.extractedText, 'Hello extract');
    });

    test('extract truncates very long pages', () async {
      final engine = FakeBrowserEngine()
        ..pageText = 'x' * (BrowserAgent.maxExtractChars + 100);
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'extract',
          steps: [BrowserStep.extract()],
        ),
      );
      expect(
        result.results.first.extractedText!.length,
        BrowserAgent.maxExtractChars,
      );
    });
  });

  group('BrowserAgent step limit, timeout, and stop', () {
    test('step limit stops the plan and skips the rest', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'many',
          maxSteps: 2,
          steps: [
            BrowserStep.wait(waitMs: 1),
            BrowserStep.wait(waitMs: 1),
            BrowserStep.wait(waitMs: 1),
          ],
        ),
      );
      expect(result.stopReason, AgentStopReason.stepLimit);
      expect(result.results.length, 3);
      expect(result.results[0].status, BrowserStepStatus.completed);
      expect(result.results[1].status, BrowserStepStatus.completed);
      expect(result.results[2].status, BrowserStepStatus.skipped);
    });

    test('a timed-out step fails without stopping the plan', () async {
      final engine = FakeBrowserEngine()
        ..navigateDelay = const Duration(milliseconds: 100);
      final agent = BrowserAgent(engine: engine);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'timeout',
          steps: [
            BrowserStep(
              type: BrowserStepType.navigate,
              url: 'https://example.com',
              timeoutMs: 1,
            ),
            BrowserStep.extract(),
          ],
        ),
      );
      expect(result.stopReason, AgentStopReason.completed);
      expect(result.results.first.status, BrowserStepStatus.failed);
      expect(result.results.first.message, contains('timed out'));
      expect(result.results[1].status, BrowserStepStatus.completed);
    });

    test('stop() ends the plan after the current step', () async {
      final agent = BrowserAgent(engine: FakeBrowserEngine());
      final future = agent.runPlan(
        const BrowserPlan(
          goal: 'stop',
          steps: [
            BrowserStep.wait(waitMs: 200),
            BrowserStep.wait(waitMs: 1),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      agent.stop();
      final result = await future;
      expect(result.stopReason, AgentStopReason.userStopped);
      expect(result.results.first.status, BrowserStepStatus.completed);
      expect(result.results[1].status, BrowserStepStatus.skipped);
    });

    test('an engine that is not ready stops the plan', () async {
      final engine = FakeBrowserEngine()..isReady = false;
      // A not-ready engine throws StateError from navigate.
      final agent = BrowserAgent(engine: _ThrowingEngine());
      expect(engine.isReady, isFalse);
      final result = await agent.runPlan(
        const BrowserPlan(
          goal: 'err',
          steps: [BrowserStep.navigate('https://example.com')],
        ),
      );
      expect(result.stopReason, AgentStopReason.agentError);
      expect(result.results.first.status, BrowserStepStatus.failed);
    });
  });

  group('BrowserStep model JSON', () {
    test('round-trips through JSON', () {
      const step = BrowserStep(
        type: BrowserStepType.click,
        selector: '#go',
        text: 'Go',
        description: 'Click go',
        waitMs: 500,
        timeoutMs: 3000,
      );
      final restored = BrowserStep.fromJson(step.toJson());
      expect(restored.type, step.type);
      expect(restored.selector, step.selector);
      expect(restored.text, step.text);
      expect(restored.description, step.description);
      expect(restored.waitMs, step.waitMs);
      expect(restored.timeoutMs, step.timeoutMs);
    });

    test('plan round-trips through JSON', () {
      const plan = BrowserPlan(
        goal: 'g',
        maxSteps: 5,
        steps: [BrowserStep.navigate('https://example.com')],
      );
      final restored = BrowserPlan.fromJson(plan.toJson());
      expect(restored.goal, 'g');
      expect(restored.maxSteps, 5);
      expect(restored.steps.length, 1);
      expect(restored.steps.first.url, 'https://example.com');
    });
  });
}

/// An engine that throws StateError, simulating a dead WebView.
class _ThrowingEngine extends FakeBrowserEngine {
  @override
  Future<void> navigate(String url) async {
    throw StateError('WebView is gone');
  }
}
