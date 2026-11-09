/// Application profile data only. Authentication credentials remain in Firebase
/// Authentication and must never be written to Firestore.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
  });

  final String uid;
  final String email;
  final String displayName;
  final String role;
}
