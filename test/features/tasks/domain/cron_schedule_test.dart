import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:lifehud/core/time/timezone_loader.dart';
import 'package:lifehud/features/tasks/domain/cron_schedule.dart';

void main() {
  setUpAll(() {
    initializeTimeZonesIfNeeded();
  });

  test('computes next occurrence for daily cron respecting timezone', () {
    final reference = DateTime.utc(2025, 11, 1, 15);
    final next = nextCronOccurrenceUtc(
      cronExpression: '0 12 * * *',
      timeZone: 'America/Chicago',
      referenceUtc: reference,
    );

    final chicago = locationForZone('America/Chicago');
    final local = tz.TZDateTime.from(next, chicago);
    expect(local.hour, 12);
    expect(local.minute, 0);
    expect(local.isAfter(tz.TZDateTime.from(reference, chicago)), isTrue);
  });

  test('respects start and end date boundaries', () {
    final reference = DateTime.utc(2025, 11, 1, 0);
    final start = DateTime.utc(2025, 11, 5, 12);
    final end = DateTime.utc(2025, 11, 10, 12);

    final next = nextCronOccurrenceUtc(
      cronExpression: '0 12 * * *',
      timeZone: 'UTC',
      referenceUtc: reference,
      startDateUtc: start,
      endDateUtc: end,
    );

    expect(next, start);
  });

  test('skips explicit exception dates', () {
    final reference = DateTime.utc(2025, 11, 2, 0);
    final exceptions = [DateTime.utc(2025, 11, 2)];

    final next = nextCronOccurrenceUtc(
      cronExpression: '0 12 * * *',
      timeZone: 'UTC',
      referenceUtc: reference,
      exceptionsUtc: exceptions,
    );

    expect(next.day, 3);
  });

  test('skipHolidays avoids weekend occurrences', () {
    // November 1, 2025 is Saturday. Expect Monday occurrence when skipping weekends.
    final reference = DateTime.utc(2025, 11, 1, 0);

    final next = nextCronOccurrenceUtc(
      cronExpression: '0 9 * * *',
      timeZone: 'America/Chicago',
      referenceUtc: reference,
      skipHolidays: true,
    );

    final chicago = locationForZone('America/Chicago');
    final local = tz.TZDateTime.from(next, chicago);
    expect(local.weekday, DateTime.monday);
  });

  test('supports cron expressions combining day and weekday', () {
    final reference = DateTime.utc(2025, 11, 1, 0);
    final next = nextCronOccurrenceUtc(
      cronExpression: '0 9 1-7 * 1',
      timeZone: 'America/Chicago',
      referenceUtc: reference,
    );

    final chicago = locationForZone('America/Chicago');
    final local = tz.TZDateTime.from(next, chicago);
    expect(local.weekday, DateTime.monday);
    expect(local.day, inInclusiveRange(1, 7));
  });
}
