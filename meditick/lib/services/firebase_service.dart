import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:meditick/firebase_options.dart';

class FirebaseService {
  bool _isInitialized = false;
  String? _initError;

  bool get isInitialized => _isInitialized;
  String? get initError => _initError;

  Future<bool> initialize({FirebaseFirestore? firestoreOverride}) async {
    if (_isInitialized) return true;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      if (!kIsWeb && firestoreOverride == null) {
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
        );
      }

      _isInitialized = true;
      _initError = null;
      return true;
    } catch (e) {
      _isInitialized = false;
      _initError = e.toString();
      return false;
    }
  }
}
