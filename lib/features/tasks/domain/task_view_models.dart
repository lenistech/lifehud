class TaskDashboard {
  TaskDashboard({
    required this.reference,
    required this.tasks,
    this.warnings = const [],
  });

  final DateTime reference;
  final List<TaskListItem> tasks;
  final List<String> warnings;

  List<TaskListItem> get dueToday => tasks
      .where(
        (task) => task.daysUntilDue <= 0 && task.status == TaskStatus.pending,
      )
      .toList();
  List<TaskListItem> get upcoming => tasks
      .where(
        (task) => task.daysUntilDue > 0 && task.status == TaskStatus.pending,
      )
      .toList();
}

enum TaskStatus { pending, snoozed, completed }

TaskStatus taskStatusFromString(String raw) {
  return TaskStatus.values.firstWhere(
    (value) => value.name == raw,
    orElse: () => TaskStatus.pending,
  );
}

class TaskListItem {
  TaskListItem({
    required this.taskId,
    required this.label,
    required this.description,
    required this.dueAt,
    required this.daysUntilDue,
    required this.opacity,
    required this.notes,
    required this.status,
    required this.requireNotesOnCompletion,
    required this.noteMaxLength,
    required this.upcomingOccurrences,
  });

  final String taskId;
  final String label;
  final String description;
  final DateTime dueAt;
  final int daysUntilDue;
  final double opacity;
  final String notes;
  final TaskStatus status;
  final bool requireNotesOnCompletion;
  final int? noteMaxLength;
  final List<DateTime> upcomingOccurrences;

  bool get isOverdue => dueAt.isBefore(DateTime.now().toUtc());
}

class CompletedTaskListItem {
  CompletedTaskListItem({
    required this.taskId,
    required this.occurrenceId,
    required this.label,
    required this.description,
    required this.dueAt,
    required this.completedAt,
    required this.notes,
    required this.noteMaxLength,
    required this.upcomingOccurrences,
  });

  final String taskId;
  final String occurrenceId;
  final String label;
  final String description;
  final DateTime dueAt;
  final DateTime completedAt;
  final String notes;
  final int? noteMaxLength;
  final List<DateTime> upcomingOccurrences;
}
