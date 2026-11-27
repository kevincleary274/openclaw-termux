import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openclaw/models/long_task.dart';
import 'package:openclaw/services/tasks/long_task_service.dart';

class FakeLongTaskStore implements LongTaskStore {
  final Map<String, LongTask> _tasks = {};

  @override
  Future<void> init() async {}

  @override
  Future<void> save(LongTask task) async {
    _tasks[task.id] = task;
  }

  @override
  Future<void> delete(String id) async {
    _tasks.remove(id);
  }

  @override
  Future<LongTask?> getById(String id) async => _tasks[id];

  @override
  Future<List<LongTask>> listAll() async {
    final list = _tasks.values.toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> deleteAll() async {
    _tasks.clear();
  }
}

class FakeShellRunner implements ShellRunner {
  final Map<String, ShellResult> scripted;
  final List<String> ran = [];

  FakeShellRunner({this.scripted = const {}});

  @override
  Future<ShellResult> run(String command) async {
    ran.add(command);
    return scripted[command] ??
        const ShellResult(exitCode: 0, stdout: 'ok');
  }
}

class FakeTaskNotifier implements TaskCompletionNotifier {
  final List<({int id, String title, String body})> shown = [];

  @override
  Future<void> init() async {}

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    shown.add((id: id, title: title, body: body));
  }
}

TaskStep _noteStep(String label, {String message = ''}) {
  return TaskStep(
    id: 'step-$label',
    label: label,
    kind: TaskStepKind.note,
    message: message,
  );
}

TaskStep _shellStep(String label, String command) {
  return TaskStep(
    id: 'step-$label',
    label: label,
    kind: TaskStepKind.shell,
    command: command,
  );
}

TaskStep _httpStep(String label, String url) {
  return TaskStep(
    id: 'step-$label',
    label: label,
    kind: TaskStepKind.http,
    url: url,
  );
}

TaskStep _waitStep(String label, int seconds) {
  return TaskStep(
    id: 'step-$label',
    label: label,
    kind: TaskStepKind.wait,
    waitSeconds: seconds,
  );
}

TaskStep _notifyStep(String label, String message) {
  return TaskStep(
    id: 'step-$label',
    label: label,
    kind: TaskStepKind.notification,
    message: message,
  );
}

