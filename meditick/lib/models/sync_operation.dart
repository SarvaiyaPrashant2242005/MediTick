import 'package:hive/hive.dart';

enum SyncEntityType {
  medicine,
  doseRecord,
  settings,
  device;

  static SyncEntityType fromName(String? value) {
    for (final item in SyncEntityType.values) {
      if (item.name == value) return item;
    }
    return SyncEntityType.medicine;
  }
}

enum SyncOperationType {
  create,
  update,
  delete;

  static SyncOperationType fromName(String? value) {
    for (final item in SyncOperationType.values) {
      if (item.name == value) return item;
    }
    return SyncOperationType.update;
  }
}

class SyncOperation {
  const SyncOperation({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operationType,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final SyncEntityType entityType;
  final String entityId;
  final SyncOperationType operationType;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Coalesced queue key so rapid offline mutations to the same entity
  /// never enqueue duplicate uploads.
  static String queueKey(SyncEntityType type, String entityId) =>
      '${type.name}_$entityId';

  SyncOperation copyWith({
    String? id,
    SyncEntityType? entityType,
    String? entityId,
    SyncOperationType? operationType,
    int? retryCount,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? lastError,
    bool clearLastError = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SyncOperation(
      id: id ?? this.id,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      operationType: operationType ?? this.operationType,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class SyncOperationAdapter extends TypeAdapter<SyncOperation> {
  @override
  final int typeId = 4;

  @override
  SyncOperation read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };

    return SyncOperation(
      id: fields[0] as String,
      entityType: SyncEntityType.fromName(fields[1] as String?),
      entityId: fields[2] as String,
      operationType: SyncOperationType.fromName(fields[3] as String?),
      retryCount: (fields[4] as int?) ?? 0,
      nextRetryAt: fields[5] != null
          ? DateTime.fromMillisecondsSinceEpoch(fields[5] as int, isUtc: true)
          : null,
      lastError: fields[6] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        fields[7] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        fields[8] as int,
        isUtc: true,
      ),
    );
  }

  @override
  void write(BinaryWriter writer, SyncOperation obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.entityType.name)
      ..writeByte(2)
      ..write(obj.entityId)
      ..writeByte(3)
      ..write(obj.operationType.name)
      ..writeByte(4)
      ..write(obj.retryCount)
      ..writeByte(5)
      ..write(obj.nextRetryAt?.toUtc().millisecondsSinceEpoch)
      ..writeByte(6)
      ..write(obj.lastError)
      ..writeByte(7)
      ..write(obj.createdAt.toUtc().millisecondsSinceEpoch)
      ..writeByte(8)
      ..write(obj.updatedAt.toUtc().millisecondsSinceEpoch);
  }
}
