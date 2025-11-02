import 'dart:convert';

class TaskConfigEnvelope {
  TaskConfigEnvelope({
    required this.version,
    required this.generatedAt,
    required this.generatedDeviceId,
    required this.tasks,
  });

  final String version;
  final DateTime generatedAt;
  final String generatedDeviceId;
  final List<TaskDefinition> tasks;

  Map<String, dynamic> toJson() => {
    'version': version,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'generatedDeviceId': generatedDeviceId,
    'tasks': tasks.map((task) => task.toJson()).toList(),
  };

  static TaskConfigEnvelope fromJson(Map<String, dynamic> json) =>
      TaskConfigEnvelope(
        version: json['version'] as String? ?? '1.0',
        generatedAt: DateTime.parse(json['generatedAt'] as String).toUtc(),
        generatedDeviceId: json['generatedDeviceId'] as String? ?? 'unknown',
        tasks: (json['tasks'] as List<dynamic>? ?? [])
            .map(
              (taskJson) =>
                  TaskDefinition.fromJson(taskJson as Map<String, dynamic>),
            )
            .toList(),
      );
}

class TaskDefinition {
  TaskDefinition({
    required this.id,
    required this.slug,
    required this.label,
    required this.description,
    required this.enabled,
    required this.timeZone,
    required this.schedule,
    required this.display,
    required this.notes,
    required this.metadata,
  });

  final String id;
  final String slug;
  final String label;
  final String description;
  final bool enabled;
  final String timeZone;
  final ScheduleDefinition schedule;
  final DisplayDefinition display;
  final NotesDefinition notes;
  final TaskMetadata metadata;

  Map<String, dynamic> toJson() => {
    'id': id,
    'slug': slug,
    'label': label,
    'description': description,
    'enabled': enabled,
    'timeZone': timeZone,
    'schedule': schedule.toJson(),
    'display': display.toJson(),
    'notes': notes.toJson(),
    'metadata': metadata.toJson(),
  };

  static TaskDefinition fromJson(Map<String, dynamic> json) => TaskDefinition(
    id: json['id'] as String,
    slug: json['slug'] as String? ?? json['id'] as String,
    label: json['label'] as String? ?? 'Task',
    description: json['description'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    timeZone: json['timeZone'] as String? ?? 'UTC',
    schedule: ScheduleDefinition.fromJson(
      json['schedule'] as Map<String, dynamic>? ?? const {},
    ),
    display: DisplayDefinition.fromJson(
      json['display'] as Map<String, dynamic>? ?? const {},
    ),
    notes: NotesDefinition.fromJson(
      json['notes'] as Map<String, dynamic>? ?? const {},
    ),
    metadata: TaskMetadata.fromJson(
      json['metadata'] as Map<String, dynamic>? ?? const {},
    ),
  );
}

class EditableTask {
  EditableTask({required this.definition, this.activeOccurrence});

  final TaskDefinition definition;
  final TaskOccurrence? activeOccurrence;
}

class ScheduleDefinition {
  const ScheduleDefinition({
    required this.type,
    this.cron,
    this.dueDate,
    this.startDate,
    this.endDate,
    this.skipHolidays = false,
    this.exceptions = const [],
  });

  final ScheduleType type;
  final String? cron;
  final DateTime? dueDate;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool skipHolidays;
  final List<DateTime> exceptions;

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'cron': cron,
    'dueDate': dueDate?.toIso8601String(),
    'startDate': startDate?.toIso8601String(),
    'endDate': endDate?.toIso8601String(),
    'skipHolidays': skipHolidays,
    'exceptions': exceptions
        .map(
          (date) =>
              DateTime.utc(date.year, date.month, date.day).toIso8601String(),
        )
        .toList(),
  }..removeWhere((key, value) => value == null);

  static ScheduleDefinition fromJson(Map<String, dynamic> json) {
    final typeString = json['type'] as String? ?? 'single';
    return ScheduleDefinition(
      type: ScheduleType.values.firstWhere(
        (enumValue) => enumValue.name == typeString,
        orElse: () => ScheduleType.single,
      ),
      cron: json['cron'] as String?,
      dueDate: json['dueDate'] != null
          ? DateTime.parse(json['dueDate'] as String).toUtc()
          : null,
      startDate: json['startDate'] != null
          ? DateTime.parse(json['startDate'] as String).toUtc()
          : null,
      endDate: json['endDate'] != null
          ? DateTime.parse(json['endDate'] as String).toUtc()
          : null,
      skipHolidays: json['skipHolidays'] as bool? ?? false,
      exceptions: (json['exceptions'] as List<dynamic>? ?? [])
          .whereType<String>()
          .map((value) {
            final parsed = DateTime.parse(value).toUtc();
            return DateTime.utc(parsed.year, parsed.month, parsed.day);
          })
          .toList(),
    );
  }
}