LongTask _task(String name, List<TaskStep> steps) {
  final now = DateTime.now();
  return LongTask(
    id: 'task-$name',
    name: name,
    steps: steps,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('TaskWorker', () {
    late FakeLongTaskStore store;
    late FakeShellRunner shell;
    late FakeTaskNotifier notifier;

    setUp(() {
      store = FakeLongTaskStore();
      shell = FakeShellRunner();
      notifier = FakeTaskNotifier();
    });

    TaskWorker worker({http.Client? client}) {
      return TaskWorker(
        store: store,
        httpClient: client,
        shellRunner: shell,
        notifier: notifier,
      );
    }

    test('runs note steps sequentially to completion', () async {
      final task = _task('notes', [
        _noteStep('one', message: 'first'),
        _noteStep('two', message: 'second'),
      ]);
      final progress = <LongTask>[];
      final result = await worker().run(task, onProgress: progress.add);

      expect(result.status, LongTaskStatus.completed);
      expect(result.currentStepIndex, 2);
      expect(result.progressPercent, 100);
      expect(result.steps.every((s) => s.done), isTrue);
      expect(result.steps.first.result, 'first');
      expect(progress.length, greaterThanOrEqualTo(3));
      expect(notifier.shown.length, 1);
      expect(notifier.shown.first.title, 'notes');
    });

    test('executes shell steps and captures output', () async {
      shell = FakeShellRunner(
        scripted: {
          'echo hi': const ShellResult(exitCode: 0, stdout: 'hi\n'),
        },
      );
      final task = _task('shell', [_shellStep('echo', 'echo hi')]);
      final result = await worker().run(task);
      expect(result.status, LongTaskStatus.completed);
      expect(result.steps.first.result, contains('hi'));
      expect(shell.ran, ['echo hi']);
    });

    test('failing shell step fails the task and stops', () async {
      shell = FakeShellRunner(
        scripted: {
          'bad': const ShellResult(exitCode: 1, stderr: 'boom'),
        },
      );
      final task = _task('fail', [
        _shellStep('bad step', 'bad'),
        _noteStep('never runs'),
      ]);
      final result = await worker().run(task);
      expect(result.status, LongTaskStatus.failed);
      expect(result.errorMessage, contains('code 1'));
      expect(result.steps.first.done, isFalse);
      expect(result.steps.last.done, isFalse);
      expect(result.currentStepIndex, 0);
      expect(notifier.shown.length, 1);
      expect(notifier.shown.first.body, contains('failed'));
    });

    test('http step succeeds on 2xx and fails otherwise', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/ok') {
          return http.Response('{"hello": "world"}', 200);
        }
        return http.Response('nope', 404);
      });
      final okTask = _task('http-ok', [
        _httpStep('fetch', 'https://example.com/ok'),
      ]);
      final okResult = await worker(client: client).run(okTask);
      expect(okResult.status, LongTaskStatus.completed);
      expect(okResult.steps.first.result, contains('HTTP 200'));

      final badTask = _task('http-bad', [
        _httpStep('fetch', 'https://example.com/missing'),
      ]);
      final badResult = await worker(client: client).run(badTask);
      expect(badResult.status, LongTaskStatus.failed);
      expect(badResult.errorMessage, contains('404'));
    });

    test('wait step waits and completes', () async {
      final task = _task('wait', [_waitStep('short', 0)]);
      final result = await worker().run(task);
      expect(result.status, LongTaskStatus.completed);
      expect(result.steps.first.result, 'Waited 0s');
    });

    test('notification step posts a notification', () async {
      final task = _task('notify', [
        _notifyStep('ping', 'hello from task'),
      ]);
      final result = await worker().run(task);
      expect(result.status, LongTaskStatus.completed);
      // One for the step, one for completion.
      expect(notifier.shown.length, 2);
      expect(notifier.shown.first.body, 'hello from task');
    });

    test('pause between steps preserves progress for resume', () async {
      final w = worker();
      final task = _task('pausable', [
        _waitStep('long wait', 2),
        _noteStep('after'),
      ]);
      // Request pause while the wait step is running.
      Future<void>.delayed(const Duration(milliseconds: 300), w.requestPause);
      final paused = await w.run(task);
      expect(paused.status, LongTaskStatus.paused);
      expect(paused.currentStepIndex, 0);
      // The interrupted wait step is not marked done.
      expect(paused.steps.first.done, isFalse);

      // Resume with a fresh worker finishes the task.
      final resumed = await worker().run(paused);
      expect(resumed.status, LongTaskStatus.completed);
      expect(resumed.steps.every((s) => s.done), isTrue);
    });

    test('cancel stops the task', () async {
      final w = worker();
      final task = _task('cancellable', [
        _waitStep('long wait', 2),
        _noteStep('after'),
      ]);
      Future<void>.delayed(const Duration(milliseconds: 300), w.requestCancel);
      final result = await w.run(task);
      expect(result.status, LongTaskStatus.cancelled);
      expect(result.currentStepIndex, 0);
      expect(result.steps.last.done, isFalse);
    });

    test('state is persisted after every step', () async {
      final task = _task('persist', [
        _noteStep('one'),
        _noteStep('two'),
      ]);
      await worker().run(task);
      final stored = await store.getById('task-persist');
      expect(stored, isNotNull);
      expect(stored!.status, LongTaskStatus.completed);
      expect(stored.log.length, 3);
    });

    test('second concurrent run throws', () async {
      final w = worker();
      final task = _task('busy', [_waitStep('wait', 2)]);
      final first = w.run(task);
      await expectLater(
        w.run(task),
        throwsStateError,
      );
      w.requestCancel();
      await first;
    });

    test('shell step with empty command fails', () async {
      final task = _task('empty-cmd', [_shellStep('empty', '  ')]);
      final result = await worker().run(task);
      expect(result.status, LongTaskStatus.failed);
      expect(result.errorMessage, contains('no command'));
    });

    test('http step with invalid URL fails', () async {
      final task = _task('bad-url', [_httpStep('bad', 'not a url ://')]);
      final result = await worker().run(task);
      expect(result.status, LongTaskStatus.failed);
    });
  });

  group('LongTaskService', () {
    late FakeLongTaskStore store;
    late LongTaskService service;

    setUp(() {
      store = FakeLongTaskStore();
      service = LongTaskService(
        store: store,
        worker: TaskWorker(
          store: store,
          shellRunner: FakeShellRunner(),
          notifier: FakeTaskNotifier(),
          httpClient: MockClient(
            (request) async => http.Response('{}', 200),
          ),
        ),
      );
    });

    test('createFromPlan persists a pending task', () async {
      final task = await service.createFromPlan(
        TaskPlan(name: 'Plan', steps: [_noteStep('one')]),
      );
      expect(task.status, LongTaskStatus.pending);
      expect((await service.listAll()).length, 1);
    });

    test('createFromPlan rejects invalid plans', () async {
      await expectLater(
        service.createFromPlan(const TaskPlan(name: '  ', steps: [])),
        throwsArgumentError,
      );
      await expectLater(
        service.createFromPlan(
          const TaskPlan(name: 'No steps', steps: []),
        ),
        throwsArgumentError,
      );
    });

    test('start runs a pending task to completion', () async {
      final task = await service.createFromPlan(
        TaskPlan(name: 'Run me', steps: [_noteStep('one')]),
      );
      final result = await service.start(task.id);
      expect(result.status, LongTaskStatus.completed);
    });

    test('start rejects finished tasks', () async {
      final task = await service.createFromPlan(
        TaskPlan(name: 'Run me', steps: [_noteStep('one')]),
      );
      await service.start(task.id);
      await expectLater(service.start(task.id), throwsStateError);
    });

    test('abandon cancels a paused task', () async {
      final task = await service.createFromPlan(
        TaskPlan(name: 'Abandon', steps: [_noteStep('one')]),
      );
      await store.save(task.copyWith(status: LongTaskStatus.paused));
      await service.abandon(task.id);
      final fetched = await service.get(task.id);
      expect(fetched!.status, LongTaskStatus.cancelled);
    });

    test('remove refuses a running task', () async {
      final task = await service.createFromPlan(
        TaskPlan(name: 'Busy', steps: [_noteStep('one')]),
      );
      await store.save(task.copyWith(status: LongTaskStatus.running));
      await expectLater(service.remove(task.id), throwsStateError);
    });

    test('restoreInterrupted pauses tasks left running', () async {
      final now = DateTime.now();
      await store.save(
        LongTask(
          id: 'interrupted',
          name: 'Interrupted',
          status: LongTaskStatus.running,
          steps: [_noteStep('one')],
          createdAt: now,
          updatedAt: now,
        ),
      );
      await store.save(
        LongTask(
          id: 'done',
          name: 'Done',
          status: LongTaskStatus.completed,
          steps: [_noteStep('one')],
          createdAt: now,
          updatedAt: now,
        ),
      );
      final recovered = await service.restoreInterrupted();
      expect(recovered, 1);
      final task = await store.getById('interrupted');
      expect(task!.status, LongTaskStatus.paused);
      expect(task.log.last, contains('App restarted'));
      final done = await store.getById('done');
      expect(done!.status, LongTaskStatus.completed);
    });
  });

  group('JsonFileLongTaskStore', () {
    test('persists a task across instances', () async {
      final dir = await Directory.systemTemp.createTemp('tasks_test');
      try {
        final storeA = JsonFileLongTaskStore(directory: dir);
        await storeA.init();
        final now = DateTime.now();
        final task = LongTask(
          id: 'persisted',
          name: 'Persisted',
          status: LongTaskStatus.paused,
          steps: [
            const TaskStep(
              id: 's1',
              label: 'one',
              kind: TaskStepKind.shell,
              command: 'echo hi',
              done: true,
              result: 'hi',
            ),
            const TaskStep(
              id: 's2',
              label: 'two',
              kind: TaskStepKind.note,
              message: 'later',
            ),
          ],
          currentStepIndex: 1,
          log: const ['first step done'],
          createdAt: now,
          updatedAt: now,
        );
        await storeA.save(task);

        final storeB = JsonFileLongTaskStore(directory: dir);
        final fetched = await storeB.getById('persisted');
        expect(fetched, isNotNull);
        expect(fetched!.name, 'Persisted');
        expect(fetched.status, LongTaskStatus.paused);
        expect(fetched.currentStepIndex, 1);
        expect(fetched.steps.length, 2);
        expect(fetched.steps.first.done, isTrue);
        expect(fetched.steps.first.result, 'hi');
        expect(fetched.steps.last.kind, TaskStepKind.note);
        expect(fetched.log, ['first step done']);

        expect((await storeB.listAll()).length, 1);
        await storeB.delete('persisted');
        expect(await storeB.getById('persisted'), isNull);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('LongTask model', () {
    test('progressPercent from done steps', () {
      final now = DateTime.now();
      final task = LongTask(
        id: 't',
        name: 'T',
        steps: [
          const TaskStep(id: 'a', label: 'a', done: true),
          const TaskStep(id: 'b', label: 'b'),
          const TaskStep(id: 'c', label: 'c'),
          const TaskStep(id: 'd', label: 'd', done: true),
        ],
        createdAt: now,
        updatedAt: now,
      );
      expect(task.progressPercent, 50);
    });

    test('isActive and isFinished', () {
      final now = DateTime.now();
      LongTask withStatus(LongTaskStatus status) => LongTask(
            id: 't',
            name: 'T',
            status: status,
            createdAt: now,
            updatedAt: now,
          );
      expect(withStatus(LongTaskStatus.running).isActive, isTrue);
      expect(withStatus(LongTaskStatus.paused).isActive, isTrue);
      expect(withStatus(LongTaskStatus.pending).isActive, isFalse);
      expect(withStatus(LongTaskStatus.completed).isFinished, isTrue);
      expect(withStatus(LongTaskStatus.failed).isFinished, isTrue);
      expect(withStatus(LongTaskStatus.cancelled).isFinished, isTrue);
      expect(withStatus(LongTaskStatus.running).isFinished, isFalse);
    });

    test('TaskPlan validity', () {
      expect(
        const TaskPlan(name: 'x', steps: [
          TaskStep(id: '1', label: 'one'),
        ]).isValid,
        isTrue,
      );
      expect(const TaskPlan(name: 'x', steps: []).isValid, isFalse);
      expect(
        const TaskPlan(name: ' ', steps: [
          TaskStep(id: '1', label: 'one'),
        ]).isValid,
        isFalse,
      );
    });
  });
}
