import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lifehud/core/app_info.dart';
import 'package:lifehud/core/storage/device_info_store.dart';
import 'package:lifehud/core/storage/lifehud_paths.dart';
import 'package:lifehud/core/storage/task_config_store.dart';
import 'package:lifehud/core/time/timezone_loader.dart';
import 'package:lifehud/features/overlay/application/overlay_providers.dart';
import 'package:lifehud/features/overlay/domain/overlay_settings.dart';
import 'package:lifehud/features/tasks/application/task_providers.dart';
import 'package:lifehud/features/tasks/data/task_repository.dart';
import 'package:lifehud/features/tasks/presentation/today_tasks_page.dart';
import 'package:lifehud/features/tasks/presentation/add_task_sheet.dart';

import '../../../test_utils/widget_test_utils.dart';

final _binding = TestWidgetsFlutterBinding.ensureInitialized();

void main() {
  setUpAll(() {
    initializeTimeZonesIfNeeded();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('user can add a task end-to-end', (tester) async {
    late Directory tempDir;
    late LifeHudPaths paths;
    late DeviceInfo deviceInfo;
    late TaskConfigStore configStore;
    late FileTaskRepository repository;

    await _binding.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('lifehud_add_task_flow');
      paths = await LifeHudPaths.initialize(overrideRoot: tempDir);
      deviceInfo = await DeviceInfoStore(paths: paths).loadOrCreate(
        appVersion: AppInfo.version,
      );
      configStore = TaskConfigStore(paths: paths, deviceInfo: deviceInfo);
      repository = FileTaskRepository(
        paths: paths,
        deviceInfo: deviceInfo,
        configStore: configStore,
      );
    });

    addTearDown(() async {
      await _binding.runAsync(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    _binding.window.physicalSizeTestValue = const Size(1200, 3000);
    _binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(() {
      _binding.window.clearPhysicalSizeTestValue();
      _binding.window.clearDevicePixelRatioTestValue();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          lifeHudPathsProvider.overrideWith((ref) async => paths),
          deviceInfoProvider.overrideWith((ref) async => deviceInfo),
          taskRepositoryProvider.overrideWith((ref) async => repository),
          overlaySettingsProvider.overrideWith(
            (ref) async => OverlaySettings.defaultSettings,
          ),
        ],
        child: const MaterialApp(home: TodayTasksPage()),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Integration Task'), findsNothing);

    await tester.tap(find.byIcon(Icons.add_task_outlined));
    await tester.pump();
    await pumpUntilVisible(tester, find.byType(AddTaskSheet));

    await tester.enterText(
      find.bySemanticsLabel('Task name'),
      'Integration Task',
    );
    await tester.enterText(
      find.bySemanticsLabel('Description'),
      'Created in integration test',
    );

    final buttonWidget = await pumpUntilMaterialButtonWithLabel(
      tester,
      'Create Task',
    );
    buttonWidget.onPressed?.call();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await pumpUntilVisible(tester, find.text('Integration Task'));
    expect(find.text('Integration Task'), findsOneWidget);
  });
}
