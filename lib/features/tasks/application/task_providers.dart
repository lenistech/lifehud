import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart';
import '../../../core/storage/device_info_store.dart';
import '../../../core/storage/lifehud_paths.dart';
import '../../../core/storage/task_config_store.dart';
import '../data/task_change_signal.dart';
import '../data/task_repository.dart';
import '../domain/task_view_models.dart';

final lifeHudPathsProvider = FutureProvider<LifeHudPaths>((ref) async {
  return LifeHudPaths.initialize();
});

final deviceInfoProvider = FutureProvider<DeviceInfo>((ref) async {
  final paths = await ref.watch(lifeHudPathsProvider.future);
  final store = DeviceInfoStore(paths: paths);
  return store.loadOrCreate(appVersion: AppInfo.version);
});

final taskChangeSignalProvider = FutureProvider<TaskChangeSignal>((ref) async {
  final paths = await ref.watch(lifeHudPathsProvider.future);
  final signal = TaskChangeSignal(paths: paths);
  await signal.initialize();
  ref.onDispose(signal.dispose);
  return signal;
});

final taskChangesProvider = StreamProvider<void>((ref) async* {
  final signal = await ref.watch(taskChangeSignalProvider.future);
  yield* signal.stream;
});

final taskRepositoryProvider = FutureProvider<TaskRepository>((ref) async {
  final paths = await ref.watch(lifeHudPathsProvider.future);
  final deviceInfo = await ref.watch(deviceInfoProvider.future);
  final signal = await ref.watch(taskChangeSignalProvider.future);
  return FileTaskRepository(
    paths: paths,
    deviceInfo: deviceInfo,
    configStore: TaskConfigStore(paths: paths, deviceInfo: deviceInfo),
    changeSignal: signal,
  );
});

final dashboardProvider = FutureProvider<TaskDashboard>((ref) async {
  ref.watch(taskChangesProvider);
  final repo = await ref.watch(taskRepositoryProvider.future);
  final now = DateTime.now().toUtc();
  return repo.loadDashboard(now);
});

final historyProvider = FutureProvider<List<CompletedTaskListItem>>((
  ref,
) async {
  ref.watch(taskChangesProvider);
  final repo = await ref.watch(taskRepositoryProvider.future);
  return repo.loadHistory(limit: 100);
});
