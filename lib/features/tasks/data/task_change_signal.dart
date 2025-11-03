import 'dart:async';
import 'dart:io';

import '../../../core/storage/lifehud_paths.dart';

class TaskChangeSignal {
  TaskChangeSignal({required LifeHudPaths paths}) : _paths = paths;

  final LifeHudPaths _paths;
  final StreamController<void> _controller = StreamController<void>.broadcast();
  StreamSubscription<FileSystemEvent>? _configSubscription;
  StreamSubscription<FileSystemEvent>? _tasksSubscription;
  bool _initialized = false;

  Stream<void> get stream => _controller.stream;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final configFile = _paths.taskConfigFile;
      if (await configFile.exists()) {
        _configSubscription = configFile.watch().listen((_) {
          _controller.add(null);
        });
      }
    } catch (_) {
      // ignore watcher errors
    }

    try {
      final tasksDir = _paths.tasksDirectory;
      if (await tasksDir.exists()) {
        _tasksSubscription = tasksDir.watch(recursive: true).listen((_) {
          _controller.add(null);
        });
      }
    } catch (_) {
      // ignore watcher errors
    }
  }

  void notify() {
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  Future<void> dispose() async {
    await _configSubscription?.cancel();
    await _tasksSubscription?.cancel();
    await _controller.close();
  }
}
