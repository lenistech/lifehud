import 'package:characters/characters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../application/task_providers.dart';
import '../domain/task_view_models.dart';
import 'settings_page.dart';
import 'add_task_sheet.dart';
// ignore_for_file: use_build_context_synchronously

class TodayTasksPage extends ConsumerWidget {
  const TodayTasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Life Hud'),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings',
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Today'),
              Tab(text: 'History'),
            ],
          ),
        ),
        body: const TabBarView(children: [_TodayTab(), _HistoryTab()]),
        floatingActionButton: const _AddTaskFab(),
      ),
    );
  }
}

class _TodayTab extends ConsumerWidget {
  const _TodayTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(dashboardProvider);

    return dashboard.when(
      data: (model) => RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardProvider);
          await ref.read(dashboardProvider.future);
        },
        child: _TaskDashboardView(model: model),
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _TaskErrorView(error: error),
    );
  }
}

class _TaskDashboardView extends ConsumerWidget {
  const _TaskDashboardView({required this.model});

  final TaskDashboard model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = <Widget>[
      if (model.warnings.isNotEmpty)
        Card(
          color: Theme.of(
            context,
          ).colorScheme.errorContainer.withAlpha((0.6 * 255).round()),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Configuration warnings',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                ...model.warnings.map(
                  (warning) => Text(
                    '• $warning',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      _TaskSection(title: 'Due Today', tasks: model.dueToday),
      _TaskSection(title: 'Upcoming', tasks: model.upcoming),
    ];

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      itemCount: children.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, index) => children[index],
    );
  }
}

class _AddTaskFab extends StatelessWidget {
  const _AddTaskFab();

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      icon: const Icon(Icons.add_task_outlined),
      label: const Text('Add Task'),
      onPressed: () => showModalBottomSheet<TaskEditorOutcome?>(
        context: context,
        isScrollControlled: true,
        builder: (context) => const AddTaskSheet(),
      ),
    );
  }
}

class _TaskSection extends ConsumerWidget {
  const _TaskSection({required this.title, required this.tasks});

