import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/intro/intro_page.dart';
import 'package:personal_shopping_tracker/legal/terms_of_use.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An [IntroStore] that remembers the answer in memory.
class _MemoryStore extends IntroStore {
  _MemoryStore({this.accepted = false});

  bool accepted;
  int saves = 0;

  @override
  Future<bool> isAccepted() async => accepted;

  @override
  Future<void> markAccepted() async {
    saves++;
    accepted = true;
  }
}

Future<void> _show(WidgetTester tester, IntroStore store) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: IntroGate(
        store: store,
        animate: false,
        child: const Scaffold(body: Center(child: Text('Login page'))),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the first launch shows the introduction, not the login page', (
    tester,
  ) async {
    await _show(tester, _MemoryStore());
    expect(find.text(introSlides.first.title), findsOneWidget);
    expect(find.text('Login page'), findsNothing);
  });

  testWidgets('every slide can be reached with Next', (tester) async {
    await _show(tester, _MemoryStore());
    for (final slide in introSlides.skip(1)) {
      await _next(tester);
      expect(find.text(slide.title), findsOneWidget);
    }
    await _next(tester);
    expect(find.text('Before you start'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('Skip jumps to the Terms of Use', (tester) async {
    await _show(tester, _MemoryStore());
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Before you start'), findsOneWidget);
  });

  testWidgets('Get started stays off until the Terms are ticked', (
    tester,
  ) async {
    final store = _MemoryStore();
    await _show(tester, store);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Get started'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(store.saves, 0);
    expect(find.text('Login page'), findsNothing);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Get started'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(store.saves, 1);
    expect(find.text('Login page'), findsOneWidget);
  });

  testWidgets('the Terms link opens the full Terms of Use', (tester) async {
    await _show(tester, _MemoryStore());
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Terms of Use'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(TermsOfUsePage), findsOneWidget);
  });

  testWidgets('once accepted the login page opens straight away', (
    tester,
  ) async {
    await _show(tester, _MemoryStore(accepted: true));
    expect(find.text('Login page'), findsOneWidget);
    expect(find.text(introSlides.first.title), findsNothing);
  });

  test(
    'the answer is kept in the app storage, so a reinstall asks again',
    () async {
      SharedPreferences.setMockInitialValues({});
      const store = IntroStore();
      expect(await store.isAccepted(), isFalse);
      await store.markAccepted();
      expect(await store.isAccepted(), isTrue);

      // Deleting the app clears this storage.
      SharedPreferences.setMockInitialValues({});
      expect(await store.isAccepted(), isFalse);
    },
  );
}
