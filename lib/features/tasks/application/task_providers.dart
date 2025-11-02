import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart';
import '../../../core/storage/device_info_store.dart';
import '../../../core/storage/lifehud_paths.dart';
import '../../../core/storage/task_config_store.dart';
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

final taskRepositoryProvider = FutureProvider<TaskRepository>((ref) async {
  final paths = await ref.watch(lifeHudPathsProvider.future);
  final deviceInfo = await ref.watch(deviceInfoProvider.future);
  return FileTaskRepository(
    paths: paths,
    deviceInfo: deviceInfo,
    configStore: TaskConfigStore(paths: paths, deviceInfo: deviceInfo),
  );
});

final dashboardProvider = FutureProvider<TaskDashboard>((ref) async {
  final repo = await ref.watch(taskRepositoryProvider.future);
  final now = DateTime.now().toUtc();
  return repo.loadDashboard(now);
});

final historyProvider = FutureProvider<List<CompletedTaskListItem>>((
  ref,
) async {
  final repo = await ref.watch(taskRepositoryProvider.future);
  return repo.loadHistory(limit: 100);
});