  final String title;
  final List<TaskListItem> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (tasks.isEmpty)
          Text(
            'No tasks in this section.',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else
          ...tasks.map(
            (task) => _TaskTile(
              task: task,
              onEditConfig: () => _editTask(context, ref, task),
              onEditNotes: () => _editActiveNotes(context, ref, task),
              onComplete: () => _completeTask(context, ref, task),
            ),
          ),
      ],
    );
  }

  Future<void> _editActiveNotes(
    BuildContext context,
    WidgetRef ref,
    TaskListItem task,
  ) async {
    final repo = await ref.read(taskRepositoryProvider.future);
    final messenger = ScaffoldMessenger.of(context);
    final notes = await _showNotesDialog(
      context,
      title: 'Edit Notes',
      initial: task.notes,
      requireContent: false,
      maxLength: task.noteMaxLength,
    );
    if (notes == null) return;

    try {
      await repo.updateActiveNotes(taskId: task.taskId, notes: notes);
      if (!context.mounted) return;
      ref.invalidate(dashboardProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Notes updated')));
    } on StateError catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _completeTask(
    BuildContext context,
    WidgetRef ref,
    TaskListItem task,
  ) async {
    final repo = await ref.read(taskRepositoryProvider.future);
    final messenger = ScaffoldMessenger.of(context);
    final notes = await _showNotesDialog(
      context,
      title: 'Complete Task',
      initial: task.notes,
      requireContent: task.requireNotesOnCompletion,
      maxLength: task.noteMaxLength,
    );
    if (notes == null) return;

    try {
      await repo.updateActiveNotes(taskId: task.taskId, notes: notes);
      await repo.completeTask(taskId: task.taskId);
      ref.invalidate(dashboardProvider);
      ref.invalidate(historyProvider);
      messenger.showSnackBar(
        const SnackBar(content: Text('Task marked complete')),
      );
    } on StateError catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _editTask(
    BuildContext context,
    WidgetRef ref,
    TaskListItem task,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = await ref.read(taskRepositoryProvider.future);
      final editable = await repo.loadEditableTask(task.taskId);
      if (!context.mounted) return;
      await showModalBottomSheet<TaskEditorOutcome?>(
        context: context,
        isScrollControlled: true,
        builder: (context) => AddTaskSheet(initialData: editable),
      );
    } on StateError catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Unable to load task: $error')),
      );
    }
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({
    required this.task,
    required this.onEditConfig,
    required this.onEditNotes,
    required this.onComplete,
  });

  final TaskListItem task;
  final VoidCallback onEditConfig;
  final VoidCallback onEditNotes;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final localDue = task.dueAt.toLocal();
    final dueLabel =
        '${localDue.month.toString().padLeft(2, '0')}/'
        '${localDue.day.toString().padLeft(2, '0')} '
        '${localDue.hour.toString().padLeft(2, '0')}:${localDue.minute.toString().padLeft(2, '0')}';

    return Opacity(
      opacity: task.opacity,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          title: Text(task.label),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.description.isEmpty ? 'No description' : task.description,
              ),
              Text('Due: $dueLabel (${_statusLabel(task)})'),
              if (task.notes.isNotEmpty) Text('Notes: ${task.notes}'),
              if (task.upcomingOccurrences.isNotEmpty)
                Text(
                  'Next runs: ${_formatUpcomingList(context, task.upcomingOccurrences)}',
                ),
            ],
          ),
          trailing: Wrap(
            spacing: 8,
            children: [
              IconButton(
                tooltip: 'Edit task',
                icon: const Icon(Icons.settings_outlined),
                onPressed: onEditConfig,
              ),
              IconButton(
                tooltip: 'Edit notes',
                icon: const Icon(Icons.edit_note_outlined),
                onPressed: onEditNotes,
              ),
              IconButton(
                tooltip: 'Mark completed',
                icon: const Icon(Icons.check_circle_outline),
                onPressed: onComplete,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(TaskListItem task) {
    if (task.daysUntilDue <= 0) {
      return 'today';
    }
    return 'in ${task.daysUntilDue} day(s)';
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);

    return history.when(
      data: (items) => _HistoryList(items: items),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => _TaskErrorView(error: error),
    );
  }
}

class _HistoryList extends ConsumerWidget {
  const _HistoryList({required this.items});

  final List<CompletedTaskListItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) {
      return const Center(child: Text('No completions yet.'));
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = items[index];
        final completed = item.completedAt.toLocal();
        final completedLabel =
            '${completed.month.toString().padLeft(2, '0')}/'
            '${completed.day.toString().padLeft(2, '0')} '
            '${completed.hour.toString().padLeft(2, '0')}:${completed.minute.toString().padLeft(2, '0')}';
        return Card(
          child: ListTile(
            title: Text(item.label),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.description.isNotEmpty) Text(item.description),
                Text('Completed: $completedLabel'),
                if (item.notes.isNotEmpty) Text('Notes: ${item.notes}'),
                if (item.upcomingOccurrences.isNotEmpty)
                  Text(
                    'Next runs: ${_formatUpcomingList(context, item.upcomingOccurrences)}',
                  ),
              ],
            ),
            onTap: () => _showHistoryDetail(context, ref, item),
          ),
        );
      },
    );
  }

  Future<void> _editHistoricalNotes(
    BuildContext context,
    WidgetRef ref,
    CompletedTaskListItem item,
  ) async {
    final repo = await ref.read(taskRepositoryProvider.future);
    final messenger = ScaffoldMessenger.of(context);
    final notes = await _showNotesDialog(
      context,
      title: 'Edit Notes',
      initial: item.notes,
      requireContent: false,
      maxLength: item.noteMaxLength,
    );
    if (notes == null) return;

    try {
      await repo.updateHistoricalNotes(
        taskId: item.taskId,
        occurrenceId: item.occurrenceId,
        notes: notes,
      );
      ref.invalidate(historyProvider);
      messenger.showSnackBar(const SnackBar(content: Text('History updated')));
    } on StateError catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _showHistoryDetail(
    BuildContext outerContext,
    WidgetRef ref,
    CompletedTaskListItem item,
  ) async {
    final localizations = MaterialLocalizations.of(outerContext);
    final dueLocal = item.dueAt.toLocal();
    final completedLocal = item.completedAt.toLocal();
    final dueLabel =
        '${localizations.formatShortDate(dueLocal)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(dueLocal))}';
    final completedLabel =
        '${localizations.formatShortDate(completedLocal)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(completedLocal))}';

    await showModalBottomSheet<void>(
      context: outerContext,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: 24 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.label,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                item.description.isEmpty ? 'No description' : item.description,
              ),
              const SizedBox(height: 12),
              Text(
                'Due: $dueLabel\nCompleted: $completedLabel',
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              if (item.upcomingOccurrences.isNotEmpty)
                Text(
                  'Next runs: ${_formatUpcomingList(sheetContext, item.upcomingOccurrences)}',
                  style: Theme.of(sheetContext).textTheme.bodyMedium,
                ),
              if (item.upcomingOccurrences.isNotEmpty)
                const SizedBox(height: 12),
              Text('Notes', style: Theme.of(sheetContext).textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(item.notes.isEmpty ? '—' : item.notes),
              const SizedBox(height: 16),
              Row(
                children: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _editHistoricalNotes(outerContext, ref, item);
                    },
                    child: const Text('Edit Notes'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TaskErrorView extends StatelessWidget {
  const _TaskErrorView({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Unable to load tasks: $error',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

Future<String?> _showNotesDialog(
  BuildContext context, {
  required String title,
  required String initial,
  required bool requireContent,
  required int? maxLength,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 5,
          maxLength: maxLength,
          maxLengthEnforcement: maxLength != null
              ? MaxLengthEnforcement.enforced
              : MaxLengthEnforcement.none,
          decoration: const InputDecoration(labelText: 'Notes'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (requireContent && controller.text.trim().isEmpty) {
                return;
              }
              if (maxLength != null &&
                  controller.text.characters.length > maxLength) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Notes cannot exceed $maxLength characters.'),
                  ),
                );
                return;
              }
              Navigator.of(context).pop(controller.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
  controller.dispose();
  return result;
}

String _formatUpcomingList(BuildContext context, List<DateTime> occurrences) {
  if (occurrences.isEmpty) {
    return '—';
  }
  final localizations = MaterialLocalizations.of(context);
  final formatted = occurrences
      .take(3)
      .map((utc) {
        final local = utc.toLocal();
        final date = localizations.formatShortDate(local);
        final time = localizations.formatTimeOfDay(
          TimeOfDay.fromDateTime(local),
        );
        return '$date $time';
      })
      .join(', ');
  return formatted.isEmpty ? '—' : formatted;
}
