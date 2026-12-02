import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class TimezoneService {
  TimezoneService({this.timezoneNameLoader});

  final Future<String> Function()? timezoneNameLoader;
  bool _initialized = false;
  String _currentTimezone = 'UTC';

  bool get isInitialized => _initialized;
  String get currentTimezone => _currentTimezone;

  Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();

    try {
      final tzName = timezoneNameLoader != null
          ? await timezoneNameLoader!()
          : (await FlutterTimezone.getLocalTimezone()).identifier;
      final location = tz.getLocation(tzName);
      tz.setLocalLocation(location);
      _currentTimezone = tzName;
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
      _currentTimezone = 'UTC';
    }

    _initialized = true;
  }

  tz.TZDateTime toLocalTz(DateTime dateTime) {
    if (!_initialized) {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.UTC);
      _initialized = true;
    }
    return tz.TZDateTime.from(dateTime.toUtc(), tz.local);
  }

  tz.TZDateTime nowLocal() {
    if (!_initialized) {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.UTC);
      _initialized = true;
    }
    return tz.TZDateTime.now(tz.local);
  }
}
