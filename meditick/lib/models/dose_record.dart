import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/model_helpers.dart';
import 'package:meditick/models/sync_status.dart';

class DoseRecord {
  const DoseRecord({
    required this.id,
    required this.medicineId,
    required this.medicineName,
    required this.dosage,
    required this.scheduledTime,
    this.takenTime,
    this.status = DoseStatus.scheduled,
    this.notes,
    this.syncStatus = SyncStatus.pendingCreate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.lastSyncedAt,
    this.schemaVersion = AppConstants.currentSchemaVersion,
  });

  final String id;
  final String medicineId;

  /// Snapshot of medicine name and dosage preserved so historical dose records
  /// remain readable even after the parent medicine is deleted.
  final String medicineName;
  final String dosage;

  final DateTime scheduledTime;
  final DateTime? takenTime;
  final DoseStatus status;
  final String? notes;

  // Sync & audit metadata
  final SyncStatus syncStatus;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? lastSyncedAt;
  final int schemaVersion;

  bool get isDeleted => deletedAt != null;

  DoseRecord copyWith({
    String? id,
    String? medicineId,
    String? medicineName,
    String? dosage,
    DateTime? scheduledTime,
    DateTime? takenTime,
    bool clearTakenTime = false,
    DoseStatus? status,
    String? notes,
    bool clearNotes = false,
    SyncStatus? syncStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    int? schemaVersion,
  }) {
    return DoseRecord(
      id: id ?? this.id,
      medicineId: medicineId ?? this.medicineId,
      medicineName: medicineName ?? this.medicineName,
      dosage: dosage ?? this.dosage,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      takenTime: clearTakenTime ? null : (takenTime ?? this.takenTime),
      status: status ?? this.status,
      notes: clearNotes ? null : (notes ?? this.notes),
      syncStatus: syncStatus ?? this.syncStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'medicineId': medicineId,
      'medicineName': medicineName,
      'dosage': dosage,
      'scheduledTime': Timestamp.fromDate(scheduledTime.toUtc()),
      'takenTime': takenTime != null
          ? Timestamp.fromDate(takenTime!.toUtc())
          : null,
      'status': status.name,
      'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt.toUtc()),
      'updatedAt': Timestamp.fromDate(updatedAt.toUtc()),
      'deletedAt': deletedAt != null
          ? Timestamp.fromDate(deletedAt!.toUtc())
          : null,
      'schemaVersion': schemaVersion,
    };
  }

  factory DoseRecord.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
    DateTime? syncedAt,
  }) {
    final now = DateTime.now().toUtc();
    final updated = requiredDateTimeFromDynamic(
      map['updatedAt'] ?? map['serverUpdatedAt'],
      fallback: now,
    );
    final created = requiredDateTimeFromDynamic(
      map['createdAt'] ?? map['serverCreatedAt'],
      fallback: updated,
    );

    return DoseRecord(
      id: (map['id'] as String?) ?? documentId ?? '',
      medicineId: (map['medicineId'] as String?) ?? '',
      medicineName: (map['medicineName'] as String?) ?? 'Medicine',
      dosage: (map['dosage'] as String?) ?? '',
      scheduledTime: requiredDateTimeFromDynamic(
        map['scheduledTime'],
        fallback: created,
      ),
      takenTime: dateTimeFromDynamic(map['takenTime']),
      status: DoseStatus.fromName(map['status'] as String?),
      notes: map['notes'] as String?,
      syncStatus: SyncStatus.synced,
      createdAt: created,
      updatedAt: updated,
      deletedAt: dateTimeFromDynamic(map['deletedAt']),
      lastSyncedAt: syncedAt ?? now,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
    );
  }
}

class DoseRecordAdapter extends TypeAdapter<DoseRecord> {
  @override
  final int typeId = 2;

  @override
  DoseRecord read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return DoseRecord(
      id: fields[0] as String,
      medicineId: fields[1] as String,
      medicineName: fields[2] as String,
      dosage: fields[3] as String,
      scheduledTime: DateTime.fromMillisecondsSinceEpoch(
        fields[4] as int,
        isUtc: true,
      ),
      takenTime: fields[5] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[5] as int, isUtc: true)
          : null,
      status: DoseStatus.fromName(fields[6] as String?),
      notes: fields[7] as String?,
      syncStatus: SyncStatus.fromName(fields[8] as String?),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        fields[9] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        fields[10] as int,
        isUtc: true,
      ),
      deletedAt: fields[11] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[11] as int, isUtc: true)
          : null,
      lastSyncedAt: fields[12] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[12] as int, isUtc: true)
          : null,
      schemaVersion: (fields[13] as int?) ?? 1,
    );
  }

  @override
  void write(BinaryWriter writer, DoseRecord obj) {
    writer
      ..writeByte(14)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.medicineId)
      ..writeByte(2)
      ..write(obj.medicineName)
      ..writeByte(3)
      ..write(obj.dosage)
      ..writeByte(4)
      ..write(obj.scheduledTime.toUtc().millisecondsSinceEpoch)
      ..writeByte(5)
      ..write(obj.takenTime?.toUtc().millisecondsSinceEpoch)
      ..writeByte(6)
      ..write(obj.status.name)
      ..writeByte(7)
      ..write(obj.notes)
      ..writeByte(8)
      ..write(obj.syncStatus.name)
      ..writeByte(9)
      ..write(obj.createdAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(10)
      ..write(obj.updatedAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(11)
      ..write(obj.deletedAt?.toUtc().millisecondsSinceEpoch)
      ..writeByte(12)
      ..write(obj.lastSyncedAt?.toUtc().millisecondsSinceEpoch)
      ..writeByte(13)
      ..write(obj.schemaVersion);
  }
}
