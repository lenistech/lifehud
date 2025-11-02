import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../features/tasks/domain/task_models.dart';
import 'device_info_store.dart';
import 'json_atomic_writer.dart';
import 'lifehud_paths.dart';

class TaskConfigStore {
  TaskConfigStore({required LifeHudPaths paths, required DeviceInfo deviceInfo})
    : _paths = paths,
      _deviceInfo = deviceInfo;

  final LifeHudPaths _paths;
  final DeviceInfo _deviceInfo;
  final _uuid = const Uuid();

  Future<TaskConfigEnvelope> loadOrCreate() async {
    final file = _paths.taskConfigFile;
    if (await file.exists()) {
      final raw = await file.readAsString();
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return TaskConfigEnvelope.fromJson(map);
    }

    final envelope = _seedEnvelope();
    await writeJsonAtomically(target: file, json: envelope.toJson());
    await _ensureSeedActiveFiles(envelope);
    return envelope;
  }

  Future<void> save(TaskConfigEnvelope envelope) async {
    await writeJsonAtomically(
      target: _paths.taskConfigFile,
      json: envelope.toJson(),
    );
  }

  TaskConfigEnvelope _seedEnvelope() {
    final now = DateTime.now().toUtc();
    final sampleTaskId = _uuid.v7();

    final task = TaskDefinition(
      id: sampleTaskId,
      slug: 'sample-task',
      label: 'Sample Task',
      description: 'Replace or edit in task-config.json',
      enabled: true,
      timeZone: 'UTC',
      schedule: const ScheduleDefinition(
        type: ScheduleType.single,
        dueDate: null,
        cron: '0 12 * * *',
        skipHolidays: false,
      ),
      display: DisplayDefinition(
        tierOverrides: const [
          OpacityTier(maxDaysUntilDue: 7, opacity: 0.85),
          OpacityTier(maxDaysUntilDue: 30, opacity: 0.65),
        ],
      ),
      notes: const NotesDefinition(requireOnCompletion: false, maxLength: 2000),
      metadata: TaskMetadata(
        createdAt: now,
        createdDeviceId: _deviceInfo.deviceId,
        updatedAt: now,
        updatedDeviceId: _deviceInfo.deviceId,
      ),
    );

    return TaskConfigEnvelope(
      version: '1.0',
      generatedAt: now,
      generatedDeviceId: _deviceInfo.deviceId,
      tasks: [task],
    );
  }

  Future<void> _ensureSeedActiveFiles(TaskConfigEnvelope envelope) async {
    await _paths.tasksDirectory.create(recursive: true);

    for (final task in envelope.tasks) {
      final dir = Directory(p.join(_paths.tasksDirectory.path, task.id));
      await dir.create(recursive: true);
      final activeFile = File(p.join(dir.path, 'active.json'));
      if (await activeFile.exists()) {
        continue;
      }

      final now = DateTime.now().toUtc();
      final occurrence = TaskOccurrence(
        taskId: task.id,
        occurrenceId: _uuid.v7(),
        status: 'pending',
        dueAt: now.add(const Duration(days: 1)),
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
    }
  }
}
