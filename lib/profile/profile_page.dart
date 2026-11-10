import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../widgets/feature_placeholder.dart';

/// UCD003, UCD004 and UCD005.
///
/// Phase 2 (profile) replaces the body of this file. Keep the class name and
/// the constructor parameters so the route table does not have to change.
class ProfilePage extends StatelessWidget {
  const ProfilePage({required this.profile, super.key});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    return const FeaturePlaceholder(
      title: 'Profile',
      useCase: 'UCD003 / UCD004 / UCD005',
      description:
          'View, update and delete account will be built here, including '
          'Google re-authentication before an account is deleted.',
    );
  }
}
