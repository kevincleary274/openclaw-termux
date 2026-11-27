import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/models/scheduled_job.dart';
import 'package:openclaw/services/scheduler/scheduled_jobs_service.dart';

class FakeJobStore implements ScheduledJobStore {
  final Map<String, ScheduledJob> _jobs = {};

  @override
  Future<void> init() async {}

  @override
  Future<void> save(ScheduledJob job) async {
    _jobs[job.id] = job;
  }

  @override
  Future<void> delete(String id) async {
    _jobs.remove(id);
  }

  @override
  Future<ScheduledJob?> getById(String id) async => _jobs[id];

  @override
  Future<List<ScheduledJob>> listAll() async {
    final list = _jobs.values.toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> deleteAll() async {
    _jobs.clear();
  }
}

class FakeBackend implements JobSchedulerBackend {
  final Set<String> oneOffJobs = {};
  final Set<String> periodicJobs = {};
  final List<String> cancelled = [];
  bool initialized = false;

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  Future<void> registerOneOff(ScheduledJob job) async {
    oneOffJobs.add(job.id);
  }

  @override
  Future<void> registerPeriodic(ScheduledJob job) async {
    periodicJobs.add(job.id);
  }

  @override
  Future<void> cancel(String jobId) async {
    cancelled.add(jobId);
    oneOffJobs.remove(jobId);
    periodicJobs.remove(jobId);
  }

