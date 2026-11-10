import 'package:flutter/material.dart';

import '../widgets/feature_placeholder.dart';

/// UCD007 Scan Receipt.
///
/// Phase 2 (OCR) replaces the body of this file. Keep the class name and the
/// constructor parameters so the route table does not have to change.
class ReceiptScanPage extends StatelessWidget {
  const ReceiptScanPage({required this.studentId, super.key});

  final String studentId;

  @override
  Widget build(BuildContext context) {
    return const FeaturePlaceholder(
      title: 'Scan Receipt',
      useCase: 'UCD007',
      description:
          'Take Photo and Upload from Gallery will be built here. The items '
          'read by OCR are reviewed before they are saved as expenses.',
    );
  }
}
