import 'package:flutter/material.dart';

import 'features/overlay/presentation/desktop_overlay.dart';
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
        if (!isDesktopOverlaySupported) {
          return child;
        }
        return Stack(children: [child, const DesktopOverlayShell()]);
      },
      home: const TodayTasksPage(),
    );
  }
}
