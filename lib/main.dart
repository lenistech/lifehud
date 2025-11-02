import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/time/timezone_loader.dart';
import 'overlay_entrypoint.dart' as overlay;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeTimeZonesIfNeeded();
  runApp(const ProviderScope(child: LifeHudApp()));
}

@pragma('vm:entry-point')
void overlayMain() {
  overlay.overlayMain();
}
