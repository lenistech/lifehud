import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tasks/application/task_providers.dart';
import '../application/native_overlay_controller.dart';
import '../application/overlay_providers.dart';
import '../domain/overlay_settings.dart';
import 'overlay_task_list.dart';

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
  bool _nativeOverlayInitialized = false;

  @override
  void dispose() {
    _activationTimer?.cancel();
    if (Platform.isMacOS && !kIsWeb) {
      unawaited(NativeOverlayController.instance.hide());
    }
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
      data: (settings) {
        _currentSettings = settings;
        if (Platform.isMacOS && !kIsWeb) {
          unawaited(_syncNativeOverlay(settings));
        }
      },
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
                      data: (model) => OverlayTaskList(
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

  Future<void> _syncNativeOverlay(OverlaySettings settings) async {
    if (!Platform.isMacOS || kIsWeb) {
      return;
    }

    if (!_nativeOverlayInitialized) {
      await NativeOverlayController.instance.ensureVisible(settings);
      _nativeOverlayInitialized = true;
    } else {
      await NativeOverlayController.instance.update(settings);
    }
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
