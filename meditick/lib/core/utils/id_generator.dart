import 'package:uuid/uuid.dart';

class IdGenerator {
  IdGenerator._();

  static const Uuid _uuid = Uuid();

  static String newId() => _uuid.v4();

  /// Deterministic ID for a scheduled dose slot so repeated reconciliations
  /// and offline/online syncs never create duplicate records for the same slot.
  static String scheduledDoseId(String medicineId, DateTime scheduledUtc) {
    final utc = scheduledUtc.toUtc();
    final epochMinutes = utc.millisecondsSinceEpoch ~/ 60000;
    return 'dose_${medicineId}_$epochMinutes';
  }
}