enum ScheduleType { single, recurring }

class DisplayDefinition {
  DisplayDefinition({required this.tierOverrides});

  final List<OpacityTier> tierOverrides;

  Map<String, dynamic> toJson() => {
    'tierOverrides': tierOverrides.map((tier) => tier.toJson()).toList(),
  };

  static DisplayDefinition fromJson(Map<String, dynamic> json) =>
      DisplayDefinition(
        tierOverrides: (json['tierOverrides'] as List<dynamic>? ?? [])
            .map((raw) => OpacityTier.fromJson(raw as Map<String, dynamic>))
            .toList(),
      );
}

class OpacityTier {
  const OpacityTier({required this.maxDaysUntilDue, required this.opacity});

  final int maxDaysUntilDue;
  final double opacity;

  Map<String, dynamic> toJson() => {
    'maxDaysUntilDue': maxDaysUntilDue,
    'opacity': opacity,
  };

  static OpacityTier fromJson(Map<String, dynamic> json) => OpacityTier(
    maxDaysUntilDue: json['maxDaysUntilDue'] as int? ?? 0,
    opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
  );
}

class NotesDefinition {
  const NotesDefinition({required this.requireOnCompletion, this.maxLength});

  final bool requireOnCompletion;
  final int? maxLength;

  Map<String, dynamic> toJson() =>
      {'requireOnCompletion': requireOnCompletion, 'maxLength': maxLength}
        ..removeWhere((key, value) => value == null);

  static NotesDefinition fromJson(Map<String, dynamic> json) => NotesDefinition(
    requireOnCompletion: json['requireOnCompletion'] as bool? ?? false,
    maxLength: json['maxLength'] as int?,
  );
}

class TaskMetadata {
  TaskMetadata({
    required this.createdAt,
    required this.createdDeviceId,
    required this.updatedAt,
    required this.updatedDeviceId,
  });

  final DateTime createdAt;
  final String createdDeviceId;
  final DateTime updatedAt;
  final String updatedDeviceId;

  Map<String, dynamic> toJson() => {
    'createdAt': createdAt.toUtc().toIso8601String(),
    'createdDeviceId': createdDeviceId,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'updatedDeviceId': updatedDeviceId,
  };

  static TaskMetadata fromJson(Map<String, dynamic> json) => TaskMetadata(
    createdAt: _parseOrNow(json['createdAt']),
    createdDeviceId: json['createdDeviceId'] as String? ?? 'unknown',
    updatedAt: _parseOrNow(json['updatedAt']),
    updatedDeviceId: json['updatedDeviceId'] as String? ?? 'unknown',
  );
}

class TaskOccurrence {
  TaskOccurrence({
    required this.taskId,
    required this.occurrenceId,
    required this.status,
    required this.dueAt,
    required this.lastShownOpacity,
    required this.notes,
    required this.history,
  });

  final String taskId;
  final String occurrenceId;
  final String status;
  final DateTime dueAt;
  final double lastShownOpacity;
  final String notes;
  final OccurrenceHistory history;

  Map<String, dynamic> toJson() => {
    'taskId': taskId,
    'occurrenceId': occurrenceId,
    'status': status,
    'dueAt': dueAt.toUtc().toIso8601String(),
    'lastShownOpacity': lastShownOpacity,
    'notes': notes,
    'history': history.toJson(),
  };

  static TaskOccurrence fromJson(Map<String, dynamic> json) => TaskOccurrence(
    taskId: json['taskId'] as String,
    occurrenceId: json['occurrenceId'] as String,
    status: json['status'] as String? ?? 'pending',
    dueAt: DateTime.parse(json['dueAt'] as String).toUtc(),
    lastShownOpacity: (json['lastShownOpacity'] as num?)?.toDouble() ?? 1.0,
    notes: json['notes'] as String? ?? '',
    history: OccurrenceHistory.fromJson(
      json['history'] as Map<String, dynamic>? ?? const {},
    ),
  );
}

class OccurrenceHistory {
  OccurrenceHistory({
    required this.createdAt,
    required this.createdDeviceId,
    required this.generatedBy,
    required this.generatedByDeviceId,
    required this.lastUpdatedAt,
    required this.lastUpdatedDeviceId,
  });

  final DateTime createdAt;
  final String createdDeviceId;
  final String generatedBy;
  final String generatedByDeviceId;
  final DateTime lastUpdatedAt;
  final String lastUpdatedDeviceId;

