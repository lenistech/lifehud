import 'dart:convert';
import 'dart:io';

import 'package:characters/characters.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/app_info.dart';
import '../../../core/storage/device_info_store.dart';
import '../../../core/storage/json_atomic_writer.dart';
import '../../../core/storage/lifehud_paths.dart';
import '../../../core/storage/task_config_store.dart';
import '../../../core/time/timezone_loader.dart';
import '../domain/cron_schedule.dart';
import '../domain/task_models.dart';
import '../domain/task_view_models.dart';
import '../domain/task_visibility.dart';
import 'task_change_signal.dart';

abstract class TaskRepository {
  Future<TaskDashboard> loadDashboard(DateTime reference);
  Future<List<CompletedTaskListItem>> loadHistory({int limit});
  Future<void> updateActiveNotes({
    required String taskId,
    required String notes,
  });
  Future<void> completeTask({required String taskId, String? completionUser});
  Future<void> updateHistoricalNotes({
    required String taskId,
    required String occurrenceId,
    required String notes,
  });
  Future<TaskListItem> createTask({
    required String label,
    String? description,
    required String timeZone,
    required ScheduleDefinition schedule,
    required DateTime initialDueDateUtc,
    bool requireNotesOnCompletion,
    int? noteMaxLength,
  });
  Future<EditableTask> loadEditableTask(String taskId);
  Future<void> updateTask({
    required String taskId,
    required String label,
    String? description,
    required String timeZone,
    required ScheduleDefinition schedule,
    required DateTime initialDueDateUtc,
    required bool requireNotesOnCompletion,
    int? noteMaxLength,
  });
}

class FileTaskRepository implements TaskRepository {
  FileTaskRepository({
    required LifeHudPaths paths,
    required DeviceInfo deviceInfo,
    TaskConfigStore? configStore,
    Uuid? uuid,
    TaskChangeSignal? changeSignal,
  }) : _paths = paths,
       _deviceInfo = deviceInfo,
       _configStore =
           configStore ?? TaskConfigStore(paths: paths, deviceInfo: deviceInfo),
       _uuid = uuid ?? const Uuid(),
       _changeSignal = changeSignal;

  final LifeHudPaths _paths;
  final DeviceInfo _deviceInfo;
  final TaskConfigStore _configStore;
  final Uuid _uuid;
  final TaskChangeSignal? _changeSignal;

  static const int _defaultNoteLength = 2000;

  @override
  Future<TaskDashboard> loadDashboard(DateTime reference) async {
    initializeTimeZonesIfNeeded();

    final envelope = await _configStore.loadOrCreate();
    final tasks = <TaskListItem>[];
    final warnings = <String>[];

    for (final task in envelope.tasks.where((t) => t.enabled)) {
      final occurrence = await _loadOrCreateActive(task, reference, warnings);
      final daysUntilDue = occurrence.dueAt.difference(reference).inDays;
      final calculator = TaskOpacityCalculator.defaultTiers(
        task.display.tierOverrides,
      );
      final opacity = calculator.opacityFor(
        reference: reference,
        dueAt: occurrence.dueAt,
      );
      final status = taskStatusFromString(occurrence.status);

      tasks.add(
        TaskListItem(
          taskId: task.id,
          label: task.label,
          description: task.description,
          dueAt: occurrence.dueAt,
          daysUntilDue: daysUntilDue,
          opacity: opacity,
          notes: occurrence.notes,
          status: status,
          requireNotesOnCompletion: task.notes.requireOnCompletion,
          noteMaxLength: task.notes.maxLength,
          upcomingOccurrences: _upcomingFromOccurrence(
            task: task,
            occurrence: occurrence,
            reference: reference,
          ),
        ),
      );
    }

    tasks.sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return TaskDashboard(
      reference: reference,
      tasks: tasks,
      warnings: warnings,
    );
  }

