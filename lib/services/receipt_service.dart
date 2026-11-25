import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'receipt_image.dart';

/// Stores the photo of a scanned receipt (`receipts/{id}`), so a student can
/// open the receipt an expense came from.
///
/// One receipt document is shared by every expense created from that receipt.
/// The photo is a compressed base64 JPEG inside the document, because Cloud
/// Storage is not enabled (see [ReceiptImage]). Keeping it out of `expenses`
/// means the expense list never downloads photos.
class ReceiptService {
  ReceiptService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _receipts =>
      _firestore.collection('receipts');

  /// A short, plain reason a receipt photo could not be stored, for the message
  /// shown to the student. Without it the failure is invisible.
  static String describeFailure(Object error) {
    if (error is FirebaseException) {
      if (error.code == 'permission-denied') {
        return 'Firebase refused the photo. Publish firestore.rules with '
            '`firebase deploy --only firestore:rules --project '
            'personal-shopping-tracke-9b3a0`';
      }
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        return 'there is no connection';
      }
      return 'database error ${error.code}';
    }
    if (error is FormatException) return error.message;
    return 'unexpected error (${error.runtimeType})';
  }

  /// Saves [jpeg] (already compressed) and returns the new receipt id.
  Future<String> saveReceipt({
    required String studentId,
    required Uint8List jpeg,
  }) async {
    if (jpeg.isEmpty || jpeg.length > ReceiptImage.maxBytes) {
      throw const FormatException('The receipt photo is empty or too large.');
    }
    final document = _receipts.doc();
    await document.set(<String, dynamic>{
      'studentId': studentId,
      'imageBase64': base64Encode(jpeg),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return document.id;
  }

  /// The stored photo, or null when the receipt no longer exists.
  Future<Uint8List?> fetchImage(String receiptId) async {
    final snapshot = await _receipts.doc(receiptId).get();
    final encoded = snapshot.data()?['imageBase64']?.toString();
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } on FormatException {
      return null;
    }
  }

  Future<void> deleteReceipt(String receiptId) {
    return _receipts.doc(receiptId).delete();
  }

  /// Used when a student deletes their account (UCD005).
  Future<void> deleteReceiptsForStudent(String studentId) async {
    final snapshot = await _receipts
        .where('studentId', isEqualTo: studentId)
        .get();
    if (snapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.delete(document.reference);
    }
    await batch.commit();
  }
}
