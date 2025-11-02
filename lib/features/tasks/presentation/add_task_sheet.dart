import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/timezone_loader.dart';
import '../application/task_providers.dart';
import '../domain/cron_schedule.dart';
import '../domain/task_models.dart';

enum TaskRecurrencePreset { daily, weekly, monthly }

enum MonthlyRecurrenceMode { dayOfMonth, nthWeekday }

enum TaskEditorOutcome { created, updated }

const List<String> _supportedTimeZones = [
  'UTC',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
];

const List<String> _weekdayLabels = [
  'Sun',
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
];

const cronFieldKey = ValueKey('add-task-cron-field');
const List<String> _nthLabels = ['1st', '2nd', '3rd', '4th', '5th'];

const _prefsKeyTimezone = 'add_task_time_zone';
const _prefsKeyRecurringEnabled = 'add_task_recurring_enabled';
const _prefsKeyPreset = 'add_task_recurring_preset';
const _prefsKeyWeeklyDays = 'add_task_recurring_weekdays';
const _prefsKeyMonthlyDay = 'add_task_recurring_monthday';
const _prefsKeyAdvancedCron = 'add_task_recurring_advanced';
const _prefsKeyCron = 'add_task_recurring_cron';
const _prefsKeyMonthlyNthEnabled = 'add_task_recurring_monthly_nth_enabled';
const _prefsKeyMonthlyNthIndex = 'add_task_recurring_monthly_nth_index';
const _prefsKeyMonthlyNthWeekday = 'add_task_recurring_monthly_nth_weekday';

@visibleForTesting
String inferDefaultTimeZone({String? timeZoneName, Duration? offset}) {
  final upperName = timeZoneName?.toUpperCase() ?? '';
  if (upperName.contains('PDT') || upperName.contains('PST')) {
    return 'America/Los_Angeles';
  }
  if (upperName.contains('MDT') || upperName.contains('MST')) {
    return 'America/Denver';
  }
  if (upperName.contains('CDT') || upperName.contains('CST')) {
    return 'America/Chicago';
  }
  if (upperName.contains('EDT') || upperName.contains('EST')) {
    return 'America/New_York';
  }

  final hours = offset?.inHours;
  switch (hours) {
    case -7:
    case -8:
      return 'America/Los_Angeles';
    case -6:
      return 'America/Denver';
    case -5:
      return 'America/Chicago';
    case -4:
      return 'America/New_York';
    default:
      return 'UTC';
  }
}

class AddTaskSheet extends ConsumerStatefulWidget {
  const AddTaskSheet({super.key, this.initialData});

  final EditableTask? initialData;

  bool get isEditing => initialData != null;

  @override
  ConsumerState<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends ConsumerState<AddTaskSheet> {
  final _formKey = GlobalKey<FormState>();
  final _labelController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _noteLengthController = TextEditingController(text: '2000');
  final TextEditingController _monthlyDayController = TextEditingController();
  final TextEditingController _cronController = TextEditingController();

  bool get _isEditing => widget.isEditing;

  late DateTime _selectedDateTime;
  String _selectedTimeZone = _supportedTimeZones.first;
  late List<String> _timeZoneOptions;
  bool _requireNotes = false;
  bool _isRecurring = false;
  bool _useAdvancedCron = false;
  bool _saving = false;

  TaskRecurrencePreset _recurrencePreset = TaskRecurrencePreset.daily;
  Set<int> _weeklySelection = <int>{};
  MonthlyRecurrenceMode _monthlyMode = MonthlyRecurrenceMode.dayOfMonth;
  int _monthlyNthIndex = 0;
  int _monthlyNthWeekday = 1;

  bool _weeklyTouched = false;
  bool _monthlyTouched = false;
  bool _cronTouched = false;

  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    initializeTimeZonesIfNeeded();
    _timeZoneOptions = List<String>.of(_supportedTimeZones);

    final editing = widget.initialData;
    if (editing != null) {
      _initializeFromEditable(editing);
      return;
    }

    final now = DateTime.now();
    final roundedNow = DateTime(now.year, now.month, now.day, now.hour);
    _selectedDateTime = roundedNow.add(const Duration(hours: 1));

    final inferred = inferDefaultTimeZone(
      timeZoneName: DateTime.now().timeZoneName,
      offset: DateTime.now().timeZoneOffset,
    );
    if (_timeZoneOptions.contains(inferred)) {
      _selectedTimeZone = inferred;
    }

    _weeklySelection = {_cronWeekdayFromDateTime(_selectedDateTime)};
    _monthlyDayController.text = _selectedDateTime.day.toString();
    _monthlyNthWeekday = _cronWeekdayFromDateTime(_selectedDateTime);
    _monthlyNthIndex = ((_selectedDateTime.day - 1) ~/ 7).clamp(0, 4);

    unawaited(_loadPreferences());
  }

