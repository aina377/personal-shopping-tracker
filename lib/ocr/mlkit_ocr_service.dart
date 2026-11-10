import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_service.dart';
import 'receipt_parser.dart';

/// On-device implementation of [OcrService] backed by
/// `google_mlkit_text_recognition` 1.0.1.
///
/// The picked image is handed to ML Kit as an [InputImage] built from its file
/// path and is never uploaded: Cloud Storage is not enabled for this project,
/// so `receiptImageUrl` stays null for every expense created from a receipt.
class MlKitOcrService implements OcrService {
  MlKitOcrService({TextRecognizer? recognizer})
    : _recognizer =
          recognizer ?? TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;
  bool _isDisposed = false;

  @override
  Future<List<String>> extractText(String imagePath) async {
    final lines = await _readLines(imagePath);
    if (lines.isEmpty) {
      throw const OcrUnreadableException();
    }
    return lines;
  }

  @override
  Future<ReceiptScanResult> parseReceipt(String imagePath) async {
    final lines = await extractText(imagePath);
    final result = parseReceiptLines(lines);
    if (result.isEmpty) {
      // Text was recognised but no purchased line could be read out of it,
      // which the student experiences the same way as an unreadable receipt.
      throw const OcrUnreadableException();
    }
    return result;
  }

  @override
  Future<ScannedItem> parseSingleItem(String imagePath) async {
    final lines = await extractText(imagePath);
    final item = parseSingleItemFromLines(lines);
    if (item.itemName.isEmpty && item.price == null) {
      throw const OcrUnreadableException();
    }
    return item;
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await _recognizer.close();
  }

  /// Recognises the image and rebuilds the receipt rows.
  ///
  /// ML Kit returns blocks of lines, and on a receipt the item names and the
  /// amounts usually land in different blocks. Lines that share the same
  /// vertical band are therefore merged back into one row, left to right, so
  /// `NASI GORENG` and `8.50` arrive at the parser on a single line.
  Future<List<String>> _readLines(String imagePath) async {
    if (_isDisposed) {
      throw StateError('MlKitOcrService was already disposed.');
    }
    if (!await File(imagePath).exists()) {
      throw const OcrUnreadableException();
    }

    final recognised = await _recognizer.processImage(
      InputImage.fromFilePath(imagePath),
    );

    final lines = <TextLine>[
      for (final block in recognised.blocks) ...block.lines,
    ];

    if (lines.isEmpty) {
      // Fall back to the flat text in case no block geometry was returned.
      return recognised.text
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList(growable: false);
    }

    return _groupLinesIntoRows(lines);
  }

  List<String> _groupLinesIntoRows(List<TextLine> lines) {
    final sorted = List<TextLine>.from(lines)
      ..sort((first, second) {
        final byTop = first.boundingBox.center.dy.compareTo(
          second.boundingBox.center.dy,
        );
        return byTop != 0
            ? byTop
            : first.boundingBox.left.compareTo(second.boundingBox.left);
      });

    final averageHeight =
        sorted.fold<double>(
          0,
          (total, line) => total + line.boundingBox.height,
        ) /
        sorted.length;
    // Half a line height keeps two columns of the same row together without
    // swallowing the row below it.
    final tolerance = averageHeight <= 0 ? 1.0 : averageHeight * 0.5;

    final rows = <List<TextLine>>[];
    var currentCentre = double.negativeInfinity;

    for (final line in sorted) {
      final centre = line.boundingBox.center.dy;
      if (rows.isEmpty || (centre - currentCentre).abs() > tolerance) {
        rows.add(<TextLine>[line]);
        currentCentre = centre;
      } else {
        rows.last.add(line);
      }
    }

    return rows
        .map((row) {
          final ordered = List<TextLine>.from(row)
            ..sort(
              (first, second) =>
                  first.boundingBox.left.compareTo(second.boundingBox.left),
            );
          return ordered
              .map((line) => line.text.trim())
              .where((text) => text.isNotEmpty)
              .join(' ')
              .trim();
        })
        .where((row) => row.isNotEmpty)
        .toList(growable: false);
  }
}
