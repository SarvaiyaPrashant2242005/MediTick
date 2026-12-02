import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/app_settings.dart';
import 'package:meditick/models/device_registration.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/user_profile.dart';
import 'package:meditick/services/firebase_service.dart';

class BatchWriteItem {
  const BatchWriteItem.medicine(this.medicine)
    : doseRecord = null,
      settings = null;

  const BatchWriteItem.doseRecord(this.doseRecord)
    : medicine = null,
      settings = null;

  const BatchWriteItem.settings(this.settings)
    : medicine = null,
      doseRecord = null;

  final Medicine? medicine;
  final DoseRecord? doseRecord;
  final AppSettings? settings;
}

abstract class RemoteDataSource {
  Future<bool> checkReachability(String userId);
  Future<void> upsertMedicine(String userId, Medicine medicine);
  Future<void> upsertDoseRecord(String userId, DoseRecord record);
  Future<void> upsertSettings(String userId, AppSettings settings);
  Future<void> upsertDevice(String userId, DeviceRegistration device);
  Future<void> clearDeviceToken(String userId, String deviceId);
  Future<void> commitBatch(String userId, List<BatchWriteItem> items);
  Future<List<Medicine>> fetchMedicines(
    String userId, {
    DateTime? updatedAfter,
  });
  Future<List<DoseRecord>> fetchDoseRecords(
    String userId, {
    DateTime? updatedAfter,
  });
  Future<Map<String, dynamic>?> fetchSettings(String userId);
  Future<void> upsertUserProfile(UserProfile profile);
  Future<UserProfile?> fetchUserProfile(String userId);
  Future<void> deleteUserCloudData(String userId);
}

class FirestoreService implements RemoteDataSource {
  FirestoreService(this._firebaseService, {FirebaseFirestore? firestore})
    : _firestoreOverride = firestore;

  final FirebaseService _firebaseService;
  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _db {
    if (_firestoreOverride != null) return _firestoreOverride;
    if (!_firebaseService.isInitialized) {
      throw StateError('Firebase is not initialized.');
    }
    return FirebaseFirestore.instance;
  }

  CollectionReference<Map<String, dynamic>> _medicinesCol(String userId) {
    _assertValidUserId(userId);
    return _db.collection('users').doc(userId).collection('medicines');
  }

  CollectionReference<Map<String, dynamic>> _doseRecordsCol(String userId) {
    _assertValidUserId(userId);
    return _db.collection('users').doc(userId).collection('doseRecords');
  }

  DocumentReference<Map<String, dynamic>> _settingsDoc(String userId) {
    _assertValidUserId(userId);
    return _db
        .collection('users')
        .doc(userId)
        .collection('settings')
        .doc('preferences');
  }

  CollectionReference<Map<String, dynamic>> _devicesCol(String userId) {
    _assertValidUserId(userId);
    return _db.collection('users').doc(userId).collection('devices');
  }

