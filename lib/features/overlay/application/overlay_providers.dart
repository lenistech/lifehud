import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/overlay_settings_store.dart';
import '../../tasks/application/task_providers.dart';
import '../domain/overlay_settings.dart';

final overlaySettingsProvider = FutureProvider<OverlaySettings>((ref) async {
  final paths = await ref.watch(lifeHudPathsProvider.future);
  final store = OverlaySettingsStore(paths: paths);
  return store.loadOrCreate();
});

final overlaySettingsControllerProvider = Provider<OverlaySettingsController>((
  ref,
) {
  return OverlaySettingsController(ref);
});

class OverlaySettingsController {
  OverlaySettingsController(this._ref);

  final Ref _ref;

  Future<void> save(OverlaySettings settings) async {
    final paths = await _ref.read(lifeHudPathsProvider.future);
    final store = OverlaySettingsStore(paths: paths);
    await store.save(settings);
    _ref.invalidate(overlaySettingsProvider);
  }
}
