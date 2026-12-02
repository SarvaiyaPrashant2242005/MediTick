import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/model_helpers.dart';

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.fullName,
    this.email,
    this.photoUrl,
    required this.isAnonymous,
    required this.createdAt,
    required this.updatedAt,
    this.schemaVersion = AppConstants.currentSchemaVersion,
  });

  final String uid;
  final String fullName;
  final String? email;
  final String? photoUrl;
  final bool isAnonymous;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int schemaVersion;

  UserProfile copyWith({
    String? uid,
    String? fullName,
    String? email,
    bool clearEmail = false,
    String? photoUrl,
    bool clearPhotoUrl = false,
    bool? isAnonymous,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? schemaVersion,
  }) {
    return UserProfile(
      uid: uid ?? this.uid,
      fullName: fullName ?? this.fullName,
      email: clearEmail ? null : (email ?? this.email),
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      isAnonymous: isAnonymous ?? this.isAnonymous,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'uid': uid,
      'fullName': fullName,
      'email': email,
      'photoUrl': photoUrl,
      'isAnonymous': isAnonymous,
      'createdAt': Timestamp.fromDate(createdAt.toUtc()),
      'updatedAt': Timestamp.fromDate(updatedAt.toUtc()),
      'schemaVersion': schemaVersion,
    };
  }

  factory UserProfile.fromFirestoreMap(
    Map<String, dynamic> map, {
    String? documentId,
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

    return UserProfile(
      uid: (map['uid'] as String?) ?? documentId ?? '',
      fullName: (map['fullName'] as String?) ?? 'MediTick User',
      email: map['email'] as String?,
      photoUrl: map['photoUrl'] as String?,
      isAnonymous: (map['isAnonymous'] as bool?) ?? false,
      createdAt: created,
      updatedAt: updated,
      schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
    );
  }
}
