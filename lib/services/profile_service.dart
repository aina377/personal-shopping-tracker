import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Creates a minimal profile for a newly authenticated student.
///
/// Role elevation is deliberately excluded. Trusted Admin SDK tooling must
/// provision administrator custom claims and administrator profiles.
class ProfileService {
  ProfileService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Future<void> ensureStudentProfile(User user) async {
    final reference = _firestore.collection('users').doc(user.uid);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(reference);
      if (existing.exists) return;

      transaction.set(reference, <String, dynamic>{
        'email': user.email ?? '',
        'displayName': user.displayName ?? '',
        'role': 'student',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
