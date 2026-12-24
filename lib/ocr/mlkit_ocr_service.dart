import 'dart:io';

import 'dart:math';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_service.dart';
import 'receipt_parser.dart';

/// On-device implementation of [OcrService] backed by
/// `google_mlkit_text_recognition` 1.0.1.
///
/// The picked image is handed to ML Kit as an [InputImage] built from its file
/// path. Receipt photos are stored separately in Firestore after review.
class MlKitOcrService implements OcrService, PrintedPriceReader, BarcodeReader {
  MlKitOcrService({TextRecognizer? recognizer})
    : _recognizer =
          recognizer ?? TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  /// Created on first use: only a price tag or label needs it.
  BarcodeScanner? _barcodeScanner;

  /// The product barcode formats. QR codes (links, Wi-Fi, contacts) are not
  /// product codes.
  static const List<BarcodeFormat> _productFormats = [
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upca,
    BarcodeFormat.upce,
    BarcodeFormat.code128,
    BarcodeFormat.code39,
    BarcodeFormat.code93,
    BarcodeFormat.itf,
    BarcodeFormat.codabar,
  ];

  @override
  Future<List<String>> readBarcodes(String imagePath) async {
    if (_isDisposed || !await File(imagePath).exists()) return const [];
    try {
      final scanner = _barcodeScanner ??= BarcodeScanner(
        formats: _productFormats,
      );
      final found = await scanner.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return [
        for (final barcode in found)
          if ((barcode.rawValue ?? '').trim().isNotEmpty)
            barcode.rawValue!.trim(),
      ];
    } catch (_) {
      // No barcode reading is never a reason to fail the scan.
      return const [];
    }
  }

  bool _isDisposed = false;
  final Map<String, double?> _prominentPrices = <String, double?>{};

  @override
  double? prominentPriceFor(String imagePath) => _prominentPrices[imagePath];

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
    final item = parseSingleItemFromLines(
      lines,
      mainPrice: prominentPriceFor(imagePath),
    );
    if (item.itemName.isEmpty && item.price == null) {
      throw const OcrUnreadableException();
    }
    return item;
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await _barcodeScanner?.close();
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

    _prominentPrices[imagePath] = findProminentPrice(
      lines.map((line) => (text: line.text, height: _letterHeight(line))),
    );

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

  /// The height of the letters. The bounding box of a slanted line is taller
  /// than its text, so the corner points are used when they are known.
  double _letterHeight(TextLine line) {
    final corners = line.cornerPoints;
    if (corners.length < 4) return line.boundingBox.height;
    final dx = (corners[3].x - corners[0].x).toDouble();
    final dy = (corners[3].y - corners[0].y).toDouble();
    return sqrt(dx * dx + dy * dy);
  }

  /// How far the photo is turned, in radians: the middle angle of the long
  /// lines of text. 0 for a screenshot or a straight photo.
  double _skewOf(List<TextLine> lines) {
    final angles = <double>[];
    for (final line in lines) {
      final corners = line.cornerPoints;
      if (corners.length < 4) continue;
      final dx = (corners[1].x - corners[0].x).toDouble();
      final dy = (corners[1].y - corners[0].y).toDouble();
      // A short word gives too rough an angle.
      if (dx <= 0 || sqrt(dx * dx + dy * dy) < _letterHeight(line) * 3) {
        continue;
      }
      angles.add(atan2(dy, dx));
    }
    if (angles.isEmpty) return 0;
    angles.sort();
    final middle = angles[angles.length ~/ 2];
    final degrees = middle.abs() * 180 / pi;
    return degrees < 0.5 || degrees > 30 ? 0 : middle;
  }

  List<String> _groupLinesIntoRows(List<TextLine> lines) {
    // On a slanted photo the price at the right end of a row sits higher or
    // lower than its name, so heights are compared along the slant.
    final skew = _skewOf(lines);
    final slope = tan(skew);
    double centreOf(TextLine line) =>
        line.boundingBox.center.dy - slope * line.boundingBox.center.dx;

    final sorted = List<TextLine>.from(lines)
      ..sort((first, second) {
        final byTop = centreOf(first).compareTo(centreOf(second));
        return byTop != 0
            ? byTop
            : first.boundingBox.left.compareTo(second.boundingBox.left);
      });

    final averageHeight =
        sorted.fold<double>(
          0,
          (total, line) =>
              total +
              (skew == 0 ? line.boundingBox.height : _letterHeight(line)),
        ) /
        sorted.length;
    // Half a line height keeps two columns of the same row together without
    // swallowing the row below it.
    final tolerance = averageHeight <= 0 ? 1.0 : averageHeight * 0.5;

    final rows = <List<TextLine>>[];
    var currentCentre = double.negativeInfinity;

    for (final line in sorted) {
      final centre = centreOf(line);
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