  Future<void> _loadPreferences() async {
    if (_isEditing) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final storedTz = prefs.getString(_prefsKeyTimezone);
    final recurringEnabled = prefs.getBool(_prefsKeyRecurringEnabled);
    final presetName = prefs.getString(_prefsKeyPreset);
    final weeklyDaysRaw = prefs.getStringList(_prefsKeyWeeklyDays);
    final monthlyDay = prefs.getInt(_prefsKeyMonthlyDay);
    final advancedCron = prefs.getBool(_prefsKeyAdvancedCron);
    final cron = prefs.getString(_prefsKeyCron);
    final monthlyNthEnabled = prefs.getBool(_prefsKeyMonthlyNthEnabled);
    final monthlyNthIndex = prefs.getInt(_prefsKeyMonthlyNthIndex);
    final monthlyNthWeekday = prefs.getInt(_prefsKeyMonthlyNthWeekday);

    if (!mounted) {
      _prefs = prefs;
      return;
    }

    setState(() {
      _prefs = prefs;
      if (storedTz != null && _timeZoneOptions.contains(storedTz)) {
        _selectedTimeZone = storedTz;
      }
      if (recurringEnabled != null) {
        _isRecurring = recurringEnabled;
      }
      if (presetName != null) {
        _recurrencePreset = TaskRecurrencePreset.values.firstWhere(
          (value) => value.name == presetName,
          orElse: () => _recurrencePreset,
        );
      }
      if (weeklyDaysRaw != null && weeklyDaysRaw.isNotEmpty) {
        _weeklySelection = weeklyDaysRaw
            .map((value) => int.tryParse(value) ?? 0)
            .toSet();
        _weeklyTouched = true;
      }
      if (monthlyDay != null && monthlyDay >= 1 && monthlyDay <= 31) {
        _monthlyDayController.text = monthlyDay.toString();
        _monthlyTouched = true;
      }
      if (advancedCron != null) {
        _useAdvancedCron = advancedCron;
      }
      if (cron != null && cron.isNotEmpty) {
        _cronController.text = cron;
        _cronTouched = true;
      }
      if (monthlyNthEnabled != null) {
        _monthlyMode = monthlyNthEnabled
            ? MonthlyRecurrenceMode.nthWeekday
            : MonthlyRecurrenceMode.dayOfMonth;
      }
      if (monthlyNthIndex != null) {
        _monthlyNthIndex = monthlyNthIndex.clamp(0, 4);
      }
      if (monthlyNthWeekday != null) {
        _monthlyNthWeekday = monthlyNthWeekday.clamp(0, 6);
      }
    });
  }

