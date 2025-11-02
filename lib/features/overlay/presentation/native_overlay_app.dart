import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tasks/application/task_providers.dart';
import '../../tasks/domain/task_view_models.dart';
import '../../tasks/presentation/task_notes_dialog.dart';
import '../application/native_overlay_controller.dart';
import '../application/overlay_providers.dart';
import '../domain/overlay_settings.dart';
import 'overlay_task_list.dart';

class NativeOverlayApp extends StatelessWidget {
  const NativeOverlayApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(seedColor: Colors.blueGrey);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: Colors.transparent,
      ),
      home: const NativeOverlayShell(),
    );
  }
}

class NativeOverlayShell extends StatelessWidget {
  const NativeOverlayShell({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.transparent,
      body: NativeOverlayWindow(),
    );
  }
}

class NativeOverlayWindow extends ConsumerStatefulWidget {
  const NativeOverlayWindow({super.key});

  @override
  ConsumerState<NativeOverlayWindow> createState() =>
      _NativeOverlayWindowState();
}

class _NativeOverlayWindowState extends ConsumerState<NativeOverlayWindow> {
  bool _active = false;
  OverlaySettings _currentSettings = OverlaySettings.defaultSettings;
  Object? _hoverActivationToken;
  Object? _deactivationToken;
  int _hoverCount = 0;
  final Set<String> _completingTaskIds = <String>{};

  void _handleElementHoverStart() {
    debugPrint('[overlay] hover start (count $_hoverCount)');
    _hoverCount++;
    _deactivationToken = null;
    if (_hoverCount == 1) {
      final token = Object();
      _hoverActivationToken = token;
      debugPrint(
        '[overlay] scheduling activation in ${_currentSettings.hoverActivation}',
      );
      Future.delayed(_currentSettings.hoverActivation, () {
        if (!mounted) return;
        if (_hoverActivationToken != token) return;
        if (_hoverCount > 0) {
          debugPrint('[overlay] activating overlay');
          setState(() => _active = true);
        }
      });
    }
  }

  void _handleElementHoverEnd() {
    debugPrint('[overlay] hover end (count $_hoverCount)');
    if (_hoverCount == 0) {
      return;
    }
    _hoverCount--;
    if (_hoverCount == 0) {
      final token = Object();
      _deactivationToken = token;
      debugPrint('[overlay] scheduling deactivation');
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        if (_deactivationToken != token) return;
        if (_hoverCount == 0 && _active) {
          debugPrint('[overlay] deactivating overlay');
          setState(() => _active = false);
        }
      });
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
    final history = ref.watch(historyProvider);

    return SizedBox.expand(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: _active
            ? _currentSettings.activeOpacity
            : _currentSettings.inactiveOpacity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.withOpacity(0.4), width: 1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: dashboard.when(
                  data: (model) => history.when(
                    data: (historyItems) {
                      final nowLocal = DateTime.now().toLocal();
                      final completedToday = historyItems
                          .where(
                            (item) => _isSameCalendarDay(
                              nowLocal,
                              item.completedAt.toLocal(),
                            ),
                          )
                          .toList()
                        ..sort(
                          (a, b) => b.completedAt.compareTo(a.completedAt),
                        );

                      final maxVisible = _currentSettings.maxVisibleTasks;
                      final clippedCompleted = completedToday.take(maxVisible).toList();
                      final remainingSlots =
                          (maxVisible - clippedCompleted.length).clamp(0, maxVisible);
                      final activeTasks = model.dueToday
                          .followedBy(model.upcoming)
                          .take(remainingSlots)
                          .toList();

                      return OverlayTaskList(
                        completedToday: clippedCompleted,
                        tasks: activeTasks,
                        onHoverStart: _handleElementHoverStart,
                        onHoverEnd: _handleElementHoverEnd,
                        interactive: _active,
                        completingTaskIds: _completingTaskIds,
                        onComplete: (task) => _completeFromOverlay(context, task),
                      );
                    },
                    loading: () => const SizedBox(
                      height: 80,
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    error: (error, stack) => _OverlayError(error: error),
                  ),
                  loading: () => const SizedBox(
                    height: 80,
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, stack) => _OverlayError(error: error),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _hoverActivationToken = null;
    _deactivationToken = null;
    super.dispose();
  }

  Future<void> _completeFromOverlay(
    BuildContext context,
    TaskListItem task,
  ) async {
    if (_completingTaskIds.contains(task.taskId)) {
      return;
    }

    await NativeOverlayController.instance.requestFocus();

    final notes = await showTaskNotesDialog(
      context,
      title: 'Complete "${task.label}"',
      initialValue: task.notes,
      requireContent: task.requireNotesOnCompletion,
      maxLength: task.noteMaxLength,
      confirmLabel: 'Complete',
    );
    if (notes == null) {
      return;
    }

    setState(() => _completingTaskIds.add(task.taskId));

    try {
      final repo = await ref.read(taskRepositoryProvider.future);
      await repo.updateActiveNotes(taskId: task.taskId, notes: notes);
      await repo.completeTask(taskId: task.taskId);
      ref.invalidate(dashboardProvider);
      ref.invalidate(historyProvider);
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(content: Text('Task "${task.label}" completed.')),
      );
    } on StateError catch (error) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Unable to complete task: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _completingTaskIds.remove(task.taskId));
      }
    }
  }
}

class _OverlayError extends StatelessWidget {
  const _OverlayError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 80,
      child: Center(
        child: Text(
          'Overlay unavailable\n$error',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

bool _isSameCalendarDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
