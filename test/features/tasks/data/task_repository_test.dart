import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifehud/core/app_info.dart';
import 'package:lifehud/core/storage/device_info_store.dart';
import 'package:lifehud/core/storage/lifehud_paths.dart';
import 'package:lifehud/core/storage/task_config_store.dart';
import 'package:lifehud/core/time/timezone_loader.dart';
import 'package:lifehud/features/tasks/data/task_repository.dart';
import 'package:lifehud/features/tasks/domain/task_models.dart';
import 'package:path/path.dart' as p;

void main() {
  setUpAll(() {
    initializeTimeZonesIfNeeded();
  });

  group('FileTaskRepository', () {
    test('completes task and archives occurrence', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifehud_repo_test',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      final deviceInfo = await DeviceInfoStore(
        paths: paths,
      ).loadOrCreate(appVersion: AppInfo.version);
      final configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      final repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );

      final dashboard = await repository.loadDashboard(DateTime.now().toUtc());
      expect(dashboard.tasks, hasLength(1));
      final taskId = dashboard.tasks.first.taskId;
      // Upcoming list should be available (may be empty for single tasks due today).
      expect(dashboard.tasks.first.upcomingOccurrences, isNotNull);

      await repository.updateActiveNotes(
        taskId: taskId,
        notes: 'Prep complete',
      );
      await repository.completeTask(taskId: taskId);

      final history = await repository.loadHistory(limit: 10);
      expect(history, hasLength(1));
      expect(history.first.notes, 'Prep complete');
      expect(history.first.upcomingOccurrences, isNotNull);

      final refreshed = await repository.loadDashboard(DateTime.now().toUtc());
      expect(refreshed.dueToday, isEmpty);
    });

    test('loadEditableTask and updateTask rewrite configuration', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifehud_edit_task',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      final deviceInfo = await DeviceInfoStore(
        paths: paths,
      ).loadOrCreate(appVersion: AppInfo.version);
      final configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      final repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );

      final now = DateTime.now().toUtc();
      final initialDue = now.add(const Duration(days: 1));
      final initialSchedule = ScheduleDefinition(
        type: ScheduleType.single,
        dueDate: initialDue,
        startDate: initialDue,
        endDate: null,
        cron: null,
        skipHolidays: false,
        exceptions: const [],
      );

      final created = await repository.createTask(
        label: 'Test Task',
        description: 'Original description',
        timeZone: 'UTC',
        schedule: initialSchedule,
        initialDueDateUtc: initialDue,
        requireNotesOnCompletion: false,
        noteMaxLength: 900,
      );

      final editable = await repository.loadEditableTask(created.taskId);
      expect(editable.definition.label, 'Test Task');
      expect(editable.activeOccurrence, isNotNull);

      final updatedDue = now.add(const Duration(days: 3));
      final updatedSchedule = ScheduleDefinition(
        type: ScheduleType.single,
        dueDate: updatedDue,
        startDate: updatedDue,
        endDate: null,
        cron: null,
        skipHolidays: false,
        exceptions: const [],
      );

      await repository.updateTask(
        taskId: created.taskId,
        label: 'Updated Task',
        description: 'Updated description',
        timeZone: 'America/New_York',
        schedule: updatedSchedule,
        initialDueDateUtc: updatedDue,
        requireNotesOnCompletion: true,
        noteMaxLength: 1200,
      );

      final after = await repository.loadEditableTask(created.taskId);
      expect(after.definition.label, 'Updated Task');
      expect(after.definition.description, 'Updated description');
      expect(after.definition.timeZone, 'America/New_York');
      expect(after.definition.notes.requireOnCompletion, isTrue);
      expect(after.definition.notes.maxLength, 1200);
      expect(after.definition.schedule.dueDate, updatedDue);
      expect(
        after.definition.metadata.updatedAt.isAfter(
          editable.definition.metadata.updatedAt,
        ),
        isTrue,
      );

      final occurrence = after.activeOccurrence;
      expect(occurrence, isNotNull);
      expect(occurrence!.dueAt.toUtc(), updatedDue);

      final envelope = await configStore.loadOrCreate();
      final stored = envelope.tasks.firstWhere(
        (task) => task.id == created.taskId,
      );
      expect(stored.label, 'Updated Task');
      expect(stored.notes.requireOnCompletion, isTrue);
      expect(stored.notes.maxLength, 1200);
    });

    test('requires notes before completion when configured', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifehud_require_notes',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      final deviceInfo = await DeviceInfoStore(
        paths: paths,
      ).loadOrCreate(appVersion: AppInfo.version);
      final configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      final repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );

      final dashboard = await repository.loadDashboard(DateTime.now().toUtc());
      final taskId = dashboard.tasks.first.taskId;

      final envelope = await configStore.loadOrCreate();
      final original = envelope.tasks.first;
      final updatedTask = TaskDefinition(
        id: original.id,
        slug: original.slug,
        label: original.label,
        description: original.description,
        enabled: original.enabled,
        timeZone: original.timeZone,
        schedule: original.schedule,
        display: original.display,
        notes: NotesDefinition(
          requireOnCompletion: true,
          maxLength: original.notes.maxLength,
        ),
        metadata: original.metadata,
      );

      await configStore.save(
        TaskConfigEnvelope(
          version: envelope.version,
          generatedAt: DateTime.now().toUtc(),
          generatedDeviceId: envelope.generatedDeviceId,
          tasks: [updatedTask],
        ),
      );

      await expectLater(
        () => repository.completeTask(taskId: taskId),
        throwsStateError,
      );

      await repository.updateActiveNotes(taskId: taskId, notes: 'Added notes');
      await repository.completeTask(taskId: taskId);
      final history = await repository.loadHistory(limit: 5);
      expect(history, isNotEmpty);
    });

    test('enforces note max length for active and historical notes', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifehud_note_limit',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      final deviceInfo = await DeviceInfoStore(
        paths: paths,
      ).loadOrCreate(appVersion: AppInfo.version);
      final configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      final repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );

      final dashboard = await repository.loadDashboard(DateTime.now().toUtc());
      final taskId = dashboard.tasks.first.taskId;

      final originalEnvelope = await configStore.loadOrCreate();
      final baseTask = originalEnvelope.tasks.first;
      final limitedTask = TaskDefinition(
        id: baseTask.id,
        slug: baseTask.slug,
        label: baseTask.label,
        description: baseTask.description,
        enabled: baseTask.enabled,
        timeZone: baseTask.timeZone,
        schedule: baseTask.schedule,
        display: baseTask.display,
        notes: const NotesDefinition(requireOnCompletion: false, maxLength: 5),
        metadata: baseTask.metadata,
      );

      await configStore.save(
        TaskConfigEnvelope(
          version: originalEnvelope.version,
          generatedAt: DateTime.now().toUtc(),
          generatedDeviceId: originalEnvelope.generatedDeviceId,
          tasks: [limitedTask],
        ),
      );

      await expectLater(
        () => repository.updateActiveNotes(taskId: taskId, notes: 'toolong'),
        throwsStateError,
      );

      await repository.updateActiveNotes(taskId: taskId, notes: 'short');
      await repository.completeTask(taskId: taskId);

      final history = await repository.loadHistory(limit: 5);
      expect(history, hasLength(1));

      await expectLater(
        () => repository.updateHistoricalNotes(
          taskId: taskId,
          occurrenceId: history.first.occurrenceId,
          notes: 'another toolong',
        ),
        throwsStateError,
      );
    });

    test('completeTask rejects legacy overflow notes', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifehud_legacy_overflow',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      final deviceInfo = await DeviceInfoStore(
        paths: paths,
      ).loadOrCreate(appVersion: AppInfo.version);
      final configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      final repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );

      final dashboard = await repository.loadDashboard(DateTime.now().toUtc());
      final taskId = dashboard.tasks.first.taskId;

      final envelope = await configStore.loadOrCreate();
      final task = envelope.tasks.first;
      final limitedTask = TaskDefinition(
        id: task.id,
        slug: task.slug,
        label: task.label,
        description: task.description,
        enabled: task.enabled,
        timeZone: task.timeZone,
        schedule: task.schedule,
        display: task.display,
        notes: const NotesDefinition(requireOnCompletion: false, maxLength: 5),
        metadata: task.metadata,
      );

      await configStore.save(
        TaskConfigEnvelope(
          version: envelope.version,
          generatedAt: DateTime.now().toUtc(),
          generatedDeviceId: envelope.generatedDeviceId,
          tasks: [limitedTask],
        ),
      );

      final activeFile = File(
        p.join(paths.tasksDirectory.path, taskId, 'active.json'),
      );
      final activeJson =
          jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>;
      activeJson['notes'] = 'overly long note';
      await activeFile.writeAsString(jsonEncode(activeJson));

      await expectLater(
        () => repository.completeTask(taskId: taskId),
        throwsStateError,
      );
    });

    test(
      'createTask adds single occurrence entry and seeds active file',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'lifehud_create_task',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
        final deviceInfo = await DeviceInfoStore(
          paths: paths,
        ).loadOrCreate(appVersion: AppInfo.version);
        final configStore = TaskConfigStore(
          paths: paths,
          deviceInfo: deviceInfo,
        );
        final repository = FileTaskRepository(
          paths: paths,
          deviceInfo: deviceInfo,
          configStore: configStore,
        );

        final dueAt = DateTime.utc(2025, 12, 25, 15, 30);
        final schedule = ScheduleDefinition(
          type: ScheduleType.single,
          dueDate: dueAt,
          startDate: dueAt,
          endDate: null,
          cron: null,
          skipHolidays: false,
          exceptions: const [],
        );
        final created = await repository.createTask(
          label: 'Holiday Prep',
          description: 'Buy gifts and prep dinner',
          timeZone: 'UTC',
          schedule: schedule,
          initialDueDateUtc: dueAt,
          requireNotesOnCompletion: true,
          noteMaxLength: 1200,
        );

        expect(created.label, 'Holiday Prep');
        expect(created.requireNotesOnCompletion, isTrue);
        expect(created.noteMaxLength, 1200);

        final envelope = await configStore.loadOrCreate();
        final task = envelope.tasks.singleWhere(
          (task) => task.id == created.taskId,
        );
        expect(task.label, 'Holiday Prep');
        expect(task.timeZone, 'UTC');
        expect(task.notes.requireOnCompletion, isTrue);
        expect(task.notes.maxLength, 1200);

        final activeFile = File(
          p.join(paths.tasksDirectory.path, task.id, 'active.json'),
        );
        expect(await activeFile.exists(), isTrue);

        final dashboard = await repository.loadDashboard(
          DateTime.now().toUtc(),
        );
        expect(dashboard.tasks.any((item) => item.taskId == task.id), isTrue);
      },
    );

    test('createTask stores recurring presets', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lifehud_create_recurring',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      final deviceInfo = await DeviceInfoStore(
        paths: paths,
      ).loadOrCreate(appVersion: AppInfo.version);
      final configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      final repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );

      final initialDue = DateTime.utc(2025, 11, 5, 14, 0);
      final schedule = ScheduleDefinition(
        type: ScheduleType.recurring,
        cron: '0 14 * * 3',
        dueDate: null,
        startDate: initialDue,
        endDate: null,
        skipHolidays: false,
        exceptions: const [],
      );

      final created = await repository.createTask(
        label: 'Weekly Review',
        description: 'Team status review',
        timeZone: 'America/Chicago',
        schedule: schedule,
        initialDueDateUtc: initialDue,
        requireNotesOnCompletion: false,
        noteMaxLength: null,
      );

      expect(created.label, 'Weekly Review');
      expect(created.dueAt, initialDue);
      expect(created.upcomingOccurrences, isNotEmpty);

      final envelope = await configStore.loadOrCreate();
      final task = envelope.tasks.singleWhere(
        (task) => task.id == created.taskId,
      );
      expect(task.schedule.type, ScheduleType.recurring);
      expect(task.schedule.cron, '0 14 * * 3');
      expect(task.timeZone, 'America/Chicago');
    });
  });
}
