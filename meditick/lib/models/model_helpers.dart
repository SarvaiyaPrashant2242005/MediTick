import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? dateTimeFromDynamic(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value.toUtc();
  if (value is Timestamp) return value.toDate().toUtc();
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }
  if (value is String) {
    return DateTime.tryParse(value)?.toUtc();
  }
  return null;
}

DateTime requiredDateTimeFromDynamic(dynamic value, {DateTime? fallback}) {
  return dateTimeFromDynamic(value) ?? fallback ?? DateTime.now().toUtc();
}
