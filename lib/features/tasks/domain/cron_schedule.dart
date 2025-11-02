import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/timezone_loader.dart';
import 'task_models.dart';

DateTime nextCronOccurrenceUtc({
  required String cronExpression,
  required String timeZone,
  required DateTime referenceUtc,
  DateTime? startDateUtc,
  DateTime? endDateUtc,
  List<DateTime> exceptionsUtc = const [],
  bool skipHolidays = false,
}) {
  initializeTimeZonesIfNeeded();
  final location = locationForZone(timeZone);
  final startTz = toLocationTime(location, referenceUtc);
  final minStart = startDateUtc != null
      ? toLocationTime(location, startDateUtc)
      : null;
  final maxEnd = endDateUtc != null
      ? toLocationTime(location, endDateUtc)
      : null;
  final exceptionSet = exceptionsUtc
      .map((d) => DateTime.utc(d.year, d.month, d.day))
      .toSet();

  final cron = _CronExpression.parse(cronExpression);

  var candidate = _roundUpToMinute(startTz);
  candidate = candidate.add(const Duration(minutes: 1));

  if (minStart != null && candidate.isBefore(minStart)) {
    candidate = _roundUpToMinute(minStart);
  }

  const maxIterations = 525600; // roughly one year of minutes
  for (var i = 0; i < maxIterations; i++) {
    if (maxEnd != null && candidate.isAfter(maxEnd)) {
      throw StateError('Cron expression exceeded endDate limit');
    }

    if (_isExcluded(candidate, exceptionSet, skipHolidays)) {
      candidate = candidate.add(const Duration(minutes: 1));
      continue;
    }

    if (cron.matches(candidate)) {
      return toUtc(candidate);
    }

    candidate = candidate.add(const Duration(minutes: 1));
  }

  throw StateError(
    'Unable to compute next occurrence for cron: $cronExpression',
  );
}

DateTime initialDueUtc(TaskDefinition task, DateTime referenceUtc) {
  if (task.schedule.type == ScheduleType.single) {
    return task.schedule.dueDate ?? referenceUtc;
  }

  final cron = task.schedule.cron ?? '0 12 * * *';
  return nextCronOccurrenceUtc(
    cronExpression: cron,
    timeZone: task.timeZone,
    referenceUtc: referenceUtc,
    startDateUtc: task.schedule.startDate,
    endDateUtc: task.schedule.endDate,
    exceptionsUtc: task.schedule.exceptions,
    skipHolidays: task.schedule.skipHolidays,
  );
}

DateTime nextAfterOccurrenceUtc(TaskDefinition task, TaskOccurrence previous) {
  if (task.schedule.type == ScheduleType.single) {
    return previous.dueAt;
  }

  final cron = task.schedule.cron ?? '0 12 * * *';
  return nextCronOccurrenceUtc(
    cronExpression: cron,
    timeZone: task.timeZone,
    referenceUtc: previous.dueAt,
    startDateUtc: task.schedule.startDate,
    endDateUtc: task.schedule.endDate,
    exceptionsUtc: task.schedule.exceptions,
    skipHolidays: task.schedule.skipHolidays,
  );
}

class _CronExpression {
  _CronExpression({
    required this.minute,
    required this.hour,
    required this.dayOfMonth,
    required this.month,
    required this.dayOfWeek,
    required this.dayOfMonthWildcard,
    required this.dayOfWeekWildcard,
  });

  final Set<int> minute;
  final Set<int> hour;
  final Set<int> dayOfMonth;
  final Set<int> month;
  final Set<int> dayOfWeek;
  final bool dayOfMonthWildcard;
  final bool dayOfWeekWildcard;

  bool matches(tz.TZDateTime dateTime) {
    if (!minute.contains(dateTime.minute)) return false;
    if (!hour.contains(dateTime.hour)) return false;
    if (!month.contains(dateTime.month)) return false;

    final dayMatches = dayOfMonthWildcard || dayOfMonth.contains(dateTime.day);
    final cronWeekday = dateTime.weekday % 7; // Sunday => 0
    final weekdayMatches = dayOfWeekWildcard || dayOfWeek.contains(cronWeekday);

    if (!dayOfMonthWildcard && !dayOfWeekWildcard) {
      return dayMatches && weekdayMatches;
    }

    if (!dayOfMonthWildcard && !dayMatches) return false;
    if (!dayOfWeekWildcard && !weekdayMatches) return false;

    return true;
  }