  @override
  Future<List<CompletedTaskListItem>> loadHistory({int limit = 50}) async {
    final envelope = await _configStore.loadOrCreate();
    final results = <CompletedTaskListItem>[];

    for (final task in envelope.tasks.where((t) => t.enabled)) {
      final taskDir = Directory(p.join(_paths.tasksDirectory.path, task.id));
      if (!await taskDir.exists()) continue;

      final monthDirs = taskDir.listSync().whereType<Directory>().where(
        (dir) => RegExp(r'^\d{4}-\d{2}$').hasMatch(p.basename(dir.path)),
      );

      for (final monthDir in monthDirs) {
        final files =
            monthDir
                .listSync()
                .whereType<File>()
                .where((file) => file.path.endsWith('.json'))
                .toList()
              ..sort((a, b) => b.path.compareTo(a.path));

        for (final file in files) {
          try {
            final jsonMap =
                jsonDecode(await file.readAsString()) as Map<String, dynamic>;
            final completed = CompletedTaskOccurrence.fromJson(jsonMap);
            results.add(
              CompletedTaskListItem(
                taskId: completed.taskId,
                occurrenceId: completed.occurrenceId,
                label: task.label,
                description: task.description,
                dueAt: completed.dueAt,
                completedAt: completed.completedAt,
                notes: completed.notes,
                noteMaxLength: task.notes.maxLength,
                upcomingOccurrences: _upcomingAfterReference(
                  task: task,
                  reference: DateTime.now().toUtc(),
                ),
              ),
            );
          } catch (_) {
            // Ignore malformed files.
          }
        }
      }
    }

    results.sort((a, b) => b.completedAt.compareTo(a.completedAt));
    if (results.length > limit) {
      return results.sublist(0, limit);
    }
    return results;
  }

  @override
  Future<TaskListItem> createTask({
    required String label,
    String? description,
    required String timeZone,
    required ScheduleDefinition schedule,
    required DateTime initialDueDateUtc,
    bool requireNotesOnCompletion = false,
    int? noteMaxLength,
  }) async {
    initializeTimeZonesIfNeeded();
    final now = DateTime.now().toUtc();
    final envelope = await _configStore.loadOrCreate();
    final id = _uuid.v7();
    final sanitizedLabel = label.trim().isEmpty
        ? 'Untitled Task'
        : label.trim();
    final slug = _slugify(sanitizedLabel, fallback: id.substring(0, 8));
    final sanitizedDescription = description?.trim() ?? '';
    final maxLength = noteMaxLength ?? _defaultNoteLength;

    final task = TaskDefinition(
      id: id,
      slug: slug,
      label: sanitizedLabel,
      description: sanitizedDescription,
      enabled: true,
      timeZone: timeZone,
      schedule: schedule,
      display: DisplayDefinition(tierOverrides: const []),
      notes: NotesDefinition(
        requireOnCompletion: requireNotesOnCompletion,
        maxLength: maxLength,
      ),
      metadata: TaskMetadata(
        createdAt: now,
        createdDeviceId: _deviceInfo.deviceId,
        updatedAt: now,
        updatedDeviceId: _deviceInfo.deviceId,
      ),
    );

    DateTime dueAt = initialDueDateUtc;
    if (schedule.type == ScheduleType.recurring) {
      try {
        if (dueAt.isBefore(now)) {
          dueAt = initialDueUtc(task, now);
        }
      } catch (_) {
        dueAt = initialDueUtc(task, now);
      }
    }

    final updatedEnvelope = TaskConfigEnvelope(
      version: envelope.version,
      generatedAt: now,
      generatedDeviceId: _deviceInfo.deviceId,
      tasks: [...envelope.tasks, task],
    );

    await _configStore.save(updatedEnvelope);
    _changeSignal?.notify();

    final occurrence = TaskOccurrence(
      taskId: task.id,
      occurrenceId: _uuid.v7(),
      status: 'pending',
      dueAt: dueAt,
      lastShownOpacity: 1.0,
      notes: '',
      history: OccurrenceHistory(
        createdAt: now,
        createdDeviceId: _deviceInfo.deviceId,
        generatedBy: 'create-task',
        generatedByDeviceId: _deviceInfo.deviceId,
        lastUpdatedAt: now,
        lastUpdatedDeviceId: _deviceInfo.deviceId,
      ),
    );

    final activeFile = await _resolveActiveFile(task.id);
    await writeJsonAtomically(target: activeFile, json: occurrence.toJson());
    _changeSignal?.notify();

    return TaskListItem(
      taskId: task.id,
      label: task.label,
      description: task.description,
      dueAt: dueAt,
      daysUntilDue: dueAt.difference(now).inDays,
      opacity: 1.0,
      notes: '',
      status: TaskStatus.pending,
      requireNotesOnCompletion: task.notes.requireOnCompletion,
      noteMaxLength: task.notes.maxLength,
      upcomingOccurrences: _upcomingFromOccurrence(
        task: task,
        occurrence: occurrence,
        reference: now,
      ),
    );
  }

