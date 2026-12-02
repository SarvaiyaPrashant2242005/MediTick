import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:meditick/core/constants/app_constants.dart';

class DeviceRegistration {
  const DeviceRegistration({
    required this.deviceId,
    required this.platform,
    this.fcmToken,
    required this.fcmEnabled,
    required this.createdAt,
    required this.updatedAt,
    this.schemaVersion = AppConstants.currentSchemaVersion,
  });

  final String deviceId;
  final String platform;
  final String? fcmToken;
  final bool fcmEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int schemaVersion;

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': deviceId,
      'platform': platform,
      'fcmToken': fcmEnabled ? fcmToken : null,
      'fcmEnabled': fcmEnabled,
      'createdAt': Timestamp.fromDate(createdAt.toUtc()),
      'updatedAt': Timestamp.fromDate(updatedAt.toUtc()),
      'schemaVersion': schemaVersion,
    };
  }
}
