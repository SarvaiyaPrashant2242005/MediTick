import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/model_helpers.dart';
import 'package:meditick/models/sync_status.dart';

class AppSettings {
  const AppSettings({
    this.localRemindersEnabled = true,
    this.fcmEnabled = true,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.cloudSyncEnabled = true,
    required this.deviceId,
    this.fcmToken,
    this.lastSyncTime,
    this.syncStatus = SyncStatus.synced,
    required this.createdAt,
    required this.updatedAt,
    this.lastSyncedAt,
    this.schemaVersion = AppConstants.currentSchemaVersion,
  });

  final bool localRemindersEnabled;
  final bool fcmEnabled;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool cloudSyncEnabled;
  final String deviceId;
  final String? fcmToken;
  final DateTime? lastSyncTime;

  final SyncStatus syncStatus;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastSyncedAt;
  final int schemaVersion;

  factory AppSettings.initial({required String deviceId}) {
    final now = DateTime.now().toUtc();
    return AppSettings(
      deviceId: deviceId,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.pendingCreate,
    );
  }

  AppSettings copyWith({
    bool? localRemindersEnabled,
    bool? fcmEnabled,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? cloudSyncEnabled,
    String? deviceId,
    String? fcmToken,
    bool clearFcmToken = false,
    DateTime? lastSyncTime,
    bool clearLastSyncTime = false,
    SyncStatus? syncStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastSyncedAt,
    int? schemaVersion,
  }) {
    return AppSettings(
      localRemindersEnabled:
          localRemindersEnabled ?? this.localRemindersEnabled,
      fcmEnabled: fcmEnabled ?? this.fcmEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      cloudSyncEnabled: cloudSyncEnabled ?? this.cloudSyncEnabled,
      deviceId: deviceId ?? this.deviceId,
      fcmToken: clearFcmToken ? null : (fcmToken ?? this.fcmToken),
      lastSyncTime: clearLastSyncTime
          ? null
          : (lastSyncTime ?? this.lastSyncTime),
      syncStatus: syncStatus ?? this.syncStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': 'preferences',
      'localRemindersEnabled': localRemindersEnabled,
      'fcmEnabled': fcmEnabled,
      'soundEnabled': soundEnabled,
      'vibrationEnabled': vibrationEnabled,
      'cloudSyncEnabled': cloudSyncEnabled,
      'createdAt': Timestamp.fromDate(createdAt.toUtc()),
      'updatedAt': Timestamp.fromDate(updatedAt.toUtc()),
      'schemaVersion': schemaVersion,
    };
  }

  AppSettings mergeFromFirestoreMap(
    Map<String, dynamic> map, {
    DateTime? syncedAt,
  }) {
    final now = DateTime.now().toUtc();
    final updated = requiredDateTimeFromDynamic(
      map['updatedAt'] ?? map['serverUpdatedAt'],
      fallback: now,
    );
    final created = requiredDateTimeFromDynamic(
      map['createdAt'] ?? map['serverCreatedAt'],
      fallback: createdAt,
    );

    return copyWith(
      localRemindersEnabled:
          (map['localRemindersEnabled'] as bool?) ?? localRemindersEnabled,
      fcmEnabled: (map['fcmEnabled'] as bool?) ?? fcmEnabled,
      soundEnabled: (map['soundEnabled'] as bool?) ?? soundEnabled,
      vibrationEnabled: (map['vibrationEnabled'] as bool?) ?? vibrationEnabled,
      cloudSyncEnabled: (map['cloudSyncEnabled'] as bool?) ?? cloudSyncEnabled,
      createdAt: created,
      updatedAt: updated,
      lastSyncedAt: syncedAt ?? now,
      syncStatus: SyncStatus.synced,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? schemaVersion,
    );
  }
}

class AppSettingsAdapter extends TypeAdapter<AppSettings> {
  @override
  final int typeId = 3;

  @override
  AppSettings read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return AppSettings(
      localRemindersEnabled: (fields[0] as bool?) ?? true,
      fcmEnabled: (fields[1] as bool?) ?? true,
      soundEnabled: (fields[2] as bool?) ?? true,
      vibrationEnabled: (fields[3] as bool?) ?? true,
      cloudSyncEnabled: (fields[4] as bool?) ?? true,
      deviceId: fields[5] as String,
      fcmToken: fields[6] as String?,
      lastSyncTime: fields[7] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[7] as int, isUtc: true)
          : null,
      syncStatus: SyncStatus.fromName(fields[8] as String?),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        fields[9] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        fields[10] as int,
        isUtc: true,
      ),
      lastSyncedAt: fields[11] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[11] as int, isUtc: true)
          : null,
      schemaVersion: (fields[12] as int?) ?? 1,
    );
  }

  @override
  void write(BinaryWriter writer, AppSettings obj) {
    writer
      ..writeByte(13)
      ..writeByte(0)
      ..write(obj.localRemindersEnabled)
      ..writeByte(1)
      ..write(obj.fcmEnabled)
      ..writeByte(2)
      ..write(obj.soundEnabled)
      ..writeByte(3)
      ..write(obj.vibrationEnabled)
      ..writeByte(4)
      ..write(obj.cloudSyncEnabled)
      ..writeByte(5)
      ..write(obj.deviceId)
      ..writeByte(6)
      ..write(obj.fcmToken)
      ..writeByte(7)
      ..write(obj.lastSyncTime?.toUtc().millisecondsSinceEpoch)
      ..writeByte(8)
      ..write(obj.syncStatus.name)
      ..writeByte(9)
      ..write(obj.createdAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(10)
      ..write(obj.updatedAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(11)
      ..write(obj.lastSyncedAt?.toUtc().millisecondsSinceEpoch)
      ..writeByte(12)
      ..write(obj.schemaVersion);
  }
}