  @override
  Future<EditableTask> loadEditableTask(String taskId) async {
    final envelope = await _configStore.loadOrCreate();
    final task = envelope.tasks.firstWhere(
      (element) => element.id == taskId,
      orElse: () => throw StateError('Task not found: $taskId'),
    );

    TaskOccurrence? occurrence;
    final activeFile = await _resolveActiveFile(taskId);
    if (await activeFile.exists()) {
      try {
        final map =
            jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>;
        occurrence = TaskOccurrence.fromJson(map);
      } catch (_) {
        occurrence = null;
      }
    }

    return EditableTask(definition: task, activeOccurrence: occurrence);
  }

  @override
  Future<void> updateTask({
    required String taskId,
    required String label,
    String? description,
    required String timeZone,
    required ScheduleDefinition schedule,
    required DateTime initialDueDateUtc,
    required bool requireNotesOnCompletion,
    int? noteMaxLength,
  }) async {
    initializeTimeZonesIfNeeded();
    final now = DateTime.now().toUtc();
    final envelope = await _configStore.loadOrCreate();
    final index = envelope.tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) {
      throw StateError('Task not found: $taskId');
    }

    final existing = envelope.tasks[index];
    final sanitizedLabel = label.trim().isEmpty
        ? 'Untitled Task'
        : label.trim();
    final sanitizedDescription = description?.trim() ?? '';
    final fallbackSlug = existing.slug.isNotEmpty
        ? existing.slug
        : (existing.id.length >= 8 ? existing.id.substring(0, 8) : existing.id);
    final slug = _slugify(sanitizedLabel, fallback: fallbackSlug);
    final maxLength =
        noteMaxLength ?? existing.notes.maxLength ?? _defaultNoteLength;

    final updatedTask = TaskDefinition(
      id: existing.id,
      slug: slug,
      label: sanitizedLabel,
      description: sanitizedDescription,
      enabled: existing.enabled,
      timeZone: timeZone,
      schedule: schedule,
      display: existing.display,
      notes: NotesDefinition(
        requireOnCompletion: requireNotesOnCompletion,
        maxLength: maxLength,
      ),
      metadata: TaskMetadata(
        createdAt: existing.metadata.createdAt,
        createdDeviceId: existing.metadata.createdDeviceId,
        updatedAt: now,
        updatedDeviceId: _deviceInfo.deviceId,
      ),
    );

    final tasks = [...envelope.tasks];
    tasks[index] = updatedTask;

    final updatedEnvelope = TaskConfigEnvelope(
      version: envelope.version,
      generatedAt: now,
      generatedDeviceId: _deviceInfo.deviceId,
      tasks: tasks,
    );

    await _configStore.save(updatedEnvelope);

    final activeFile = await _resolveActiveFile(taskId);
    TaskOccurrence? existingOccurrence;
    if (await activeFile.exists()) {
      try {
        final map =
            jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>;
        existingOccurrence = TaskOccurrence.fromJson(map);
      } catch (_) {
        existingOccurrence = null;
      }
    }

    final nextOccurrence = _buildUpdatedOccurrence(
      task: updatedTask,
      existing: existingOccurrence,
      initialDueCandidateUtc: initialDueDateUtc,
    );