  static _CronExpression parse(String expression) {
    final parts = expression.trim().split(RegExp(r'\s+'));
    if (parts.length != 5) {
      throw FormatException('Cron expression must have 5 fields', expression);
    }

    final minute = _parseField(parts[0], 0, 59);
    final hour = _parseField(parts[1], 0, 23);
    final domResult = _parseFieldWithWildcard(parts[2], 1, 31);
    final month = _parseField(parts[3], 1, 12);
    final dowResult = _parseFieldWithWildcard(parts[4], 0, 6, isWeekday: true);

    return _CronExpression(
      minute: minute,
      hour: hour,
      dayOfMonth: domResult.values,
      month: month,
      dayOfWeek: dowResult.values,
      dayOfMonthWildcard: domResult.isWildcard,
      dayOfWeekWildcard: dowResult.isWildcard,
    );
  }
}

class _ParsedField {
  _ParsedField(this.values, this.isWildcard);

  final Set<int> values;
  final bool isWildcard;
}

_ParsedField _parseFieldWithWildcard(
  String token,
  int min,
  int max, {
  bool isWeekday = false,
}) {
  if (token == '*' || token == '?') {
    return _ParsedField(_fullRange(min, max, isWeekday: isWeekday), true);
  }
  return _ParsedField(
    _parseField(token, min, max, isWeekday: isWeekday),
    false,
  );
}

Set<int> _parseField(String token, int min, int max, {bool isWeekday = false}) {
  if (token == '*' || token == '?') {
    return _fullRange(min, max, isWeekday: isWeekday);
  }

  final values = <int>{};
  for (final part in token.split(',')) {
    values.addAll(_expandPart(part, min, max, isWeekday: isWeekday));
  }

  return values;
}

Iterable<int> _expandPart(
  String part,
  int min,
  int max, {
  bool isWeekday = false,
}) {
  var rangePart = part;
  var step = 1;

  if (part.contains('/')) {
    final split = part.split('/');
    rangePart = split[0];
    step = int.parse(split[1]);
    if (step <= 0) {
      throw FormatException('Cron step must be positive', part);
    }
  }

  int start;
  int end;

  if (rangePart == '*' || rangePart == '?') {
    start = min;
    end = max;
  } else if (rangePart.contains('-')) {
    final split = rangePart.split('-');
    start = int.parse(split[0]);
    end = int.parse(split[1]);
  } else {
    start = int.parse(rangePart);
    end = start;
  }

  if (isWeekday) {
    start = _normalizeWeekday(start);
    end = _normalizeWeekday(end);
  }

  if (start < min || end > max) {
    throw FormatException('Cron value out of range', part);
  }

  final values = <int>[];
  for (var value = start; value <= end; value += step) {
    values.add(value);
  }
  return values;
}

Set<int> _fullRange(int min, int max, {bool isWeekday = false}) {
  final values = <int>{};
  for (var i = min; i <= max; i++) {
    values.add(isWeekday ? _normalizeWeekday(i) : i);
  }
  return values;
}

int _normalizeWeekday(int value) {
  if (value == 7) return 0;
  if (value < 0 || value > 7) {
    throw FormatException('Invalid weekday value', value.toString());
  }
  return value;
}

tz.TZDateTime _roundUpToMinute(tz.TZDateTime dateTime) {
  return tz.TZDateTime(
    dateTime.location,
    dateTime.year,
    dateTime.month,
    dateTime.day,
    dateTime.hour,
    dateTime.minute,
  );
}

bool _isExcluded(
  tz.TZDateTime candidate,
  Set<DateTime> exceptionsUtc,
  bool skipHolidays,
) {
  final utcDate = DateTime.utc(candidate.year, candidate.month, candidate.day);
  if (exceptionsUtc.contains(utcDate)) {
    return true;
  }
  if (skipHolidays) {
    switch (candidate.weekday) {
      case DateTime.saturday:
      case DateTime.sunday:
        return true;
    }
  }
  return false;
}