  @override
  Future<void> cancelAll() async {
    cancelled.addAll(oneOffJobs);
    cancelled.addAll(periodicJobs);
    oneOffJobs.clear();
    periodicJobs.clear();
  }
}

class FakeNotifier implements JobNotifier {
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

ScheduledJob _job({
  String name = 'Job',
  ScheduledJobKind kind = ScheduledJobKind.notification,
  String title = 'T',
  String body = 'B',
  String payload = '',
  bool isPeriodic = false,
  Duration? interval,
  DateTime? runAt,
}) {
  return ScheduledJob(
    id: 'job-${DateTime.now().microsecondsSinceEpoch}',
    name: name,
    kind: kind,
    title: title,
    body: body,
    payload: payload,
    isPeriodic: isPeriodic,
    interval: interval,
    runAt: runAt,
    createdAt: DateTime.now(),
  );
}

void main() {
  late FakeJobStore store;
  late FakeBackend backend;
  late FakeNotifier notifier;
  late ScheduledJobsService service;

  setUp(() {
    store = FakeJobStore();
    backend = FakeBackend();
    notifier = FakeNotifier();
    service = ScheduledJobsService(
      store: store,
      backend: backend,
      notifier: notifier,
    );
  });

  test('init initializes the backend', () async {
    await service.init();
    expect(backend.initialized, isTrue);
  });

  test('validate rejects empty name', () {
    expect(
      () => ScheduledJobsService.validate(
        _job(name: '  ', runAt: DateTime.now().add(const Duration(hours: 1))),
      ),
      throwsA(isA<JobValidationError>()),
    );
  });

  test('validate rejects periodic interval under 15 minutes', () {
    expect(
      () => ScheduledJobsService.validate(
        _job(
          isPeriodic: true,
          interval: const Duration(minutes: 14),
        ),
      ),
      throwsA(
        isA<JobValidationError>().having(
          (e) => e.messageKey,
          'messageKey',
          'intervalTooShort',
        ),
      ),
    );
  });

  test('validate accepts exactly 15 minutes', () {
    ScheduledJobsService.validate(
      _job(isPeriodic: true, interval: const Duration(minutes: 15)),
    );
  });

  test('validate rejects periodic job without interval', () {
    expect(
      () => ScheduledJobsService.validate(
        _job(isPeriodic: true, interval: null),
      ),
      throwsA(isA<JobValidationError>()),
    );
  });

  test('validate rejects one-off job in the past', () {
    expect(
      () => ScheduledJobsService.validate(
        _job(runAt: DateTime.now().subtract(const Duration(minutes: 1))),
      ),
      throwsA(
        isA<JobValidationError>().having(
          (e) => e.messageKey,
          'messageKey',
          'runAtPast',
        ),
      ),
    );
  });

  test('validate rejects one-off job without runAt', () {
    expect(
      () => ScheduledJobsService.validate(_job(runAt: null)),
      throwsA(isA<JobValidationError>()),
    );
  });

  test('validate rejects notification job with no title or body', () {
    expect(
      () => ScheduledJobsService.validate(
        _job(
          title: '',
          body: '  ',
          runAt: DateTime.now().add(const Duration(hours: 1)),
        ),
      ),
      throwsA(isA<JobValidationError>()),
    );
  });

  test('validate rejects gateway command job with empty payload', () {
    expect(
      () => ScheduledJobsService.validate(
        _job(
          kind: ScheduledJobKind.gatewayCommand,
          payload: '  ',
          runAt: DateTime.now().add(const Duration(hours: 1)),
        ),
      ),
      throwsA(isA<JobValidationError>()),
    );
  });

  test('create persists and registers a one-off job', () async {
    await service.init();
    final job = await service.create(
      name: 'Remind me',
      title: 'Hi',
      body: 'Hello',
      runAt: DateTime.now().add(const Duration(hours: 2)),
    );
    expect(job.id, isNotEmpty);
    expect(backend.oneOffJobs, contains(job.id));
    expect(backend.periodicJobs, isEmpty);
    expect(await service.get(job.id), isNotNull);
  });

  test('create persists and registers a periodic job', () async {
    await service.init();
    final job = await service.create(
      name: 'Hourly ping',
      title: 'Ping',
      body: 'Ping body',
      isPeriodic: true,
      interval: const Duration(hours: 1),
    );
    expect(backend.periodicJobs, contains(job.id));
    expect(backend.oneOffJobs, isEmpty);
  });

  test('create with invalid input throws and registers nothing', () async {
    await service.init();
    await expectLater(
      service.create(
        name: 'Bad',
        title: 'T',
        body: 'B',
        isPeriodic: true,
        interval: const Duration(minutes: 5),
      ),
      throwsA(isA<JobValidationError>()),
    );
    expect(backend.periodicJobs, isEmpty);
    expect(await service.listAll(), isEmpty);
  });

  test('update cancels the old registration and re-registers', () async {
    await service.init();
    final job = await service.create(
      name: 'Job',
      title: 'T',
      body: 'B',
      runAt: DateTime.now().add(const Duration(hours: 1)),
    );
    backend.cancelled.clear();
    await service.update(job.copyWith(name: 'Renamed'));
    expect(backend.cancelled, contains(job.id));
    expect(backend.oneOffJobs, contains(job.id));
    final fetched = await service.get(job.id);
    expect(fetched!.name, 'Renamed');
  });

  test('remove cancels and deletes', () async {
    await service.init();
    final job = await service.create(
      name: 'Job',
      title: 'T',
      body: 'B',
      runAt: DateTime.now().add(const Duration(hours: 1)),
    );
    await service.remove(job.id);
    expect(backend.cancelled, contains(job.id));
    expect(await service.get(job.id), isNull);
  });

  test('setEnabled false cancels, true re-registers', () async {
    await service.init();
    final job = await service.create(
      name: 'Job',
      title: 'T',
      body: 'B',
      isPeriodic: true,
      interval: const Duration(minutes: 30),
    );
    await service.setEnabled(job, false);
    expect(backend.periodicJobs, isNot(contains(job.id)));
    final disabled = await service.get(job.id);
    expect(disabled!.enabled, isFalse);

    await service.setEnabled(disabled, true);
    expect(backend.periodicJobs, contains(job.id));
  });

  test('markRan records lastRunAt', () async {
    await service.init();
    final job = await service.create(
      name: 'Job',
      title: 'T',
      body: 'B',
      runAt: DateTime.now().add(const Duration(hours: 1)),
    );
    expect(job.lastRunAt, isNull);
    await service.markRan(job.id);
    final fetched = await service.get(job.id);
    expect(fetched!.lastRunAt, isNotNull);
  });

  test('nextRunAt is runAt for one-off jobs', () {
    final runAt = DateTime.now().add(const Duration(hours: 3));
    final job = _job(runAt: runAt);
    expect(job.nextRunAt, runAt);
  });

  test('nextRunAt is lastRunAt + interval for periodic jobs', () {
    final lastRun = DateTime(2026, 11, 16, 10, 0);
    final job = _job(
      isPeriodic: true,
      interval: const Duration(minutes: 30),
    ).copyWith(lastRunAt: lastRun);
    expect(job.nextRunAt, DateTime(2026, 11, 16, 10, 30));
  });

  test('workmanager input round-trip preserves fields', () {
    final job = _job(
      name: 'Cmd job',
      kind: ScheduledJobKind.gatewayCommand,
      payload: 'status',
    );
    final input = job.toWorkmanagerInput();
    final restored = ScheduledJob.fromWorkmanagerInput(
      input,
      createdAt: DateTime.now(),
    );
    expect(restored.id, job.id);
    expect(restored.name, 'Cmd job');
    expect(restored.kind, ScheduledJobKind.gatewayCommand);
    expect(restored.payload, 'status');
  });

  test('ScheduledJob map round-trip', () {
    final now = DateTime.now();
    final job = ScheduledJob(
      id: 'j1',
      name: 'N',
      kind: ScheduledJobKind.workflowNote,
      payload: 'note text',
      isPeriodic: true,
      interval: const Duration(minutes: 45),
      enabled: false,
      createdAt: now,
    );
    final restored = ScheduledJob.fromMap(job.toMap());
    expect(restored.id, 'j1');
    expect(restored.kind, ScheduledJobKind.workflowNote);
    expect(restored.isPeriodic, isTrue);
    expect(restored.interval, const Duration(minutes: 45));
    expect(restored.enabled, isFalse);
  });

  test('JsonFileScheduledJobStore persists across instances', () async {
    final dir = await Directory.systemTemp.createTemp('jobs_test');
    try {
      final storeA = JsonFileScheduledJobStore(directory: dir);
      await storeA.init();
      final job = _job(
        name: 'Persisted',
        runAt: DateTime.now().add(const Duration(hours: 1)),
      );
      await storeA.save(job);

      final storeB = JsonFileScheduledJobStore(directory: dir);
      final fetched = await storeB.getById(job.id);
      expect(fetched, isNotNull);
      expect(fetched!.name, 'Persisted');

      await storeB.delete(job.id);
      expect(await storeB.getById(job.id), isNull);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('JsonFileScheduledJobStore tolerates corrupt file', () async {
    final dir = await Directory.systemTemp.createTemp('jobs_corrupt');
    try {
      final file = File(
        '${dir.path}/${JsonFileScheduledJobStore.fileName}',
      );
      await file.writeAsString('this is not json');
      final store = JsonFileScheduledJobStore(directory: dir);
      expect(await store.listAll(), isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
