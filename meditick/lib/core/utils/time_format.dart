import 'package:flutter/material.dart';

/// Parses a stored 24-hour `"HH:mm"` string into a [TimeOfDay].
/// Falls back to `08:00` if the string is invalid.
TimeOfDay parseScheduleTime(String hhMm) {
  final parts = hhMm.split(':');
  if (parts.length == 2) {
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour != null &&
        minute != null &&
        hour >= 0 &&
        hour <= 23 &&
        minute >= 0 &&
        minute <= 59) {
      return TimeOfDay(hour: hour, minute: minute);
    }
  }
  return const TimeOfDay(hour: 8, minute: 0);
}

/// Formats a [TimeOfDay] into canonical 24-hour `"HH:mm"` storage format.
String formatTimeOfDay24h(TimeOfDay time) {
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

/// Formats a stored 24-hour `"HH:mm"` string into a 12-hour label such as
/// `"8:00 AM"` or `"8:30 PM"`.
String formatScheduleTime12h(String hhMm) {
  final parts = hhMm.split(':');
  if (parts.length != 2) return hhMm;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return hhMm;
  }
  final period = hour >= 12 ? 'PM' : 'AM';
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  final minuteStr = minute.toString().padLeft(2, '0');
  return '$hour12:$minuteStr $period';
}