  void _assertValidUserId(String userId) {
    if (userId.trim().isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'Must not be empty');
    }
  }

  @override
  Future<bool> checkReachability(String userId) async {
    try {
      _assertValidUserId(userId);
      await _settingsDoc(userId)
          .get(const GetOptions(source: Source.server))
          .timeout(AppConstants.remoteReachabilityTimeout);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> upsertMedicine(String userId, Medicine medicine) async {
    final payload = {
      ...medicine.toFirestoreMap(),
      'serverUpdatedAt': FieldValue.serverTimestamp(),
    };
    await _medicinesCol(
      userId,
    ).doc(medicine.id).set(payload, SetOptions(merge: true));
  }

  @override
  Future<void> upsertDoseRecord(String userId, DoseRecord record) async {
    final payload = {
      ...record.toFirestoreMap(),
      'serverUpdatedAt': FieldValue.serverTimestamp(),
    };
    await _doseRecordsCol(
      userId,
    ).doc(record.id).set(payload, SetOptions(merge: true));
  }

  @override
  Future<void> upsertSettings(String userId, AppSettings settings) async {
    final payload = {
      ...settings.toFirestoreMap(),
      'serverUpdatedAt': FieldValue.serverTimestamp(),
    };
    await _settingsDoc(userId).set(payload, SetOptions(merge: true));
  }

  @override
  Future<void> upsertDevice(String userId, DeviceRegistration device) async {
    final payload = {
      ...device.toFirestoreMap(),
      'serverUpdatedAt': FieldValue.serverTimestamp(),
    };
    await _devicesCol(
      userId,
    ).doc(device.deviceId).set(payload, SetOptions(merge: true));
  }

  @override
  Future<void> clearDeviceToken(String userId, String deviceId) async {
    await _devicesCol(userId).doc(deviceId).set({
      'id': deviceId,
      'fcmToken': null,
      'fcmEnabled': false,
      'updatedAt': Timestamp.fromDate(DateTime.now().toUtc()),
      'serverUpdatedAt': FieldValue.serverTimestamp(),
      'schemaVersion': AppConstants.currentSchemaVersion,
    }, SetOptions(merge: true));
  }

  @override
  Future<void> commitBatch(String userId, List<BatchWriteItem> items) async {
    if (items.isEmpty) return;

    for (var i = 0; i < items.length; i += AppConstants.firestoreBatchLimit) {
      final chunk = items.sublist(
        i,
        (i + AppConstants.firestoreBatchLimit > items.length)
            ? items.length
            : i + AppConstants.firestoreBatchLimit,
      );
      final batch = _db.batch();
      for (final item in chunk) {
        if (item.medicine != null) {
          final docRef = _medicinesCol(userId).doc(item.medicine!.id);
          batch.set(docRef, {
            ...item.medicine!.toFirestoreMap(),
            'serverUpdatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } else if (item.doseRecord != null) {
          final docRef = _doseRecordsCol(userId).doc(item.doseRecord!.id);
          batch.set(docRef, {
            ...item.doseRecord!.toFirestoreMap(),
            'serverUpdatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } else if (item.settings != null) {
          final docRef = _settingsDoc(userId);
          batch.set(docRef, {
            ...item.settings!.toFirestoreMap(),
            'serverUpdatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }
      await batch.commit();
    }
  }

  @override
  Future<List<Medicine>> fetchMedicines(
    String userId, {
    DateTime? updatedAfter,
  }) async {
    Query<Map<String, dynamic>> query = _medicinesCol(userId);
    if (updatedAfter != null) {
      query = query.where(
        'updatedAt',
        isGreaterThan: Timestamp.fromDate(updatedAfter.toUtc()),
      );
    }
    final snapshot = await query.get(const GetOptions(source: Source.server));
    final now = DateTime.now().toUtc();
    return snapshot.docs
        .map(
          (doc) => Medicine.fromFirestoreMap(
            doc.data(),
            documentId: doc.id,
            syncedAt: now,
          ),
        )
        .toList();
  }

  @override
  Future<List<DoseRecord>> fetchDoseRecords(
    String userId, {
    DateTime? updatedAfter,
  }) async {
    Query<Map<String, dynamic>> query = _doseRecordsCol(userId);
    if (updatedAfter != null) {
      query = query.where(
        'updatedAt',
        isGreaterThan: Timestamp.fromDate(updatedAfter.toUtc()),
      );
    }
    final snapshot = await query.get(const GetOptions(source: Source.server));
    final now = DateTime.now().toUtc();
    return snapshot.docs
        .map(
          (doc) => DoseRecord.fromFirestoreMap(
            doc.data(),
            documentId: doc.id,
            syncedAt: now,
          ),
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> fetchSettings(String userId) async {
    final doc = await _settingsDoc(
      userId,
    ).get(const GetOptions(source: Source.server));
    if (!doc.exists) return null;
    return doc.data();
  }

  DocumentReference<Map<String, dynamic>> _profileDoc(String userId) {
    _assertValidUserId(userId);
    return _db.collection('users').doc(userId);
  }

  @override
  Future<void> upsertUserProfile(UserProfile profile) async {
    _assertValidUserId(profile.uid);
    final payload = {
      ...profile.toFirestoreMap(),
      'serverUpdatedAt': FieldValue.serverTimestamp(),
    };
    await _profileDoc(profile.uid).set(payload, SetOptions(merge: true));
  }

  @override
  Future<UserProfile?> fetchUserProfile(String userId) async {
    final doc = await _profileDoc(userId).get();
    if (!doc.exists || doc.data() == null) return null;
    return UserProfile.fromFirestoreMap(doc.data()!, documentId: doc.id);
  }

  @override
  Future<void> deleteUserCloudData(String userId) async {
    _assertValidUserId(userId);
    final refs = <DocumentReference<Map<String, dynamic>>>[];

    for (final col in [
      _medicinesCol(userId),
      _doseRecordsCol(userId),
      _devicesCol(userId),
    ]) {
      final snap = await col.get(const GetOptions(source: Source.server));
      for (final doc in snap.docs) {
        refs.add(doc.reference);
      }
    }

    final settingsSnap = await _settingsDoc(
      userId,
    ).get(const GetOptions(source: Source.server));
    if (settingsSnap.exists) {
      refs.add(settingsSnap.reference);
    }

    final profileSnap = await _profileDoc(
      userId,
    ).get(const GetOptions(source: Source.server));
    if (profileSnap.exists) {
      refs.add(profileSnap.reference);
    }

    for (var i = 0; i < refs.length; i += AppConstants.firestoreBatchLimit) {
      final chunk = refs.sublist(
        i,
        (i + AppConstants.firestoreBatchLimit > refs.length)
            ? refs.length
            : i + AppConstants.firestoreBatchLimit,
      );
      final batch = _db.batch();
      for (final ref in chunk) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }
}
