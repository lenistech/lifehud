import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../tasks/domain/task_view_models.dart';

class OverlayTaskList extends StatelessWidget {
  const OverlayTaskList({
    super.key,
    required this.completedToday,
    required this.dueToday,
    required this.upcoming,
    required this.onHoverStart,
    required this.onHoverEnd,
    required this.interactive,
    required this.completingTaskIds,
    required this.onComplete,
  });

  final List<CompletedTaskListItem> completedToday;
  final List<TaskListItem> dueToday;
  final List<TaskListItem> upcoming;
  final VoidCallback onHoverStart;
  final VoidCallback onHoverEnd;
  final bool interactive;
  final Set<String> completingTaskIds;
  final Future<void> Function(TaskListItem task) onComplete;

  @override
  Widget build(BuildContext context) {
    final titleStyle =
        Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(color: Colors.white) ??
        const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        );
    final bodyStyle =
        Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white) ??
        const TextStyle(color: Colors.white, fontSize: 14);

    final hasCompleted = completedToday.isNotEmpty;
    final hasDueToday = dueToday.isNotEmpty;
    final hasUpcoming = upcoming.isNotEmpty;

    if (!hasCompleted && !hasDueToday && !hasUpcoming) {
      return _HoverRegion(
        onEnter: onHoverStart,
        onExit: onHoverEnd,
        cursor: interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: Text('No tasks pending', style: bodyStyle),
      );
    }

    return DefaultTextStyle(
      style: bodyStyle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _HoverRegion(
            onEnter: onHoverStart,
            onExit: onHoverEnd,
            child: Text('Life Hud', style: titleStyle),
          ),
          const SizedBox(height: 8),
          if (hasCompleted)
            _SectionHeading(
              label: 'Completed Today',
              bodyStyle: bodyStyle,
              onHoverStart: onHoverStart,
              onHoverEnd: onHoverEnd,
            ),
          if (hasCompleted)
            ...completedToday.map(
              (item) => _CompletedTile(
                item: item,
                bodyStyle: bodyStyle,
                onHoverStart: onHoverStart,
                onHoverEnd: onHoverEnd,
              ),
            ),
          if (hasCompleted && (hasDueToday || hasUpcoming)) const SizedBox(height: 8),
          if (hasDueToday)
            _SectionHeading(
              label: 'Due Today',
              bodyStyle: bodyStyle,
              onHoverStart: onHoverStart,
              onHoverEnd: onHoverEnd,
            ),
          if (hasDueToday)
            ...dueToday.map(
              (task) => OverlayTaskTile(
                task: task,
                bodyStyle: bodyStyle,
                onHoverStart: onHoverStart,
                onHoverEnd: onHoverEnd,
                interactive: interactive,
                isCompleting: completingTaskIds.contains(task.taskId),
                onComplete: onComplete,
              ),
            ),
          if (hasDueToday && hasUpcoming) const SizedBox(height: 8),
          if (hasUpcoming)
            _SectionHeading(
              label: 'Upcoming',
              bodyStyle: bodyStyle,
              onHoverStart: onHoverStart,
              onHoverEnd: onHoverEnd,
            ),
          if (hasUpcoming)
            ...upcoming.map(
              (task) => OverlayTaskTile(
                task: task,
                bodyStyle: bodyStyle,
                onHoverStart: onHoverStart,
                onHoverEnd: onHoverEnd,
                interactive: interactive,
                isCompleting: completingTaskIds.contains(task.taskId),
                onComplete: onComplete,
              ),
            ),
        ],
      ),
    );
  }
}

class OverlayTaskTile extends StatelessWidget {
  const OverlayTaskTile({
    super.key,
    required this.task,
    required this.bodyStyle,
    required this.onHoverStart,
    required this.onHoverEnd,
    required this.interactive,
    required this.isCompleting,
    required this.onComplete,
  });

  final TaskListItem task;
  final TextStyle bodyStyle;
  final VoidCallback onHoverStart;
  final VoidCallback onHoverEnd;
  final bool interactive;
  final bool isCompleting;
  final Future<void> Function(TaskListItem task) onComplete;

  @override
  Widget build(BuildContext context) {
    final dueIn = task.daysUntilDue <= 0 ? 'Today' : 'In ${task.daysUntilDue}d';
    final nextRun = task.upcomingOccurrences.isNotEmpty
        ? _formatNextRun(task.upcomingOccurrences.first)
        : null;
    final canComplete = interactive && !isCompleting;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: _HoverRegion(
        onEnter: onHoverStart,
        onExit: onHoverEnd,
        cursor: canComplete
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canComplete
              ? () {
                  unawaited(onComplete(task));
                }
              : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildLeadingIcon(canComplete),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.label,
                      style: bodyStyle,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      dueIn,
                      style: bodyStyle.copyWith(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    if (nextRun != null)
                      Text(
                        nextRun,
                        style: bodyStyle.copyWith(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeadingIcon(bool canComplete) {
    if (isCompleting) {
      return const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
      );
    }
    return Icon(
      Icons.check_box_outline_blank,
      size: 16,
      color: canComplete ? Colors.white : Colors.white38,
    );
  }

  String _formatNextRun(DateTime utc) {
    final local = utc.toLocal();
    return '${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

class _HoverRegion extends StatelessWidget {
  const _HoverRegion({
    required this.child,
    required this.onEnter,
    required this.onExit,
    this.cursor = SystemMouseCursors.basic,
  });

  final Widget child;
  final VoidCallback onEnter;
  final VoidCallback onExit;
  final MouseCursor cursor;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      opaque: false,
      cursor: cursor,
      onEnter: (_) {
        debugPrint('[overlay] MouseRegion enter');
        onEnter();
      },
      onExit: (_) {
        debugPrint('[overlay] MouseRegion exit');
        onExit();
      },
      child: child,
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.label,
    required this.bodyStyle,
    required this.onHoverStart,
    required this.onHoverEnd,
  });

  final String label;
  final TextStyle bodyStyle;
  final VoidCallback onHoverStart;
  final VoidCallback onHoverEnd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: _HoverRegion(
        onEnter: onHoverStart,
        onExit: onHoverEnd,
        child: Text(
          label,
          style: bodyStyle.copyWith(
            fontWeight: FontWeight.w600,
            color: Colors.white,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}

class _CompletedTile extends StatelessWidget {
  const _CompletedTile({
    required this.item,
    required this.bodyStyle,
    required this.onHoverStart,
    required this.onHoverEnd,
  });

  final CompletedTaskListItem item;
  final TextStyle bodyStyle;
  final VoidCallback onHoverStart;
  final VoidCallback onHoverEnd;

  @override
  Widget build(BuildContext context) {
    final completedLocal = item.completedAt.toLocal();
    final timeLabel =
        '${completedLocal.hour.toString().padLeft(2, '0')}:${completedLocal.minute.toString().padLeft(2, '0')}';

    return _HoverRegion(
      onEnter: onHoverStart,
      onExit: onHoverEnd,
      cursor: SystemMouseCursors.basic,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, size: 16, color: Colors.white38),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: bodyStyle.copyWith(
                    color: Colors.white60,
                    decoration: TextDecoration.lineThrough,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Completed $timeLabel',
                  style: bodyStyle.copyWith(
                    color: Colors.white38,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
