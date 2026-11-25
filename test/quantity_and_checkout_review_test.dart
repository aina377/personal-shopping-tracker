import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/ocr/ocr_service.dart';
import 'package:personal_shopping_tracker/shopping/checkout_review_sheet.dart';
import 'package:personal_shopping_tracker/shopping/shopping_item_editor.dart';
import 'package:personal_shopping_tracker/widgets/quantity_stepper.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

Widget _host(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(
    body: Center(child: SizedBox(width: 160, child: child)),
  ),
);

void main() {
  group('QuantityStepper', () {
    testWidgets('+ and − change the quantity by one, never below 1', (
      tester,
    ) async {
      final controller = TextEditingController(text: '1');
      addTearDown(controller.dispose);
      await tester.pumpWidget(_host(QuantityStepper(controller: controller)));

      final minus = find.byTooltip('Decrease quantity');
      final plus = find.byTooltip('Increase quantity');

      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(Icons.remove_rounded),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(plus);
      await tester.tap(plus);
      await tester.pump();
      expect(controller.text, '3');

      await tester.tap(minus);
      await tester.pump();
      expect(controller.text, '2');
    });

    testWidgets('the number can still be typed, and 0 is refused', (
      tester,
    ) async {
      final controller = TextEditingController(text: '1');
      final formKey = GlobalKey<FormState>();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          Form(
            key: formKey,
            child: QuantityStepper(controller: controller),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '12');
      expect(controller.text, '12');
      expect(formKey.currentState!.validate(), isTrue);

      await tester.enterText(find.byType(TextField), '0');
      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text(QuantityStepper.defaultError), findsOneWidget);
    });
  });

  group('checkout review', () {
    const result = CheckoutScanResult(
      items: [
        ScannedItem(itemName: "L'Oreal Night Cream", price: 14.31),
        ScannedItem(itemName: 'Febreze Spray', price: 11.40),
      ],
      totalPayable: 30.90,
      totalRank: 2,
    );

    Future<List<ShoppingItemDraft>?> open(WidgetTester tester) async {
      List<ShoppingItemDraft>? returned;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  returned = await showCheckoutReviewSheet(
                    context: context,
                    result: result,
                    screenshots: 2,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return returned;
    }

    testWidgets('lists the items and the shipping the total adds', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('2 items found'), findsOneWidget);
      expect(find.text(kCheckoutFeesName), findsOneWidget);
      expect(find.text('RM 5.19'), findsOneWidget);
      expect(find.text('Add 3 items to list'), findsOneWidget);
    });

    testWidgets('an unticked line is not added', (tester) async {
      List<ShoppingItemDraft>? returned;
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  returned = await showCheckoutReviewSheet(
                    context: context,
                    result: result,
                    screenshots: 2,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Untick the shipping line.
      await tester.tap(find.byType(Checkbox).last);
      await tester.pump();
      expect(find.text('Add 2 items to list'), findsOneWidget);

      await tester.tap(find.text('Add 2 items to list'));
      await tester.pumpAndSettle();

      expect(returned!.map((d) => d.itemName), [
        "L'Oreal Night Cream",
        'Febreze Spray',
      ]);
      expect(returned!.map((d) => d.price), [14.31, 11.40]);
    });
  });
}