  void _initializeFromEditable(EditableTask editable) {
    final definition = editable.definition;
    final occurrence = editable.activeOccurrence;

    final fallbackUtc = definition.schedule.dueDate ?? DateTime.now().toUtc();
    final dueUtc = occurrence?.dueAt ?? fallbackUtc;
    final dueLocal = dueUtc.toLocal();
    _selectedDateTime = DateTime(
      dueLocal.year,
      dueLocal.month,
      dueLocal.day,
      dueLocal.hour,
      dueLocal.minute,
    );

    if (!_timeZoneOptions.contains(definition.timeZone)) {
      _timeZoneOptions = [..._timeZoneOptions, definition.timeZone];
    }
    _selectedTimeZone = definition.timeZone;

    _labelController.text = definition.label;
    _descriptionController.text = definition.description;
    _requireNotes = definition.notes.requireOnCompletion;
    _noteLengthController.text = definition.notes.maxLength?.toString() ?? '';

    _isRecurring = definition.schedule.type == ScheduleType.recurring;
    _recurrencePreset = TaskRecurrencePreset.daily;
    _weeklySelection = {_cronWeekdayFromDateTime(_selectedDateTime)};
    _monthlyMode = MonthlyRecurrenceMode.dayOfMonth;
    _monthlyDayController.text = _selectedDateTime.day.toString();
    _monthlyNthWeekday = _cronWeekdayFromDateTime(_selectedDateTime);
    _monthlyNthIndex = ((_selectedDateTime.day - 1) ~/ 7).clamp(0, 4);

    if (_isRecurring) {
      final cron = definition.schedule.cron ?? '';
      _cronController.text = cron;
      final recognized = _tryPopulateRecurrenceFromSchedule(cron: cron);
      _useAdvancedCron = !recognized;
      if (!recognized) {
        _cronTouched = true;
      }
    } else {
      _useAdvancedCron = false;
    }
  }

