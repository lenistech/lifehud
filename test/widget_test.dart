import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lifehud/features/overlay/application/overlay_providers.dart';
import 'package:lifehud/features/overlay/domain/overlay_settings.dart';
import 'package:lifehud/features/tasks/application/task_providers.dart';
import 'package:lifehud/features/tasks/domain/task_view_models.dart';
import 'package:lifehud/features/tasks/presentation/add_task_sheet.dart';
import 'package:lifehud/features/tasks/presentation/today_tasks_page.dart';

void main() {
  testWidgets('renders dashboard and history tabs', (tester) async {
    final now = DateTime.utc(2025, 11, 1, 12);
    final tasks = [
      TaskListItem(
        taskId: 'task-1',
        label: 'Sample Task',
        description: 'Replace or edit in task-config.json',
        dueAt: now,
        daysUntilDue: 0,
        opacity: 1.0,
        notes: '',
        status: TaskStatus.pending,
        requireNotesOnCompletion: false,
        noteMaxLength: 2000,
        upcomingOccurrences: [now, now.add(const Duration(days: 7))],
      ),
    ];

    final historyItems = [
      CompletedTaskListItem(
        taskId: 'task-1',
        occurrenceId: 'occ-1',
        label: 'Sample Task',
        description: 'Replace or edit in task-config.json',
        dueAt: now,
        completedAt: now,
        notes: 'Done',
        noteMaxLength: 2000,
        upcomingOccurrences: [now.add(const Duration(days: 7))],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardProvider.overrideWith(
            (ref) async =>
                TaskDashboard(reference: now, tasks: tasks, warnings: const []),
          ),
          historyProvider.overrideWith((ref) async => historyItems),
          overlaySettingsProvider.overrideWith(
            (ref) async => OverlaySettings.defaultSettings,
          ),
        ],
        child: const MaterialApp(home: TodayTasksPage()),
      ),
    );

    await tester.pump();

    expect(find.text('Sample Task'), findsOneWidget);
    expect(find.text('Due Today'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Sample Task'), findsOneWidget);
    expect(find.textContaining('Notes: Done'), findsOneWidget);
    expect(find.textContaining('Next runs:'), findsWidgets);
  });

  testWidgets('floating action button opens add task sheet', (tester) async {
    final now = DateTime.utc(2025, 11, 1, 12);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardProvider.overrideWith(
            (ref) async => TaskDashboard(
              reference: now,
              tasks: const <TaskListItem>[],
              warnings: const [],
            ),
          ),
          historyProvider.overrideWith(
            (ref) async => const <CompletedTaskListItem>[],
          ),
          overlaySettingsProvider.overrideWith(
            (ref) async => OverlaySettings.defaultSettings,
          ),
        ],
        child: const MaterialApp(home: TodayTasksPage()),
      ),
    );

    await tester.pump();

    expect(find.byIcon(Icons.add_task_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_task_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(AddTaskSheet), findsOneWidget);
  });
}
