import 'package:flutter/material.dart';

import '../widgets/feature_placeholder.dart';

/// UCD019 Receive Budget Alert.
///
/// Phase 2 (notifications) replaces the body of this file. Keep the class name
/// and the constructor parameters so the route table does not have to change.
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({required this.studentId, super.key});

  final String studentId;

  @override
  Widget build(BuildContext context) {
    return const FeaturePlaceholder(
      title: 'Notifications',
      useCase: 'UCD019',
      description:
          'Budget alerts stored in the notifications collection will be listed '
          'here, with their read status.',
    );
  }
}
