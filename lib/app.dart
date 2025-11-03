import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/overlay/application/native_overlay_controller.dart';
import 'features/overlay/application/overlay_providers.dart';
import 'features/overlay/domain/overlay_settings.dart';
import 'features/tasks/application/task_providers.dart';
import 'features/tasks/presentation/today_tasks_page.dart';

class LifeHudApp extends StatelessWidget {
  const LifeHudApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(seedColor: Colors.blueGrey);
    return MaterialApp(
      title: 'Life Hud',
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        scaffoldBackgroundColor: colorScheme.surface,
      ),
      builder: (context, child) {
        if (child == null) {
          return const SizedBox.shrink();
        }
        if (!isNativeOverlaySupported) {
          return child;
        }
        return OverlayBootstrapper(child: child);
      },
      home: const TodayTasksPage(),
    );
  }
}

class OverlayBootstrapper extends ConsumerWidget {
  const OverlayBootstrapper({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isNativeOverlaySupported) {
      return child;
    }

    ref.watch(_overlayFocusObserverProvider);

    ref.listen<AsyncValue<OverlaySettings>>(overlaySettingsProvider, (
      previous,
      next,
    ) {
      next.whenData((settings) async {
        await NativeOverlayController.instance.ensureVisible(settings);
        await NativeOverlayController.instance.update(settings);
      });
    });

    // Touch the dashboard provider to keep data warm for the overlay engine.
    ref.watch(dashboardProvider);

    return child;
  }
}

bool get isNativeOverlaySupported => !kIsWeb && Platform.isMacOS;

final _overlayFocusObserverProvider = Provider<_OverlayFocusObserver>((ref) {
  final observer = _OverlayFocusObserver();
  ref.onDispose(observer.dispose);
  return observer;
});

class _OverlayFocusObserver with WidgetsBindingObserver {
  _OverlayFocusObserver() {
    WidgetsBinding.instance.addObserver(this);
    _sync(WidgetsBinding.instance.lifecycleState);
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _sync(state);
  }

  void _sync(AppLifecycleState? state) {
    final isActive = state == null || state == AppLifecycleState.resumed;
    NativeOverlayController.instance.setHostActive(isActive);
  }
}
