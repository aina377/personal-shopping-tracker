import 'package:flutter/material.dart';

import 'ocr/mlkit_ocr_service.dart';
import 'ocr/ocr_service.dart';
import 'shopping/shopping_list_screen.dart';

/// Route entry point for Check Purchase Budget (SRS UCD020 - UCD023).
///
/// The screen itself lives in `lib/shopping/`, so the shared route table only
/// has to know this class. Planned purchases are stored in Firestore under
/// `shoppingLists/{studentId}`, never in `expenses`.
///
/// This wrapper also owns the OCR service used by UCD021, so the text
/// recogniser is released when the screen closes.
class BudgetCheckPage extends StatefulWidget {
  const BudgetCheckPage({required this.studentId, this.ocrService, super.key});

  final String studentId;

  /// Image input for UCD021. Injected only by tests; the screen creates and
  /// disposes its own service otherwise.
  final OcrService? ocrService;

  @override
  State<BudgetCheckPage> createState() => _BudgetCheckPageState();
}

class _BudgetCheckPageState extends State<BudgetCheckPage> {
  late final OcrService _ocrService;

  /// A service passed in from outside is owned by the caller.
  late final bool _ownsService;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.ocrService == null;
    _ocrService = widget.ocrService ?? MlKitOcrService();
  }

  @override
  void dispose() {
    if (_ownsService) {
      _ocrService.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ShoppingListScreen(
      studentId: widget.studentId,
      ocrService: _ocrService,
    );
  }
}
