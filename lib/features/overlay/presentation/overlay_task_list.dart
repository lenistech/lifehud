import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../tasks/domain/task_view_models.dart';

class OverlayTaskList extends StatelessWidget {
  const OverlayTaskList({
    super.key,
    required this.tasks,
    required this.onHoverStart,
    required this.onHoverEnd,
    required this.interactive,
    required this.completingTaskIds,
    required this.onComplete,
  });

  final List<TaskListItem> tasks;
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

    if (tasks.isEmpty) {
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
          ...tasks.map(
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
