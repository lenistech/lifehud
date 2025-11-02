import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

bool _timeZonesInitialized = false;

void initializeTimeZonesIfNeeded() {
  if (_timeZonesInitialized) {
    return;
  }
  tz_data.initializeTimeZones();
  _timeZonesInitialized = true;
}

tz.Location locationForZone(String name) {
  try {
    return tz.getLocation(name);
  } catch (_) {
    return tz.UTC;
  }
}

tz.TZDateTime toLocationTime(tz.Location location, DateTime utc) {
  final normalized = utc.isUtc ? utc : utc.toUtc();
  return tz.TZDateTime.from(normalized, location);
}

DateTime toUtc(tz.TZDateTime zoned) => zoned.toUtc();
