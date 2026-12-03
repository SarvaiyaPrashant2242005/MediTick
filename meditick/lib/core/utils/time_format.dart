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

enum DayPeriodSlot { morning, afternoon, evening, night }

class DayPeriodVisual {
  const DayPeriodVisual({
    required this.slot,
    required this.label,
    required this.icon,
    required this.lightBg,
    required this.lightFg,
    required this.darkBg,
    required this.darkFg,
  });

  final DayPeriodSlot slot;
  final String label;
  final IconData icon;
  final Color lightBg;
  final Color lightFg;
  final Color darkBg;
  final Color darkFg;

  Color background(bool isDark) => isDark ? darkBg : lightBg;
  Color foreground(bool isDark) => isDark ? darkFg : lightFg;
}

DayPeriodVisual dayPeriodVisualForHour(int hour) {
  if (hour >= 5 && hour < 12) {
    return const DayPeriodVisual(
      slot: DayPeriodSlot.morning,
      label: 'Morning',
      icon: Icons.wb_sunny_rounded,
      lightBg: Color(0xFFFEF3C7),
      lightFg: Color(0xFFB45309),
      darkBg: Color(0xFF3A280F),
      darkFg: Color(0xFFFCD34D),
    );
  }
  if (hour >= 12 && hour < 17) {
    return const DayPeriodVisual(
      slot: DayPeriodSlot.afternoon,
      label: 'Afternoon',
      icon: Icons.light_mode_rounded,
      lightBg: Color(0xFFFFEDD5),
      lightFg: Color(0xFFC2410C),
      darkBg: Color(0xFF3B2010),
      darkFg: Color(0xFFFDBA74),
    );
  }
  if (hour >= 17 && hour < 21) {
    return const DayPeriodVisual(
      slot: DayPeriodSlot.evening,
      label: 'Evening',
      icon: Icons.wb_twilight_rounded,
      lightBg: Color(0xFFFCE7F3),
      lightFg: Color(0xFF9D174D),
      darkBg: Color(0xFF3A192D),
      darkFg: Color(0xFFF9A8D4),
    );
  }
  return const DayPeriodVisual(
    slot: DayPeriodSlot.night,
    label: 'Night',
    icon: Icons.nights_stay_rounded,
    lightBg: Color(0xFFE0E7FF),
    lightFg: Color(0xFF3730A3),
    darkBg: Color(0xFF1E2448),
    darkFg: Color(0xFFA5B4FC),
  );
}

DayPeriodVisual dayPeriodVisualForSchedule(String hhMm) {
  return dayPeriodVisualForHour(parseScheduleTime(hhMm).hour);
}

IconData medicineUnitIcon(String unit) {
  return switch (unit.toLowerCase().trim()) {
    'ml' => Icons.local_drink_rounded,
    'drops' => Icons.water_drop_rounded,
    'puff' => Icons.air_rounded,
    'capsule' => Icons.medication_liquid_rounded,
    _ => Icons.medication_rounded,
  };
}

IconData? instructionVisualIcon(String? instructions) {
  final text = instructions?.toLowerCase().trim() ?? '';
  if (text.isEmpty) return null;
  if (text.contains('before') || text.contains('empty')) {
    return Icons.no_meals_rounded;
  }
  if (text.contains('food') ||
      text.contains('meal') ||
      text.contains('eat') ||
      text.contains('lunch') ||
      text.contains('dinner') ||
      text.contains('breakfast') ||
      text.contains('after')) {
    return Icons.restaurant_rounded;
  }
  if (text.contains('sleep') ||
      text.contains('bed') ||
      text.contains('night')) {
    return Icons.bedtime_rounded;
  }
  if (text.contains('water')) {
    return Icons.water_drop_rounded;
  }
  return Icons.info_outline_rounded;
}
