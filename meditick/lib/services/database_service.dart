import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:meditick/core/constants/hive_boxes.dart';
import 'package:meditick/core/utils/id_generator.dart';
import 'package:meditick/models/app_settings.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/sync_operation.dart';

class DatabaseService {
  DatabaseService({HiveInterface? hive}) : _hive = hive ?? Hive;

  final HiveInterface _hive;
  bool _initialized = false;

  bool get isInitialized => _initialized;

  Box<Medicine> get medicinesBox => _hive.box<Medicine>(HiveBoxes.medicines);
  Box<DoseRecord> get doseRecordsBox =>
      _hive.box<DoseRecord>(HiveBoxes.doseRecords);
  Box<AppSettings> get settingsBox =>
      _hive.box<AppSettings>(HiveBoxes.settings);
  Box<SyncOperation> get syncQueueBox =>
      _hive.box<SyncOperation>(HiveBoxes.syncQueue);
  Box<dynamic> get notificationMetaBox =>
      _hive.box<dynamic>(HiveBoxes.notificationMeta);
  Box<dynamic> get appMetaBox => _hive.box<dynamic>(HiveBoxes.appMeta);

  Future<void> init({String? testPath, bool inMemory = false}) async {
    if (_initialized) return;

    if (!inMemory) {
      if (testPath != null) {
        _hive.init(testPath);
      } else {
        await Hive.initFlutter();
      }
    }

    _registerAdapters();

    final emptyBytes = inMemory ? Uint8List(0) : null;
    await Future.wait([
      _hive.openBox<Medicine>(HiveBoxes.medicines, bytes: emptyBytes),
      _hive.openBox<DoseRecord>(HiveBoxes.doseRecords, bytes: emptyBytes),
      _hive.openBox<AppSettings>(HiveBoxes.settings, bytes: emptyBytes),
      _hive.openBox<SyncOperation>(HiveBoxes.syncQueue, bytes: emptyBytes),
      _hive.openBox<dynamic>(HiveBoxes.notificationMeta, bytes: emptyBytes),
      _hive.openBox<dynamic>(HiveBoxes.appMeta, bytes: emptyBytes),
    ]);

    if (!settingsBox.containsKey(HiveBoxes.settingsKey)) {
      await settingsBox.put(
        HiveBoxes.settingsKey,
        AppSettings.initial(deviceId: IdGenerator.newId()),
      );
    }

    _initialized = true;
  }

  void _registerAdapters() {
    if (!_hive.isAdapterRegistered(1)) {
      _hive.registerAdapter(MedicineAdapter());
    }
    if (!_hive.isAdapterRegistered(2)) {
      _hive.registerAdapter(DoseRecordAdapter());
    }
    if (!_hive.isAdapterRegistered(3)) {
      _hive.registerAdapter(AppSettingsAdapter());
    }
    if (!_hive.isAdapterRegistered(4)) {
      _hive.registerAdapter(SyncOperationAdapter());
    }
  }

  Future<void> clearUserScopedData() async {
    if (!_initialized) return;
    await Future.wait([
      medicinesBox.clear(),
      doseRecordsBox.clear(),
      syncQueueBox.clear(),
    ]);
  }

  Future<void> close() async {
    if (!_initialized) return;
    await _hive.close();
    _initialized = false;
  }
}
