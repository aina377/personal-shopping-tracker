import 'package:flutter/material.dart';

import 'ocr/ocr_service.dart';
import 'shopping/shopping_list_screen.dart';

/// Route entry point for Check Purchase Budget (SRS UCD020 - UCD023).
///
/// The screen itself lives in `lib/shopping/`, so the shared route table only
/// has to know this class. Planned purchases are stored in Firestore under
/// `shoppingLists/{studentId}`, never in `expenses`.
class BudgetCheckPage extends StatelessWidget {
  const BudgetCheckPage({required this.studentId, this.ocrService, super.key});

  final String studentId;

  /// Optional image input for UCD021. While this is null the screen offers
  /// manual entry only, so it never depends on an OCR implementation.
  final OcrService? ocrService;

  @override
  Widget build(BuildContext context) {
    return ShoppingListScreen(studentId: studentId, ocrService: ocrService);
  }
}
