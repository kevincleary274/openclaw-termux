import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openclaw/services/notifications/notification_listener_service.dart';

CapturedNotification notification({
  String packageName = 'com.whatsapp',
  String title = 'Mum',
  String text = 'Dinner at 7?',
}) {
  return CapturedNotification(
    packageName: packageName,
    title: title,
    text: text,
    postedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NotificationRule.matches', () {
    test('a rule with no filters matches everything', () {
      const rule = NotificationRule(id: '1', name: 'all');
      expect(rule.matches(notification()), isTrue);
    });

    test('package filter matches exactly', () {
      const rule = NotificationRule(
        id: '1',
        name: 'wa',
        packageFilter: 'com.whatsapp',
      );
      expect(rule.matches(notification()), isTrue);
      expect(
        rule.matches(notification(packageName: 'com.telegram')),
        isFalse,
      );
    });

    test('title filter is a case-insensitive substring match', () {
      const rule = NotificationRule(
        id: '1',
        name: 'mum',
        titleContains: 'mum',
      );
      expect(rule.matches(notification(title: 'Mum')), isTrue);
      expect(rule.matches(notification(title: 'MUMMY')), isTrue);
      expect(rule.matches(notification(title: 'Dad')), isFalse);
    });

    test('text filter is a case-insensitive substring match', () {
      const rule = NotificationRule(
        id: '1',
        name: 'dinner',
        textContains: 'DINNER',
      );
      expect(rule.matches(notification()), isTrue);
      expect(
        rule.matches(notification(text: 'Lunch at 12?')),
        isFalse,
      );
    });

    test('filters combine with AND', () {
      const rule = NotificationRule(
        id: '1',
        name: 'combo',
        packageFilter: 'com.whatsapp',
        titleContains: 'mum',
        textContains: 'dinner',
      );
      expect(rule.matches(notification()), isTrue);
      expect(
        rule.matches(notification(text: 'Lunch at 12?')),
        isFalse,
      );
      expect(
        rule.matches(notification(title: 'Dad')),
        isFalse,
      );
      expect(
        rule.matches(notification(packageName: 'com.telegram')),
        isFalse,
      );
    });

    test('empty filter strings match everything', () {
      const rule = NotificationRule(
        id: '1',
        name: 'empty',
        packageFilter: '',
        titleContains: '',
        textContains: '',
      );
      expect(rule.matches(notification()), isTrue);
    });
  });

  group('NotificationRule serialization', () {
    test('toMap/fromMap round-trips', () {
      const rule = NotificationRule(
        id: 'r1',
        name: 'Dinner from Mum',
        packageFilter: 'com.whatsapp',
        titleContains: 'Mum',
        textContains: 'dinner',
        action: NotificationRuleAction.triggerWorkflow,
        workflowHook: 'dinner-plans',
      );
      final restored = NotificationRule.fromMap(rule.toMap());
      expect(restored.id, 'r1');
      expect(restored.name, 'Dinner from Mum');
      expect(restored.packageFilter, 'com.whatsapp');
      expect(restored.titleContains, 'Mum');
      expect(restored.textContains, 'dinner');
      expect(restored.action, NotificationRuleAction.triggerWorkflow);
      expect(restored.workflowHook, 'dinner-plans');
    });

    test('unknown action falls back to log', () {
      final rule = NotificationRule.fromMap({
        'id': 'r1',
        'name': 'weird',
        'action': 'explode',
      });
      expect(rule.action, NotificationRuleAction.log);
    });
  });

  group('NotificationRuleEngine.match', () {
    test('returns only the matching rules', () {
      const rules = [
        NotificationRule(id: '1', name: 'wa', packageFilter: 'com.whatsapp'),
        NotificationRule(id: '2', name: 'tg', packageFilter: 'com.telegram'),
        NotificationRule(id: '3', name: 'dinner', textContains: 'dinner'),
      ];
      final matched = NotificationRuleEngine.match(notification(), rules);
      expect(matched.map((r) => r.id), ['1', '3']);
    });

    test('no rules means no matches', () {
      expect(
        NotificationRuleEngine.match(notification(), []),
        isEmpty,
      );
    });
  });

  group('NotificationListenerService.evaluate', () {
    test('log actions land in the action log', () async {
      final service = NotificationListenerService();
      await service.addRule(
        const NotificationRule(id: '1', name: 'log wa'),
      );
      final matched = service.evaluate(notification());
      expect(matched.length, 1);
      expect(service.actionLog.length, 1);
      expect(service.actionLog.first.rule.id, '1');
      service.dispose();
    });

    test('showNote actions call onNote', () async {
      final service = NotificationListenerService();
      await service.addRule(
        const NotificationRule(
          id: '1',
          name: 'note',
          action: NotificationRuleAction.showNote,
        ),
      );
      NotificationRule? notedRule;
      CapturedNotification? notedNotification;
      service.onNote = (rule, n) {
        notedRule = rule;
        notedNotification = n;
      };
      service.evaluate(notification());
      expect(notedRule?.id, '1');
      expect(notedNotification?.title, 'Mum');
      service.dispose();
    });

    test('triggerWorkflow actions call the hook callback', () async {
      final service = NotificationListenerService();
      await service.addRule(
        const NotificationRule(
          id: '1',
          name: 'hook',
          action: NotificationRuleAction.triggerWorkflow,
          workflowHook: 'dinner-plans',
        ),
      );
      String? firedHook;
      service.onWorkflowTrigger = (hook, n) async {
        firedHook = hook;
      };
      service.evaluate(notification());
      // The hook fires unawaited; let the microtask run.
      await Future<void>.delayed(Duration.zero);
      expect(firedHook, 'dinner-plans');
      service.dispose();
    });

    test('triggerWorkflow without a hook name does nothing', () async {
      final service = NotificationListenerService();
      await service.addRule(
        const NotificationRule(
          id: '1',
          name: 'hookless',
          action: NotificationRuleAction.triggerWorkflow,
        ),
      );
      var called = false;
      service.onWorkflowTrigger = (hook, n) async {
        called = true;
      };
      service.evaluate(notification());
      await Future<void>.delayed(Duration.zero);
      expect(called, isFalse);
      service.dispose();
    });

    test('non-matching notifications fire nothing', () async {
      final service = NotificationListenerService();
      await service.addRule(
        const NotificationRule(
          id: '1',
          name: 'tg only',
          packageFilter: 'com.telegram',
        ),
      );
      final matched = service.evaluate(notification());
      expect(matched, isEmpty);
      expect(service.actionLog, isEmpty);
      service.dispose();
    });

    test('rules persist across service instances', () async {
      final first = NotificationListenerService();
      await first.addRule(
        const NotificationRule(id: '1', name: 'saved'),
      );
      first.dispose();

      final second = NotificationListenerService();
      await second.loadRules();
      expect(second.rules.map((r) => r.id), ['1']);
      second.dispose();
    });

    test('removeRule deletes a rule', () async {
      final service = NotificationListenerService();
      await service.addRule(
        const NotificationRule(id: '1', name: 'gone'),
      );
      await service.removeRule('1');
      expect(service.rules, isEmpty);
      service.dispose();
    });
  });
}
