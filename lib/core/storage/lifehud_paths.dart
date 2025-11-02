import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves the Life Hud data root per platform.
class LifeHudPaths {
  LifeHudPaths._(this.root);

  final Directory root;

  Directory get tasksDirectory => Directory(p.join(root.path, 'tasks'));
  File get deviceInfoFile => File(p.join(root.path, 'device-info.json'));
  File get taskConfigFile => File(p.join(root.path, 'task-config.json'));
  File get overlaySettingsFile =>
      File(p.join(root.path, 'overlay-settings.json'));

  static Future<LifeHudPaths> initialize({Directory? overrideRoot}) async {
    if (overrideRoot != null) {
      await overrideRoot.create(recursive: true);
      return LifeHudPaths._(overrideRoot);
    }

    if (Platform.isAndroid) {
      final docs = await getApplicationDocumentsDirectory();
      final androidRoot = Directory(p.join(docs.path, 'lifehud'));
      await androidRoot.create(recursive: true);
      return LifeHudPaths._(androidRoot);
    }

    final homeVar = Platform.isWindows ? 'USERPROFILE' : 'HOME';
    final home = Platform.environment[homeVar];
    if (home == null || home.isEmpty) {
      throw StateError(
        'Unable to determine home directory for Life Hud storage.',
      );
    }

    final hiddenRoot = Directory(p.join(home, '.lifehud'));
    await hiddenRoot.create(recursive: true);
    return LifeHudPaths._(hiddenRoot);
  }
}