    await writeJsonAtomically(
      target: activeFile,
      json: nextOccurrence.toJson(),
    );
    _changeSignal?.notify();
  }

  @override
  Future<void> updateActiveNotes({
    required String taskId,
    required String notes,
  }) async {
    final envelope = await _configStore.loadOrCreate();
    final task = envelope.tasks.firstWhere(
      (element) => element.id == taskId,
      orElse: () => throw StateError('Task not found: $taskId'),
    );
    _validateNoteLength(task.notes.maxLength, notes);

    final activeFile = await _resolveActiveFile(taskId);
    final occurrence = TaskOccurrence.fromJson(
      jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>,
    );
    final updated = TaskOccurrence(
      taskId: occurrence.taskId,
      occurrenceId: occurrence.occurrenceId,
      status: occurrence.status,
      dueAt: occurrence.dueAt,
      lastShownOpacity: occurrence.lastShownOpacity,
      notes: notes,
      history: OccurrenceHistory(
        createdAt: occurrence.history.createdAt,
        createdDeviceId: occurrence.history.createdDeviceId,
        generatedBy: occurrence.history.generatedBy,
        generatedByDeviceId: occurrence.history.generatedByDeviceId,
        lastUpdatedAt: DateTime.now().toUtc(),
        lastUpdatedDeviceId: _deviceInfo.deviceId,
      ),
    );

    await writeJsonAtomically(target: activeFile, json: updated.toJson());
    _changeSignal?.notify();
  }

  @override
  Future<void> completeTask({
    required String taskId,
    String? completionUser,
  }) async {
    initializeTimeZonesIfNeeded();
    final envelope = await _configStore.loadOrCreate();
    final task = envelope.tasks.firstWhere((element) => element.id == taskId);
    final activeFile = await _resolveActiveFile(taskId);
    final existing = TaskOccurrence.fromJson(
      jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>,
    );

    _validateNoteLength(task.notes.maxLength, existing.notes);

    if (task.notes.requireOnCompletion && existing.notes.trim().isEmpty) {
      throw StateError('Add completion notes before marking this task done.');
    }

    final completedAt = DateTime.now().toUtc();
    final historyEntry = CompletedTaskOccurrence(
      taskId: existing.taskId,
      occurrenceId: existing.occurrenceId,
      dueAt: existing.dueAt,
      completedAt: completedAt,
      completedDeviceId: _deviceInfo.deviceId,
      completionUser: completionUser,
      notes: existing.notes,
      opacityAtCompletion: existing.lastShownOpacity,
      generatedDeviceId: _deviceInfo.deviceId,
      metadata: TaskHistoryMetadata(
        generatedAt: existing.history.createdAt,
        generatedDeviceId: existing.history.createdDeviceId,
        carriedOverFrom: null,
        carriedOverDeviceId: null,
        appVersion: AppInfo.version,
      ),
    );

    await _writeHistoryEntry(taskId, historyEntry);

    final nextOccurrence = _generateNextOccurrence(task, existing, <String>[]);
    await writeJsonAtomically(
      target: activeFile,
      json: nextOccurrence.toJson(),
    );
  }

  @override
  Future<void> updateHistoricalNotes({
    required String taskId,
    required String occurrenceId,
    required String notes,
  }) async {
    final envelope = await _configStore.loadOrCreate();
    final task = envelope.tasks.firstWhere(
      (element) => element.id == taskId,
      orElse: () => throw StateError('Task not found: $taskId'),
    );
    _validateNoteLength(task.notes.maxLength, notes);

    final file = await _findHistoryFile(
      taskId: taskId,
      occurrenceId: occurrenceId,
    );
    if (file == null) {
      throw StateError(
        'History occurrence not found for $taskId/$occurrenceId',
      );
    }

    final existing = CompletedTaskOccurrence.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
    final updated = CompletedTaskOccurrence(
      taskId: existing.taskId,
      occurrenceId: existing.occurrenceId,
      dueAt: existing.dueAt,
      completedAt: existing.completedAt,
      completedDeviceId: existing.completedDeviceId,
      completionUser: existing.completionUser,
      notes: notes,
      opacityAtCompletion: existing.opacityAtCompletion,
      generatedDeviceId: existing.generatedDeviceId,
      metadata: existing.metadata,
    );

    await writeJsonAtomically(target: file, json: updated.toJson());
    _changeSignal?.notify();
  }

  void _validateNoteLength(int? maxLength, String notes) {
    if (maxLength == null) {
      return;
    }
    if (notes.characters.length > maxLength) {
      throw StateError('Notes must be at most $maxLength characters.');
    }
  }

  Future<TaskOccurrence> _loadOrCreateActive(
    TaskDefinition task,
    DateTime reference,
    List<String> warnings,
  ) async {
    final activeFile = await _resolveActiveFile(task.id);

    if (await activeFile.exists()) {
      final map =
          jsonDecode(await activeFile.readAsString()) as Map<String, dynamic>;
      return TaskOccurrence.fromJson(map);
    }

    final now = DateTime.now().toUtc();
    DateTime dueAt;
    try {
      dueAt = _initialDueAt(task, reference);
    } on FormatException catch (error) {
      warnings.add(
        'Task "${task.label}" has invalid schedule: ${error.message}.',
      );
      dueAt = reference;
    } on StateError catch (error) {
      warnings.add('Task "${task.label}" schedule error: ${error.message}.');
      dueAt = reference;
    }
    final occurrence = TaskOccurrence(
      taskId: task.id,
      occurrenceId: _uuid.v7(),
      status: 'pending',
      dueAt: dueAt,
      lastShownOpacity: 1.0,
      notes: '',
      history: OccurrenceHistory(
        createdAt: now,
        createdDeviceId: _deviceInfo.deviceId,
        generatedBy: 'bootstrap',
        generatedByDeviceId: _deviceInfo.deviceId,
        lastUpdatedAt: now,
        lastUpdatedDeviceId: _deviceInfo.deviceId,
      ),
    );

    await writeJsonAtomically(target: activeFile, json: occurrence.toJson());
    return occurrence;
  }

  Future<File> _resolveActiveFile(String taskId) async {
    final dir = Directory(p.join(_paths.tasksDirectory.path, taskId));
    await dir.create(recursive: true);
    return File(p.join(dir.path, 'active.json'));
  }

  DateTime _initialDueAt(TaskDefinition task, DateTime reference) {
    return initialDueUtc(task, reference);
  }

  TaskOccurrence _generateNextOccurrence(
    TaskDefinition task,
    TaskOccurrence previous,
    List<String> warnings,
  ) {
    final now = DateTime.now().toUtc();
    if (task.schedule.type == ScheduleType.recurring) {
      DateTime nextDue;
      try {
        nextDue = nextAfterOccurrenceUtc(task, previous);
      } on StateError catch (error) {
        warnings.add(
          'Task "${task.label}" exhausted schedule: ${error.message}.',
        );
        return TaskOccurrence(
          taskId: previous.taskId,
          occurrenceId: previous.occurrenceId,
          status: 'completed',
          dueAt: previous.dueAt,
          lastShownOpacity: previous.lastShownOpacity,
          notes: '',
          history: OccurrenceHistory(
            createdAt: previous.history.createdAt,
            createdDeviceId: previous.history.createdDeviceId,
            generatedBy: previous.history.generatedBy,
            generatedByDeviceId: previous.history.generatedByDeviceId,
            lastUpdatedAt: now,
            lastUpdatedDeviceId: _deviceInfo.deviceId,
          ),
        );
      }
      return TaskOccurrence(
        taskId: task.id,
        occurrenceId: _uuid.v7(),
        status: 'pending',
        dueAt: nextDue,
        lastShownOpacity: 1.0,
        notes: '',
        history: OccurrenceHistory(
          createdAt: now,
          createdDeviceId: _deviceInfo.deviceId,
          generatedBy: 'recurrence',
          generatedByDeviceId: _deviceInfo.deviceId,
          lastUpdatedAt: now,
          lastUpdatedDeviceId: _deviceInfo.deviceId,
        ),
      );
    }

    warnings.add('Task "${task.label}" has no further occurrences.');
    return TaskOccurrence(
      taskId: previous.taskId,
      occurrenceId: previous.occurrenceId,
      status: 'completed',
      dueAt: previous.dueAt,
      lastShownOpacity: previous.lastShownOpacity,
      notes: '',
      history: OccurrenceHistory(
        createdAt: previous.history.createdAt,
        createdDeviceId: previous.history.createdDeviceId,
        generatedBy: previous.history.generatedBy,
        generatedByDeviceId: previous.history.generatedByDeviceId,
        lastUpdatedAt: now,
        lastUpdatedDeviceId: _deviceInfo.deviceId,
      ),
    );
  }

  TaskOccurrence _buildUpdatedOccurrence({
    required TaskDefinition task,
    TaskOccurrence? existing,
    required DateTime initialDueCandidateUtc,
  }) {
    final now = DateTime.now().toUtc();
    DateTime dueAt = initialDueCandidateUtc;
    if (task.schedule.type == ScheduleType.single) {
      if (task.schedule.dueDate != null) {
        dueAt = task.schedule.dueDate!;
      }
    } else {
      try {
        if (dueAt.isBefore(now)) {
          dueAt = initialDueUtc(task, now);
        }
      } catch (_) {
        dueAt = initialDueUtc(task, now);
      }
    }

    final history = existing?.history;
    final updatedHistory = OccurrenceHistory(
      createdAt: history?.createdAt ?? now,
      createdDeviceId: history?.createdDeviceId ?? _deviceInfo.deviceId,
      generatedBy: history?.generatedBy ?? 'edit-task',
      generatedByDeviceId: history?.generatedByDeviceId ?? _deviceInfo.deviceId,
      lastUpdatedAt: now,
      lastUpdatedDeviceId: _deviceInfo.deviceId,
    );

    return TaskOccurrence(
      taskId: task.id,
      occurrenceId: existing?.occurrenceId ?? _uuid.v7(),
      status: existing?.status ?? 'pending',
      dueAt: dueAt,
      lastShownOpacity: existing?.lastShownOpacity ?? 1.0,
      notes: existing?.notes ?? '',
      history: updatedHistory,
    );
  }

  Future<void> _writeHistoryEntry(
    String taskId,
    CompletedTaskOccurrence occurrence,
  ) async {
    final completedAt = occurrence.completedAt.toUtc();
    final monthSegment =
        '${completedAt.year.toString().padLeft(4, '0')}-'
        '${completedAt.month.toString().padLeft(2, '0')}';
    final monthDir = Directory(
      p.join(_paths.tasksDirectory.path, taskId, monthSegment),
    );
    await monthDir.create(recursive: true);

    final fileName =
        '${completedAt.day.toString().padLeft(2, '0')}-'
        '${completedAt.hour.toString().padLeft(2, '0')}-'
        '${_uuid.v7()}.json';
    final file = File(p.join(monthDir.path, fileName));
    await writeJsonAtomically(target: file, json: occurrence.toJson());
  }

  Future<File?> _findHistoryFile({
    required String taskId,
    required String occurrenceId,
  }) async {
    final taskDir = Directory(p.join(_paths.tasksDirectory.path, taskId));
    if (!await taskDir.exists()) return null;

    await for (final entity in taskDir.list(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final jsonMap =
            jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
        if (jsonMap['occurrenceId'] == occurrenceId) {
          return entity;
        }
      } catch (_) {
        // ignore malformed entries
      }
    }
    return null;
  }

  List<DateTime> _upcomingFromOccurrence({
    required TaskDefinition task,
    required TaskOccurrence occurrence,
    required DateTime reference,
    int count = 3,
  }) {
    final results = <DateTime>[occurrence.dueAt];

    if (task.schedule.type != ScheduleType.recurring) {
      return results;
    }

    var tempOccurrence = occurrence;
    while (results.length < count) {
      try {
        final nextDue = nextAfterOccurrenceUtc(task, tempOccurrence);
        results.add(nextDue);
        tempOccurrence = TaskOccurrence(
          taskId: tempOccurrence.taskId,
          occurrenceId: tempOccurrence.occurrenceId,
          status: tempOccurrence.status,
          dueAt: nextDue,
          lastShownOpacity: tempOccurrence.lastShownOpacity,
          notes: tempOccurrence.notes,
          history: tempOccurrence.history,
        );
      } catch (_) {
        break;
      }
    }

    return results;
  }

  List<DateTime> _upcomingAfterReference({
    required TaskDefinition task,
    required DateTime reference,
    int count = 3,
  }) {
    if (task.schedule.type == ScheduleType.single) {
      final due = task.schedule.dueDate;
      if (due != null && due.isAfter(reference)) {
        return [due];
      }
      return const [];
    }

    final results = <DateTime>[];
    var cursor = reference;
    for (var i = 0; i < count; i++) {
      try {
        final next = nextCronOccurrenceUtc(
          cronExpression: task.schedule.cron ?? '0 0 * * *',
          timeZone: task.timeZone,
          referenceUtc: cursor,
          startDateUtc: task.schedule.startDate,
          endDateUtc: task.schedule.endDate,
          exceptionsUtc: task.schedule.exceptions,
          skipHolidays: task.schedule.skipHolidays,
        );
        results.add(next);
        cursor = next;
      } catch (_) {
        break;
      }
    }
    return results;
  }
}

String _slugify(String input, {required String fallback}) {
  final trimmed = input.trim().toLowerCase();
  if (trimmed.isEmpty) {
    return fallback;
  }
  final normalized = trimmed.replaceAll(RegExp(r'[^a-z0-9\s-]'), '');
  final collapsed = normalized.replaceAll(RegExp(r'\s+'), '-');
  final slug = collapsed.replaceAll(RegExp(r'-{2,}'), '-').trim();
  return slug.isEmpty ? fallback : slug;
}
