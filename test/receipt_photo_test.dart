import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:personal_shopping_tracker/services/receipt_image.dart';
import 'package:personal_shopping_tracker/services/receipt_service.dart';
import 'package:personal_shopping_tracker/widgets/receipt_photo_card.dart';

/// A noisy photo-like image: noise does not compress well, which is the worst
/// case for the size limit.
Uint8List _noisyJpeg(int width, int height, {int quality = 95}) {
  final random = Random(7);
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    pixel
      ..r = random.nextInt(256)
      ..g = random.nextInt(256)
      ..b = random.nextInt(256);
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: quality));
}

/// A small PNG made with the image package, so it is certainly valid.
final Uint8List _png = Uint8List.fromList(
  img.encodePng(img.Image(width: 8, height: 8)),
);

void main() {
  failureReasonTests();

  group('ReceiptImage.compress', () {
    test('a large noisy photo ends up within the size limit', () {
      final original = _noisyJpeg(2400, 3200);
      expect(original.length, greaterThan(ReceiptImage.maxBytes));

      final result = ReceiptImage.compress(original);

      expect(result.length, lessThanOrEqualTo(ReceiptImage.maxBytes));
      final decoded = img.decodeJpg(result)!;
      expect(max(decoded.width, decoded.height), lessThanOrEqualTo(1280));
    });

    test('the stored size fits a Firestore document after base64', () {
      // base64 grows data by a third; the rules cap the text at 850,000.
      expect(ReceiptImage.maxBytes * 4 / 3, lessThan(850000));
    });

    test('keeps the proportions of the receipt', () {
      final result = ReceiptImage.compress(_noisyJpeg(1500, 3000));
      final decoded = img.decodeJpg(result)!;

      expect(decoded.height / decoded.width, closeTo(2.0, 0.05));
    });

    test('a small photo is not enlarged', () {
      final result = ReceiptImage.compress(_noisyJpeg(400, 600, quality: 90));
      final decoded = img.decodeJpg(result)!;

      expect(decoded.width, 400);
      expect(decoded.height, 600);
    });

    test('a PNG is accepted and stored as a JPEG', () {
      final result = ReceiptImage.compress(_png);

      expect(img.decodeJpg(result), isNotNull);
    });

    test('something that is not an image is refused', () {
      expect(
        () => ReceiptImage.compress(Uint8List.fromList([1, 2, 3, 4])),
        throwsFormatException,
      );
    });
  });

  group('ReceiptPhotoCard', () {
    Future<void> show(
      WidgetTester tester,
      Future<Uint8List?> Function(String id) loader,
    ) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReceiptPhotoCard(receiptId: 'r1', loader: loader),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the stored photo and opens it full screen', (
      tester,
    ) async {
      final asked = <String>[];
      await show(tester, (id) async {
        asked.add(id);
        return _png;
      });
      await tester.pumpAndSettle();

      expect(asked, ['r1']);
      expect(find.text('Scanned receipt'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.text('Tap to enlarge'));
      await tester.pumpAndSettle();

      expect(find.byType(ReceiptViewerPage), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('says so when the photo no longer exists', (tester) async {
      await show(tester, (id) async => null);
      await tester.pumpAndSettle();

      expect(
        find.text('The photo of this receipt is no longer available.'),
        findsOneWidget,
      );
    });

    testWidgets('a failed load can be retried', (tester) async {
      var calls = 0;
      await show(tester, (id) async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return _png;
      });
      await tester.pumpAndSettle();
      expect(find.text('Unable to load the receipt photo.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.byType(Image), findsOneWidget);
    });
  });
}

void failureReasonTests() {
  group('ReceiptService.describeFailure', () {
    test('names unpublished rules for permission-denied', () {
      expect(
        ReceiptService.describeFailure(
          FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
        ),
        contains('firestore.rules'),
      );
    });

    test('names a missing connection', () {
      expect(
        ReceiptService.describeFailure(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        ),
        contains('connection'),
      );
    });

    test('passes on the message of a photo that is not usable', () {
      expect(
        ReceiptService.describeFailure(const FormatException('Too big.')),
        'Too big.',
      );
    });

    test('never hides an unknown failure', () {
      expect(ReceiptService.describeFailure(StateError('x')), contains('StateError'));
    });
  });
}
