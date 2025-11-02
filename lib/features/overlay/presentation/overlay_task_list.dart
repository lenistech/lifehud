import 'package:flutter/material.dart';

import '../../tasks/domain/task_view_models.dart';

class OverlayTaskList extends StatelessWidget {
  const OverlayTaskList({super.key, required this.tasks});

  final List<TaskListItem> tasks;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Text(
        'No tasks pending',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Life Hud', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...tasks.map((task) => OverlayTaskTile(task: task)),
      ],
    );
  }
}

class OverlayTaskTile extends StatelessWidget {
  const OverlayTaskTile({super.key, required this.task});

  final TaskListItem task;

  @override
  Widget build(BuildContext context) {
    final dueIn = task.daysUntilDue <= 0 ? 'Today' : 'In ${task.daysUntilDue}d';
    final nextRun = task.upcomingOccurrences.isNotEmpty
        ? _formatNextRun(task.upcomingOccurrences.first)
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_box_outline_blank, size: 14),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.label,
                  style: Theme.of(context).textTheme.bodyMedium,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  dueIn,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                if (nextRun != null)
                  Text(
                    nextRun,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatNextRun(DateTime utc) {
    final local = utc.toLocal();
    return '${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}
