import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tasks/application/task_providers.dart';
import '../../tasks/domain/task_view_models.dart';
import '../application/overlay_providers.dart';
import '../domain/overlay_settings.dart';

class DesktopOverlayShell extends ConsumerStatefulWidget {
  const DesktopOverlayShell({super.key});

  @override
  ConsumerState<DesktopOverlayShell> createState() =>
      _DesktopOverlayShellState();
}

class _DesktopOverlayShellState extends ConsumerState<DesktopOverlayShell> {
  bool _hovering = false;
  bool _active = false;
  Timer? _activationTimer;
  OverlaySettings _currentSettings = OverlaySettings.defaultSettings;

  @override
  void dispose() {
    _activationTimer?.cancel();
    super.dispose();
  }

  void _handlePointerEnter(PointerEnterEvent event) {
    _activationTimer?.cancel();
    _hovering = true;
    _activationTimer = Timer(_currentSettings.hoverActivation, () {
      if (mounted && _hovering) {
        setState(() => _active = true);
      }
    });
  }

  void _handlePointerExit(PointerExitEvent event) {
    _hovering = false;
    _activationTimer?.cancel();
    if (mounted) {
      setState(() => _active = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(overlaySettingsProvider);
    settingsAsync.when(
      data: (settings) => _currentSettings = settings,
      loading: () => _currentSettings = OverlaySettings.defaultSettings,
      error: (_, __) => _currentSettings = OverlaySettings.defaultSettings,
    );

    final dashboard = ref.watch(dashboardProvider);

    return IgnorePointer(
      ignoring: !_active,
      child: MouseRegion(
        onEnter: _handlePointerEnter,
        onExit: _handlePointerExit,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: _active
              ? _currentSettings.activeOpacity
              : _currentSettings.inactiveOpacity,
          child: Align(
            alignment: _currentSettings.corner == OverlayCorner.topLeft
                ? Alignment.topLeft
                : Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh
                        .withAlpha((0.7 * 255).round()),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.outline.withAlpha((0.4 * 255).round()),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha((0.2 * 255).round()),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: dashboard.when(
                      data: (model) => _OverlayTaskList(
                        tasks: model.dueToday
                            .followedBy(model.upcoming)
                            .take(_currentSettings.maxVisibleTasks)
                            .toList(),
                      ),
                      loading: () => const SizedBox(
                        height: 80,
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      error: (error, stack) => SizedBox(
                        height: 80,
                        child: Center(
                          child: Text(
                            'Overlay unavailable\n$error',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverlayTaskList extends StatelessWidget {
  const _OverlayTaskList({required this.tasks});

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
        ...tasks.map((task) => _OverlayTaskTile(task: task)),
      ],
    );
  }
}

class _OverlayTaskTile extends StatelessWidget {
  const _OverlayTaskTile({required this.task});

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

bool get isDesktopOverlaySupported {
  if (kIsWeb) return false;
  try {
    return Platform.isMacOS || Platform.isWindows;
  } catch (_) {
    return false;
  }
}