  Map<String, dynamic> toJson() => {
    'createdAt': createdAt.toUtc().toIso8601String(),
    'createdDeviceId': createdDeviceId,
    'generatedBy': generatedBy,
    'generatedByDeviceId': generatedByDeviceId,
    'lastUpdatedAt': lastUpdatedAt.toUtc().toIso8601String(),
    'lastUpdatedDeviceId': lastUpdatedDeviceId,
  };

  static OccurrenceHistory fromJson(
    Map<String, dynamic> json,
  ) => OccurrenceHistory(
    createdAt: _parseOrNow(json['createdAt']),
    createdDeviceId: json['createdDeviceId'] as String? ?? 'unknown',
    generatedBy: json['generatedBy'] as String? ?? 'engine',
    generatedByDeviceId: json['generatedByDeviceId'] as String? ?? 'unknown',
    lastUpdatedAt: _parseOrNow(json['lastUpdatedAt']),
    lastUpdatedDeviceId: json['lastUpdatedDeviceId'] as String? ?? 'unknown',
  );
}

class CompletedTaskOccurrence {
  CompletedTaskOccurrence({
    required this.taskId,
    required this.occurrenceId,
    required this.dueAt,
    required this.completedAt,
    required this.completedDeviceId,
    required this.notes,
    required this.opacityAtCompletion,
    required this.generatedDeviceId,
    required this.metadata,
    this.completionUser,
  });

  final String taskId;
  final String occurrenceId;
  final DateTime dueAt;
  final DateTime completedAt;
  final String completedDeviceId;
  final String notes;
  final double opacityAtCompletion;
  final String generatedDeviceId;
  final String? completionUser;
  final TaskHistoryMetadata metadata;

  Map<String, dynamic> toJson() => {
    'taskId': taskId,
    'occurrenceId': occurrenceId,
    'dueAt': dueAt.toUtc().toIso8601String(),
    'completedAt': completedAt.toUtc().toIso8601String(),
    'completedDeviceId': completedDeviceId,
    'completionUser': completionUser,
    'notes': notes,
    'opacityAtCompletion': opacityAtCompletion,
    'generatedDeviceId': generatedDeviceId,
    'metadata': metadata.toJson(),
  }..removeWhere((key, value) => value == null);

  static CompletedTaskOccurrence fromJson(Map<String, dynamic> json) =>
      CompletedTaskOccurrence(
        taskId: json['taskId'] as String,
        occurrenceId: json['occurrenceId'] as String,
        dueAt: DateTime.parse(json['dueAt'] as String).toUtc(),
        completedAt: DateTime.parse(json['completedAt'] as String).toUtc(),
        completedDeviceId: json['completedDeviceId'] as String? ?? 'unknown',
        completionUser: json['completionUser'] as String?,
        notes: json['notes'] as String? ?? '',
        opacityAtCompletion:
            (json['opacityAtCompletion'] as num?)?.toDouble() ?? 1.0,
        generatedDeviceId: json['generatedDeviceId'] as String? ?? 'unknown',
        metadata: TaskHistoryMetadata.fromJson(
          json['metadata'] as Map<String, dynamic>? ?? const {},
        ),
      );
}

class TaskHistoryMetadata {
  TaskHistoryMetadata({
    required this.generatedAt,
    required this.generatedDeviceId,
    required this.carriedOverFrom,
    required this.carriedOverDeviceId,
    required this.appVersion,
  });

  final DateTime generatedAt;
  final String generatedDeviceId;
  final String? carriedOverFrom;
  final String? carriedOverDeviceId;
  final String appVersion;

  Map<String, dynamic> toJson() => {
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'generatedDeviceId': generatedDeviceId,
    'carriedOverFrom': carriedOverFrom,
    'carriedOverDeviceId': carriedOverDeviceId,
    'appVersion': appVersion,
  }..removeWhere((key, value) => value == null);

  static TaskHistoryMetadata fromJson(Map<String, dynamic> json) =>
      TaskHistoryMetadata(
        generatedAt: _parseOrNow(json['generatedAt']),
        generatedDeviceId: json['generatedDeviceId'] as String? ?? 'unknown',
        carriedOverFrom: json['carriedOverFrom'] as String?,
        carriedOverDeviceId: json['carriedOverDeviceId'] as String?,
        appVersion: json['appVersion'] as String? ?? 'unknown',
      );
}

DateTime _parseOrNow(dynamic value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.parse(value).toUtc();
  }
  return DateTime.now().toUtc();
}

TaskConfigEnvelope decodeTaskConfig(String payload) {
  final map = jsonDecode(payload) as Map<String, dynamic>;
  return TaskConfigEnvelope.fromJson(map);
}

String encodeTaskConfig(TaskConfigEnvelope envelope) {
  final encoder = const JsonEncoder.withIndent('  ');
  return encoder.convert(envelope.toJson());
}
