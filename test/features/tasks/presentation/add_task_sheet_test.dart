import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lifehud/features/tasks/domain/task_models.dart';
import 'package:lifehud/features/tasks/presentation/add_task_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('inferDefaultTimeZone', () {
    test('uses timezone abbreviations when available', () {
      expect(inferDefaultTimeZone(timeZoneName: 'PDT'), 'America/Los_Angeles');
      expect(inferDefaultTimeZone(timeZoneName: 'MST'), 'America/Denver');
      expect(inferDefaultTimeZone(timeZoneName: 'CST'), 'America/Chicago');
      expect(inferDefaultTimeZone(timeZoneName: 'EST'), 'America/New_York');
    });

    test('falls back to offset heuristics', () {
      expect(
        inferDefaultTimeZone(offset: const Duration(hours: -7)),
        'America/Los_Angeles',
      );
      expect(
        inferDefaultTimeZone(offset: const Duration(hours: -6)),
        'America/Denver',
      );
      expect(
        inferDefaultTimeZone(offset: const Duration(hours: -5)),
        'America/Chicago',
      );
      expect(
        inferDefaultTimeZone(offset: const Duration(hours: -4)),
        'America/New_York',
      );
    });

    test('returns UTC as a safe fallback', () {
      expect(inferDefaultTimeZone(), 'UTC');
      expect(inferDefaultTimeZone(offset: const Duration(hours: 2)), 'UTC');
    });
  });

  testWidgets('loads stored recurrence preferences', (tester) async {
    SharedPreferences.setMockInitialValues({
      'add_task_time_zone': 'America/Chicago',
      'add_task_recurring_enabled': true,
      'add_task_recurring_preset': 'weekly',
      'add_task_recurring_weekdays': ['1', '3'],
      'add_task_recurring_advanced': true,
      'add_task_recurring_cron': '0 6 * * 1,3',
      'add_task_recurring_monthly_nth_enabled': true,
      'add_task_recurring_monthly_nth_index': 2,
      'add_task_recurring_monthly_nth_weekday': 4,
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: AddTaskSheet())),
      ),
    );

    await tester.pumpAndSettle();

    final dropdownFinder = find.byType(DropdownButtonFormField<String>);
    final dropdownState = tester.state<FormFieldState<String>>(dropdownFinder);
    expect(dropdownState.value, 'America/Chicago');
    expect(find.text('0 6 * * 1,3'), findsOneWidget);
    expect(find.text('Advanced cron expression'), findsOneWidget);
    expect(find.text('Advanced cron expression'), findsOneWidget);
  });

  testWidgets('monthly nth weekday preset builds cron preview', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: AddTaskSheet())),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Make this a recurring task'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byType(DropdownButtonFormField<TaskRecurrencePreset>),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Monthly').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.text('On the nth weekday of the month').last,
    );
    await tester.tap(find.text('On the nth weekday of the month').last);
    await tester.pumpAndSettle();

    expect(find.text('On the nth weekday of the month'), findsOneWidget);
  });

  testWidgets('shows cron validation message when expression invalid', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: AddTaskSheet())),
      ),
    );

    await tester.pumpAndSettle();

    await tester.tap(find.text('Make this a recurring task'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Advanced cron expression'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(cronFieldKey), '* *');
    await tester.pumpAndSettle();

    expect(find.textContaining('Cron expression must include'), findsOneWidget);
  });

  testWidgets('prefills fields when editing existing task', (tester) async {
    final now = DateTime.utc(2024, 10, 1, 12);
    final definition = TaskDefinition(
      id: 'task-123',
      slug: 'task-123',
      label: 'Weekly Standup',
      description: 'Join call with the team',
      enabled: true,
      timeZone: 'America/New_York',
      schedule: ScheduleDefinition(
        type: ScheduleType.recurring,
        cron: '0 6 * * 1,3',
        dueDate: null,
        startDate: now,
        endDate: null,
        skipHolidays: false,
        exceptions: const [],
      ),
      display: DisplayDefinition(tierOverrides: const []),
      notes: const NotesDefinition(requireOnCompletion: true, maxLength: 1500),
      metadata: TaskMetadata(
        createdAt: now.subtract(const Duration(days: 10)),
        createdDeviceId: 'device-a',
        updatedAt: now.subtract(const Duration(days: 5)),
        updatedDeviceId: 'device-a',
      ),
    );
    final occurrence = TaskOccurrence(
      taskId: definition.id,
      occurrenceId: 'occ-1',
      status: 'pending',
      dueAt: now.add(const Duration(days: 1)),
      lastShownOpacity: 1.0,
      notes: '',
      history: OccurrenceHistory(
        createdAt: now.subtract(const Duration(days: 1)),
        createdDeviceId: 'device-a',
        generatedBy: 'create-task',
        generatedByDeviceId: 'device-a',
        lastUpdatedAt: now.subtract(const Duration(days: 1)),
        lastUpdatedDeviceId: 'device-a',
      ),
    );

    final editable = EditableTask(
      definition: definition,
      activeOccurrence: occurrence,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: AddTaskSheet(initialData: editable)),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Edit Task'), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'Weekly Standup'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(TextFormField, 'Join call with the team'),
      findsOneWidget,
    );

    final timezoneField = tester.state<FormFieldState<String>>(
      find.byType(DropdownButtonFormField<String>),
    );
    expect(timezoneField.value, 'America/New_York');

    final recurringSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Make this a recurring task'),
    );
    expect(recurringSwitch.value, isTrue);

    final advancedSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Advanced cron expression'),
    );
    expect(advancedSwitch.value, isFalse);

    final requireNotesSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Require notes on completion'),
    );
    expect(requireNotesSwitch.value, isTrue);

    final mondayChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Mon'),
    );
    expect(mondayChip.selected, isTrue);

    final wednesdayChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Wed'),
    );
    expect(wednesdayChip.selected, isTrue);

    final tuesdayChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Tue'),
    );
    expect(tuesdayChip.selected, isFalse);

    expect(find.text('1500'), findsOneWidget);
  });
}
