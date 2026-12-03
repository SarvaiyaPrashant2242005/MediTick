import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/models/model_helpers.dart';
import 'package:meditick/models/sync_status.dart';

class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.dosage,
    this.unit = 'tablet',
    this.instructions,
    this.frequency = MedicineFrequency.daily,
    this.scheduleTimes = const ['08:00'],
    this.weekdays = const [1, 2, 3, 4, 5, 6, 7],
    this.intervalDays = 1,
    required this.startDate,
    this.endDate,
    this.isPaused = false,
    this.colorValue = 0xFF0D9488,
    this.photoBase64,
    this.syncStatus = SyncStatus.pendingCreate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.lastSyncedAt,
    this.schemaVersion = AppConstants.currentSchemaVersion,
  });

  final String id;
  final String name;
  final String dosage;
  final String unit;
  final String? instructions;
  final MedicineFrequency frequency;
  final List<String> scheduleTimes;
  final List<int> weekdays;
  final int intervalDays;
  final DateTime startDate;
  final DateTime? endDate;
  final bool isPaused;
  final int colorValue;
  final String? photoBase64;

  // Sync & audit metadata
  final SyncStatus syncStatus;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? lastSyncedAt;
  final int schemaVersion;

  bool get isDeleted => deletedAt != null;
  bool get isActive => !isPaused && !isDeleted;

  Medicine copyWith({
    String? id,
    String? name,
    String? dosage,
    String? unit,
    String? instructions,
    bool clearInstructions = false,
    MedicineFrequency? frequency,
    List<String>? scheduleTimes,
    List<int>? weekdays,
    int? intervalDays,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    bool? isPaused,
    int? colorValue,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    SyncStatus? syncStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    int? schemaVersion,
  }) {
    return Medicine(
      id: id ?? this.id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      unit: unit ?? this.unit,
      instructions: clearInstructions
          ? null
          : (instructions ?? this.instructions),
      frequency: frequency ?? this.frequency,
      scheduleTimes: scheduleTimes ?? this.scheduleTimes,
      weekdays: weekdays ?? this.weekdays,
      intervalDays: intervalDays ?? this.intervalDays,
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      isPaused: isPaused ?? this.isPaused,
      colorValue: colorValue ?? this.colorValue,
      photoBase64: clearPhotoBase64 ? null : (photoBase64 ?? this.photoBase64),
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

  /// Generates scheduled local DateTime occurrences within [fromLocal, toLocal].
  List<DateTime> scheduledOccurrencesInWindow(
    DateTime fromLocal,
    DateTime toLocal,
  ) {
    if (!isActive ||
        frequency == MedicineFrequency.asNeeded ||
        scheduleTimes.isEmpty ||
        toLocal.isBefore(fromLocal)) {
      return const [];
    }

    final startLocal = DateTime(startDate.year, startDate.month, startDate.day);
    final endLocal = endDate != null
        ? DateTime(endDate!.year, endDate!.month, endDate!.day)
        : null;

    var cursor = DateTime(fromLocal.year, fromLocal.month, fromLocal.day);
    final lastDay = DateTime(toLocal.year, toLocal.month, toLocal.day);

    final results = <DateTime>[];
    final safeInterval = intervalDays < 1 ? 1 : intervalDays;

    while (!cursor.isAfter(lastDay)) {
      if (!cursor.isBefore(startLocal) &&
          (endLocal == null || !cursor.isAfter(endLocal))) {
        final cursorUtcDate = DateTime.utc(
          cursor.year,
          cursor.month,
          cursor.day,
        );
        final startUtcDate = DateTime.utc(
          startLocal.year,
          startLocal.month,
          startLocal.day,
        );
        final matchesDay = switch (frequency) {
          MedicineFrequency.daily => true,
          MedicineFrequency.specificDays => weekdays.contains(cursor.weekday),
          MedicineFrequency.everyXDays =>
            cursorUtcDate.difference(startUtcDate).inDays % safeInterval == 0,
          MedicineFrequency.asNeeded => false,
        };

        if (matchesDay) {
          for (final timeStr in scheduleTimes) {
            final parts = timeStr.split(':');
            if (parts.length != 2) continue;
            final hour = int.tryParse(parts[0]);
            final minute = int.tryParse(parts[1]);
            if (hour == null || minute == null) continue;
            if (hour < 0 || hour > 23 || minute < 0 || minute > 59) continue;

            final occurrence = DateTime(
              cursor.year,
              cursor.month,
              cursor.day,
              hour,
              minute,
            );
            if (!occurrence.isBefore(fromLocal) &&
                !occurrence.isAfter(toLocal)) {
              results.add(occurrence);
            }
          }
        }
      }
      cursor = cursor.add(const Duration(days: 1));
    }

    results.sort();
    return results;
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'unit': unit,
      'instructions': instructions,
      'frequency': frequency.name,
      'scheduleTimes': List<String>.from(scheduleTimes),
      'weekdays': List<int>.from(weekdays),
      'intervalDays': intervalDays,
      'startDate': Timestamp.fromDate(startDate.toUtc()),
      'endDate': endDate != null ? Timestamp.fromDate(endDate!.toUtc()) : null,
      'isPaused': isPaused,
      'colorValue': colorValue,
      'photoBase64': photoBase64,
      'createdAt': Timestamp.fromDate(createdAt.toUtc()),
      'updatedAt': Timestamp.fromDate(updatedAt.toUtc()),
      'deletedAt': deletedAt != null
          ? Timestamp.fromDate(deletedAt!.toUtc())
          : null,
      'schemaVersion': schemaVersion,
    };
  }

  factory Medicine.fromFirestoreMap(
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

    return Medicine(
      id: (map['id'] as String?) ?? documentId ?? '',
      name: (map['name'] as String?) ?? '',
      dosage: (map['dosage'] as String?) ?? '',
      unit: (map['unit'] as String?) ?? 'tablet',
      instructions: map['instructions'] as String?,
      frequency: MedicineFrequency.fromName(map['frequency'] as String?),
      scheduleTimes:
          (map['scheduleTimes'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['08:00'],
      weekdays:
          (map['weekdays'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [1, 2, 3, 4, 5, 6, 7],
      intervalDays: (map['intervalDays'] as num?)?.toInt() ?? 1,
      startDate: requiredDateTimeFromDynamic(
        map['startDate'],
        fallback: created,
      ).toLocal(),
      endDate: dateTimeFromDynamic(map['endDate'])?.toLocal(),
      isPaused: (map['isPaused'] as bool?) ?? false,
      colorValue: (map['colorValue'] as num?)?.toInt() ?? 0xFF0D9488,
      photoBase64: map['photoBase64'] as String?,
      syncStatus: SyncStatus.synced,
      createdAt: created,
      updatedAt: updated,
      deletedAt: dateTimeFromDynamic(map['deletedAt']),
      lastSyncedAt: syncedAt ?? now,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
    );
  }
}

class MedicineAdapter extends TypeAdapter<Medicine> {
  @override
  final int typeId = 1;

  @override
  Medicine read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return Medicine(
      id: fields[0] as String,
      name: fields[1] as String,
      dosage: fields[2] as String,
      unit: (fields[3] as String?) ?? 'tablet',
      instructions: fields[4] as String?,
      frequency: MedicineFrequency.fromName(fields[5] as String?),
      scheduleTimes: (fields[6] as List).cast<String>(),
      weekdays: (fields[7] as List).cast<int>(),
      intervalDays: (fields[8] as int?) ?? 1,
      startDate: DateTime.fromMillisecondsSinceEpoch(fields[9] as int),
      endDate: fields[10] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[10] as int)
          : null,
      isPaused: (fields[11] as bool?) ?? false,
      colorValue: (fields[12] as int?) ?? 0xFF0D9488,
      syncStatus: SyncStatus.fromName(fields[13] as String?),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        fields[14] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        fields[15] as int,
        isUtc: true,
      ),
      deletedAt: fields[16] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[16] as int, isUtc: true)
          : null,
      lastSyncedAt: fields[17] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[17] as int, isUtc: true)
          : null,
      schemaVersion: (fields[18] as int?) ?? 1,
      photoBase64: fields[19] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, Medicine obj) {
    writer
      ..writeByte(20)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.dosage)
      ..writeByte(3)
      ..write(obj.unit)
      ..writeByte(4)
      ..write(obj.instructions)
      ..writeByte(5)
      ..write(obj.frequency.name)
      ..writeByte(6)
      ..write(obj.scheduleTimes)
      ..writeByte(7)
      ..write(obj.weekdays)
      ..writeByte(8)
      ..write(obj.intervalDays)
      ..writeByte(9)
      ..write(obj.startDate.millisecondsSinceEpoch)
      ..writeByte(10)
      ..write(obj.endDate?.millisecondsSinceEpoch)
      ..writeByte(11)
      ..write(obj.isPaused)
      ..writeByte(12)
      ..write(obj.colorValue)
      ..writeByte(13)
      ..write(obj.syncStatus.name)
      ..writeByte(14)
      ..write(obj.createdAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(15)
      ..write(obj.updatedAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(16)
      ..write(obj.deletedAt?.toUtc().millisecondsSinceEpoch)
      ..writeByte(17)
      ..write(obj.lastSyncedAt?.toUtc().millisecondsSinceEpoch)
      ..writeByte(18)
      ..write(obj.schemaVersion)
      ..writeByte(19)
      ..write(obj.photoBase64);
  }
}