  Future<void> _persistPreferences() async {
    if (_isEditing) {
      return;
    }
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setString(_prefsKeyTimezone, _selectedTimeZone);
    await prefs.setBool(_prefsKeyRecurringEnabled, _isRecurring);
    await prefs.setString(_prefsKeyPreset, _recurrencePreset.name);
    await prefs.setStringList(
      _prefsKeyWeeklyDays,
      _weeklySelection.map((value) => value.toString()).toList(),
    );
    final monthDay = int.tryParse(_monthlyDayController.text.trim());
    if (monthDay != null) {
      await prefs.setInt(_prefsKeyMonthlyDay, monthDay);
    }
    await prefs.setBool(_prefsKeyAdvancedCron, _useAdvancedCron);
    await prefs.setString(_prefsKeyCron, _cronController.text.trim());
    await prefs.setBool(
      _prefsKeyMonthlyNthEnabled,
      _monthlyMode == MonthlyRecurrenceMode.nthWeekday,
    );
    await prefs.setInt(_prefsKeyMonthlyNthIndex, _monthlyNthIndex);
    await prefs.setInt(_prefsKeyMonthlyNthWeekday, _monthlyNthWeekday);
    _prefs = prefs;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _descriptionController.dispose();
    _noteLengthController.dispose();
    _monthlyDayController.dispose();
    _cronController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final zonedDue = _currentZonedDue();
    final isEditing = _isEditing;
    final headerLabel = isEditing ? 'Edit Task' : 'Add Task';
    final actionLabel = isEditing ? 'Update Task' : 'Create Task';
    final actionIcon = isEditing ? Icons.save_outlined : Icons.check;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: 24 + viewInsets,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headerLabel,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                _buildLabelField(),
                const SizedBox(height: 12),
                _buildDescriptionField(),
                const SizedBox(height: 12),
                _DueDateTile(
                  dateTime: _selectedDateTime,
                  onChanged: (value) {
                    setState(() {
                      _selectedDateTime = value;
                      if (!_weeklyTouched) {
                        _weeklySelection = {_cronWeekdayFromDateTime(value)};
                      }
                      if (!_monthlyTouched) {
                        _monthlyDayController.text = value.day.toString();
                      }
                      if (_useAdvancedCron && !_cronTouched) {
                        _cronController.text = _defaultCronForPreset(
                          _currentZonedDue(),
                        );
                      }
                    });
                    unawaited(_persistPreferences());
                  },
                ),
                const SizedBox(height: 12),
                _buildTimezoneField(),
                const SizedBox(height: 12),
                _buildRecurrenceControls(zonedDue),
                const SizedBox(height: 12),
                _buildPreview(context, zonedDue),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Require notes on completion'),
                  value: _requireNotes,
                  onChanged: (value) {
                    setState(() => _requireNotes = value);
                  },
                ),
                TextFormField(
                  controller: _noteLengthController,
                  decoration: const InputDecoration(
                    labelText: 'Note length limit',
                    helperText: 'Leave blank to use default (2000 characters)',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      child: const Text('Cancel'),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(actionIcon),
                      label: Text(actionLabel),
                      onPressed: _saving ? null : () => _submit(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextFormField _buildLabelField() {
    return TextFormField(
      controller: _labelController,
      autofocus: true,
      decoration: const InputDecoration(
        labelText: 'Task name',
        hintText: 'Monthly rent, Water plants…',
      ),
      textInputAction: TextInputAction.next,
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Enter a task name';
        }
        return null;
      },
    );
  }

  TextFormField _buildDescriptionField() {
    return TextFormField(
      controller: _descriptionController,
      decoration: const InputDecoration(
        labelText: 'Description',
        hintText: 'Optional context or instructions',
      ),
      minLines: 1,
      maxLines: 3,
    );
  }

  Widget _buildTimezoneField() {
    return DropdownButtonFormField<String>(
      value: _selectedTimeZone,
      decoration: const InputDecoration(labelText: 'Time zone'),
      items: _timeZoneOptions
          .map((zone) => DropdownMenuItem(value: zone, child: Text(zone)))
          .toList(),
      onChanged: (value) {
        if (value == null) return;
        setState(() => _selectedTimeZone = value);
        unawaited(_persistPreferences());
      },
    );
  }

  Widget _buildRecurrenceControls(tz.TZDateTime zonedDue) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Make this a recurring task'),
          value: _isRecurring,
          onChanged: (value) {
            setState(() {
              _isRecurring = value;
              if (!value) {
                _useAdvancedCron = false;
              } else if (_weeklySelection.isEmpty) {
                _weeklySelection = {
                  _cronWeekdayFromDateTime(_selectedDateTime),
                };
              }
            });
            unawaited(_persistPreferences());
          },
        ),
        if (_isRecurring) ...[
          DropdownButtonFormField<TaskRecurrencePreset>(
            value: _recurrencePreset,
            decoration: const InputDecoration(labelText: 'Recurrence pattern'),
            items: TaskRecurrencePreset.values
                .map(
                  (preset) => DropdownMenuItem(
                    value: preset,
                    child: Text(_presetLabel(preset)),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _recurrencePreset = value;
                if (value == TaskRecurrencePreset.weekly &&
                    _weeklySelection.isEmpty) {
                  _weeklySelection = {
                    _cronWeekdayFromDateTime(_selectedDateTime),
                  };
                }
                if (value == TaskRecurrencePreset.monthly && !_monthlyTouched) {
                  _monthlyDayController.text = _selectedDateTime.day.toString();
                }
              });
              unawaited(_persistPreferences());
            },
          ),
          const SizedBox(height: 12),
          if (!_useAdvancedCron) _buildPresetSpecificControls(),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Advanced cron expression'),
            subtitle: const Text('Override presets with a 5-part cron string'),
            value: _useAdvancedCron,
            onChanged: (value) {
              setState(() {
                _useAdvancedCron = value;
                if (value && _cronController.text.trim().isEmpty) {
                  _cronController.text = _defaultCronForPreset(zonedDue);
                }
              });
              unawaited(_persistPreferences());
            },
          ),
          if (_useAdvancedCron)
            TextFormField(
              key: cronFieldKey,
              controller: _cronController,
              decoration: const InputDecoration(
                labelText: 'Cron expression',
                helperText:
                    'Format: minute hour day-of-month month day-of-week',
              ),
              onChanged: (_) {
                setState(() {
                  _cronTouched = true;
                });
                unawaited(_persistPreferences());
              },
            ),
        ],
      ],
    );
  }

  Widget _buildPresetSpecificControls() {
    switch (_recurrencePreset) {
      case TaskRecurrencePreset.daily:
        return const SizedBox.shrink();
      case TaskRecurrencePreset.weekly:
        return Wrap(
          spacing: 8,
          children: List.generate(7, (index) {
            final selected = _weeklySelection.contains(index);
            return FilterChip(
              label: Text(_weekdayLabels[index]),
              selected: selected,
              onSelected: (value) {
                setState(() {
                  _weeklyTouched = true;
                  if (value) {
                    _weeklySelection = {..._weeklySelection, index};
                  } else {
                    _weeklySelection = {..._weeklySelection}..remove(index);
                    if (_weeklySelection.isEmpty) {
                      _weeklySelection = {index};
                    }
                  }
                });
                unawaited(_persistPreferences());
              },
            );
          }),
        );
      case TaskRecurrencePreset.monthly:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RadioListTile<MonthlyRecurrenceMode>(
              contentPadding: EdgeInsets.zero,
              title: const Text('On a specific day of the month'),
              value: MonthlyRecurrenceMode.dayOfMonth,
              groupValue: _monthlyMode,
              onChanged: (value) {
                if (value == null) return;
                setState(() => _monthlyMode = value);
                unawaited(_persistPreferences());
              },
            ),
            if (_monthlyMode == MonthlyRecurrenceMode.dayOfMonth)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: TextFormField(
                  controller: _monthlyDayController,
                  decoration: const InputDecoration(
                    labelText: 'Day of month',
                    helperText: '1-31',
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (_) {
                    setState(() {
                      _monthlyTouched = true;
                    });
                    unawaited(_persistPreferences());
                  },
                ),
              ),
            RadioListTile<MonthlyRecurrenceMode>(
              contentPadding: EdgeInsets.zero,
              title: const Text('On the nth weekday of the month'),
              value: MonthlyRecurrenceMode.nthWeekday,
              groupValue: _monthlyMode,
              onChanged: (value) {
                if (value == null) return;
                setState(() => _monthlyMode = value);
                unawaited(_persistPreferences());
              },
            ),
            if (_monthlyMode == MonthlyRecurrenceMode.nthWeekday)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _monthlyNthIndex,
                        decoration: const InputDecoration(
                          labelText: 'Which week',
                        ),
                        items: List.generate(
                          _nthLabels.length,
                          (index) => DropdownMenuItem(
                            value: index,
                            child: Text(_nthLabels[index]),
                          ),
                        ),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _monthlyNthIndex = value);
                          unawaited(_persistPreferences());
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _monthlyNthWeekday,
                        decoration: const InputDecoration(labelText: 'Weekday'),
                        items: List.generate(
                          7,
                          (index) => DropdownMenuItem(
                            value: index,
                            child: Text(_weekdayLabels[index]),
                          ),
                        ),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _monthlyNthWeekday = value);
                          unawaited(_persistPreferences());
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
    }
  }

  Widget _buildPreview(BuildContext context, tz.TZDateTime zonedDue) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);

    if (!_isRecurring) {
      final formatted =
          '${localizations.formatMediumDate(_selectedDateTime)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(_selectedDateTime))} ($_selectedTimeZone)';
      return Text('Next occurrence: $formatted');
    }

    String cron;
    if (_useAdvancedCron) {
      cron = _cronController.text.trim().isEmpty
          ? _defaultCronForPreset(zonedDue)
          : _cronController.text.trim();
      if (!_looksLikeCron(cron)) {
        return Text(
          'Cron expression must include five space-separated fields.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
          ),
        );
      }
    } else {
      cron = _defaultCronForPreset(zonedDue);
    }

    try {
      final occurrences = _previewOccurrences(
        cronExpression: cron,
        timeZone: _selectedTimeZone,
        startUtc: zonedDue.toUtc(),
        count: 3,
      );
      final location = locationForZone(_selectedTimeZone);
      final formatted = occurrences
          .map((utc) => tz.TZDateTime.from(utc, location))
          .map(
            (zoned) =>
                '${localizations.formatMediumDate(zoned)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(zoned))}',
          )
          .toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Next occurrences ($_selectedTimeZone):'),
          ...formatted.map((line) => Text('• $line')),
        ],
      );
    } catch (error) {
      return Text(
        'Unable to preview schedule: $error',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.error,
        ),
      );
    }
  }

  Future<void> _submit(BuildContext context) async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final repo = await ref.read(taskRepositoryProvider.future);

    final noteLengthText = _noteLengthController.text.trim();
    int? noteLength;
    if (noteLengthText.isNotEmpty) {
      noteLength = int.tryParse(noteLengthText);
      if (noteLength == null || noteLength <= 0) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Enter a positive number for note length.'),
          ),
        );
        setState(() => _saving = false);
        return;
      }
    }

    final zonedDue = _currentZonedDue();

    String? cronOverride;
    Set<int>? weeklyDays;
    int? monthlyDay;

    if (_isRecurring) {
      if (_useAdvancedCron) {
        cronOverride = _cronController.text.trim();
        if (!_looksLikeCron(cronOverride)) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Enter a valid 5-part cron expression.'),
            ),
          );
          setState(() => _saving = false);
          return;
        }
      } else {
        switch (_recurrencePreset) {
          case TaskRecurrencePreset.daily:
            break;
          case TaskRecurrencePreset.weekly:
            weeklyDays = {..._weeklySelection};
            if (weeklyDays.isEmpty) {
              messenger.showSnackBar(
                const SnackBar(content: Text('Select at least one weekday.')),
              );
              setState(() => _saving = false);
              return;
            }
            break;
          case TaskRecurrencePreset.monthly:
            if (_monthlyMode == MonthlyRecurrenceMode.dayOfMonth) {
              monthlyDay = int.tryParse(_monthlyDayController.text.trim());
              if (monthlyDay == null || monthlyDay < 1 || monthlyDay > 31) {
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Enter a day between 1 and 31.'),
                  ),
                );
                setState(() => _saving = false);
                return;
              }
            }
            break;
        }
      }
    }

    final schedule = _buildSchedule(
      zonedDue: zonedDue,
      advancedCron: cronOverride,
      weeklyDays: weeklyDays,
      monthlyDay: monthlyDay,
    );

    final initialDueUtc = zonedDue.toUtc();
    final trimmedLabel = _labelController.text.trim();

    try {
      if (!_isEditing) {
        await repo.createTask(
          label: _labelController.text,
          description: _descriptionController.text,
          timeZone: _selectedTimeZone,
          schedule: schedule,
          initialDueDateUtc: initialDueUtc,
          requireNotesOnCompletion: _requireNotes,
          noteMaxLength: noteLength,
        );
        await _persistPreferences();
        if (!mounted) return;
        ref.invalidate(dashboardProvider);
        ref.invalidate(historyProvider);
        Navigator.of(context).pop(TaskEditorOutcome.created);
        messenger.showSnackBar(
          SnackBar(content: Text('Task "$trimmedLabel" created.')),
        );
      } else {
        final taskId = widget.initialData!.definition.id;
        await repo.updateTask(
          taskId: taskId,
          label: _labelController.text,
          description: _descriptionController.text,
          timeZone: _selectedTimeZone,
          schedule: schedule,
          initialDueDateUtc: initialDueUtc,
          requireNotesOnCompletion: _requireNotes,
          noteMaxLength: noteLength,
        );
        if (!mounted) return;
        ref.invalidate(dashboardProvider);
        ref.invalidate(historyProvider);
        Navigator.of(context).pop(TaskEditorOutcome.updated);
        messenger.showSnackBar(
          SnackBar(content: Text('Task "$trimmedLabel" updated.')),
        );
      }
    } on StateError catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      setState(() => _saving = false);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Unable to create task: $error')),
      );
      setState(() => _saving = false);
    }
  }

  bool _tryPopulateRecurrenceFromSchedule({required String cron}) {
    final trimmed = cron.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length != 5) {
      return false;
    }

    final minutePart = parts[0];
    final hourPart = parts[1];
    final dayOfMonthPart = parts[2];
    final monthPart = parts[3];
    final dayOfWeekPart = parts[4];

    final minute = int.tryParse(minutePart);
    final hour = int.tryParse(hourPart);
    if (minute != null && hour != null) {
      _selectedDateTime = DateTime(
        _selectedDateTime.year,
        _selectedDateTime.month,
        _selectedDateTime.day,
        hour,
        minute,
      );
    }

    if (monthPart != '*') {
      return false;
    }

    bool isWildcard(String value) => value == '*' || value == '?';

    final dayOfMonthWildcard = isWildcard(dayOfMonthPart);
    final dayOfWeekWildcard = isWildcard(dayOfWeekPart);

    if (dayOfMonthWildcard && dayOfWeekWildcard) {
      _recurrencePreset = TaskRecurrencePreset.daily;
      return true;
    }

    if (dayOfMonthWildcard && !dayOfWeekWildcard) {
      final segments = dayOfWeekPart.split(',');
      final parsed = <int>{};
      for (final segment in segments) {
        final value = int.tryParse(segment.trim());
        if (value == null || value < 0 || value > 6) {
          return false;
        }
        parsed.add(value);
      }
      if (parsed.isEmpty) {
        return false;
      }
      _recurrencePreset = TaskRecurrencePreset.weekly;
      _weeklySelection = parsed;
      return true;
    }

    if (!dayOfMonthWildcard && dayOfWeekWildcard) {
      final day = int.tryParse(dayOfMonthPart);
      if (day == null || day < 1 || day > 31) {
        return false;
      }
      _recurrencePreset = TaskRecurrencePreset.monthly;
      _monthlyMode = MonthlyRecurrenceMode.dayOfMonth;
      _monthlyDayController.text = day.toString();
      return true;
    }

    if (!dayOfMonthWildcard && !dayOfWeekWildcard) {
      final ranges = ['1-7', '8-14', '15-21', '22-28', '29-31'];
      final index = ranges.indexOf(dayOfMonthPart);
      final weekday = int.tryParse(dayOfWeekPart);
      if (index == -1 || weekday == null || weekday < 0 || weekday > 6) {
        return false;
      }
      _recurrencePreset = TaskRecurrencePreset.monthly;
      _monthlyMode = MonthlyRecurrenceMode.nthWeekday;
      _monthlyNthIndex = index;
      _monthlyNthWeekday = weekday;
      return true;
    }

    return false;
  }

  ScheduleDefinition _buildSchedule({
    required tz.TZDateTime zonedDue,
    String? advancedCron,
    Set<int>? weeklyDays,
    int? monthlyDay,
  }) {
    if (!_isRecurring) {
      final dueUtc = zonedDue.toUtc();
      return ScheduleDefinition(
        type: ScheduleType.single,
        dueDate: dueUtc,
        startDate: dueUtc,
        endDate: null,
        cron: null,
        skipHolidays: false,
        exceptions: const [],
      );
    }

    if (_useAdvancedCron) {
      final cron = (advancedCron ?? _cronController.text).trim();
      return ScheduleDefinition(
        type: ScheduleType.recurring,
        cron: cron,
        dueDate: null,
        startDate: zonedDue.toUtc(),
        endDate: null,
        skipHolidays: false,
        exceptions: const [],
      );
    }

    final minute = zonedDue.minute;
    final hour = zonedDue.hour;
    switch (_recurrencePreset) {
      case TaskRecurrencePreset.daily:
        return _cronSchedule('$minute $hour * * *', zonedDue);
      case TaskRecurrencePreset.weekly:
        final days = (weeklyDays ?? _weeklySelection).toList()..sort();
        final cron = '$minute $hour * * ${days.join(',')}';
        return _cronSchedule(cron, zonedDue);
      case TaskRecurrencePreset.monthly:
        if (_monthlyMode == MonthlyRecurrenceMode.nthWeekday) {
          final cron = _cronForMonthlyNth(zonedDue, minute: minute, hour: hour);
          return _cronSchedule(cron, zonedDue);
        }
        final day =
            monthlyDay ??
            int.tryParse(_monthlyDayController.text.trim()) ??
            zonedDue.day;
        final cron = '$minute $hour $day * *';
        return _cronSchedule(cron, zonedDue);
    }
  }

  ScheduleDefinition _cronSchedule(String cron, tz.TZDateTime zonedDue) {
    return ScheduleDefinition(
      type: ScheduleType.recurring,
      cron: cron,
      dueDate: null,
      startDate: zonedDue.toUtc(),
      endDate: null,
      skipHolidays: false,
      exceptions: const [],
    );
  }

  tz.TZDateTime _currentZonedDue() {
    final location = locationForZone(_selectedTimeZone);
    return tz.TZDateTime(
      location,
      _selectedDateTime.year,
      _selectedDateTime.month,
      _selectedDateTime.day,
      _selectedDateTime.hour,
      _selectedDateTime.minute,
    );
  }

  String _defaultCronForPreset(tz.TZDateTime zonedDue) {
    final minute = zonedDue.minute;
    final hour = zonedDue.hour;
    switch (_recurrencePreset) {
      case TaskRecurrencePreset.daily:
        return '$minute $hour * * *';
      case TaskRecurrencePreset.weekly:
        final days =
            (_weeklySelection.isEmpty
                    ? {_cronWeekdayFromDateTime(_selectedDateTime)}
                    : _weeklySelection)
                .toList()
              ..sort();
        return '$minute $hour * * ${days.join(',')}';
      case TaskRecurrencePreset.monthly:
        if (_monthlyMode == MonthlyRecurrenceMode.nthWeekday) {
          return _cronForMonthlyNth(zonedDue, minute: minute, hour: hour);
        }
        final day =
            int.tryParse(_monthlyDayController.text.trim()) ??
            _selectedDateTime.day;
        return '$minute $hour $day * *';
    }
  }

  bool _looksLikeCron(String? value) {
    if (value == null) return false;
    final parts = value.trim().split(RegExp(r'\s+'));
    return parts.length == 5 && parts.every((part) => part.isNotEmpty);
  }

  String _cronForMonthlyNth(
    tz.TZDateTime zonedDue, {
    required int minute,
    required int hour,
  }) {
    final range = _nthWeekdayRange(_monthlyNthIndex);
    final weekday = _monthlyNthWeekday.clamp(0, 6);
    return '$minute $hour $range * $weekday';
  }

  String _nthWeekdayRange(int index) {
    switch (index) {
      case 0:
        return '1-7';
      case 1:
        return '8-14';
      case 2:
        return '15-21';
      case 3:
        return '22-28';
      case 4:
        return '29-31';
      default:
        return '1-7';
    }
  }

  List<DateTime> _previewOccurrences({
    required String cronExpression,
    required String timeZone,
    required DateTime startUtc,
    int count = 3,
  }) {
    final results = <DateTime>[];
    var reference = DateTime.now().toUtc().isAfter(startUtc)
        ? DateTime.now().toUtc().subtract(const Duration(minutes: 1))
        : startUtc.subtract(const Duration(minutes: 1));
    for (var i = 0; i < count; i++) {
      final next = nextCronOccurrenceUtc(
        cronExpression: cronExpression,
        timeZone: timeZone,
        referenceUtc: reference,
        startDateUtc: startUtc,
        endDateUtc: null,
        exceptionsUtc: const [],
        skipHolidays: false,
      );
      results.add(next);
      reference = next;
    }
    return results;
  }
}

int _cronWeekdayFromDateTime(DateTime dateTime) => dateTime.weekday % 7;

String _presetLabel(TaskRecurrencePreset preset) {
  switch (preset) {
    case TaskRecurrencePreset.daily:
      return 'Daily';
    case TaskRecurrencePreset.weekly:
      return 'Weekly';
    case TaskRecurrencePreset.monthly:
      return 'Monthly';
  }
}

class _DueDateTile extends StatelessWidget {
  const _DueDateTile({required this.dateTime, required this.onChanged});

  final DateTime dateTime;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final dateLabel =
        '${localizations.formatMediumDate(dateTime)} • ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(dateTime))}';

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Due date & time'),
      subtitle: Text(dateLabel),
      onTap: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: dateTime,
          firstDate: DateTime.now().subtract(const Duration(days: 1)),
          lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
        );
        if (date == null) return;

        final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(dateTime),
        );
        if (time == null) return;

        final combined = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        );
        onChanged(combined);
      },
    );
  }
}
