import 'dart:convert';

import 'json_atomic_writer.dart';
import 'lifehud_paths.dart';
import '../../features/overlay/domain/overlay_settings.dart';

class OverlaySettingsStore {
  OverlaySettingsStore({required LifeHudPaths paths}) : _paths = paths;

  final LifeHudPaths _paths;

  Future<OverlaySettings> loadOrCreate() async {
    final file = _paths.overlaySettingsFile;
    if (await file.exists()) {
      final jsonMap =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return OverlaySettings.fromJson(jsonMap);
    }

    final defaults = OverlaySettings.defaultSettings;
    await save(defaults);
    return defaults;
  }

  Future<void> save(OverlaySettings settings) async {
    final file = _paths.overlaySettingsFile;
    await file.parent.create(recursive: true);
    await writeJsonAtomically(target: file, json: settings.toJson());
  }
}
