import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  static const MethodChannel _controlChannel = MethodChannel(
    'lifehud/overlay_control',
  );

  bool _hoverActive = false;
  bool _hostActive = false;
  OverlaySettings _currentSettings = OverlaySettings.defaultSettings;
  Object? _hoverActivationToken;
  Object? _deactivationToken;
  int _hoverCount = 0;
  final Set<String> _completingTaskIds = <String>{};

  @override
  void initState() {
    super.initState();
    _controlChannel.setMethodCallHandler(_handleControlMessage);
  }

  @override
  void dispose() {
    _controlChannel.setMethodCallHandler(null);
    _hoverActivationToken = null;
    _deactivationToken = null;
    super.dispose();
  }

  Future<dynamic> _handleControlMessage(MethodCall call) async {
    if (call.method == 'setHostActive') {
      final active = call.arguments as bool? ?? false;
      if (_hostActive != active) {
        setState(() {
          _hostActive = active;
        });
      }
    }
    return null;
  }

  void _handleElementHoverStart() {
    _hoverCount++;
    _deactivationToken = null;
    if (_hoverCount == 1) {
      final token = Object();
      _hoverActivationToken = token;
      Future.delayed(_currentSettings.hoverActivation, () {
        if (!mounted) return;
        if (_hoverActivationToken != token) return;
        if (_hoverCount > 0) {
          setState(() => _hoverActive = true);
        }
      });
    }
  }

  void _handleElementHoverEnd() {
    if (_hoverCount == 0) {
      return;
    }
    _hoverCount--;
    if (_hoverCount == 0) {
      final token = Object();
      _deactivationToken = token;
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        if (_deactivationToken != token) return;
        if (_hoverCount == 0 && _hoverActive) {
          setState(() => _hoverActive = false);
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
    final overlayActive = _hostActive || _hoverActive;

    return SizedBox.expand(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: overlayActive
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
                      final completedToday =
                          historyItems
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
                      final dueToday = model.dueToday.toList();
                      final baseCount = completedToday.length + dueToday.length;
                      final availableForUpcoming = (maxVisible - baseCount)
                          .clamp(0, 5);
                      final upcoming = model.upcoming
                          .take(availableForUpcoming)
                          .toList();

                      return OverlayTaskList(
                        completedToday: completedToday,
                        dueToday: dueToday,
                        upcoming: upcoming,
                        onHoverStart: _handleElementHoverStart,
                        onHoverEnd: _handleElementHoverEnd,
                        interactive: overlayActive,
                        completingTaskIds: _completingTaskIds,
                        onComplete: (task) =>
                            _completeFromOverlay(context, task),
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
