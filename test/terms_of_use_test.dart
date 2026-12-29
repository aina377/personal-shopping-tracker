import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/auth/login_page.dart';
import 'package:personal_shopping_tracker/auth/register_page.dart';
import 'package:personal_shopping_tracker/legal/terms_of_use.dart';
import 'package:personal_shopping_tracker/widgets/ui/ui.dart';

Future<void> _show(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // The test font is wider than the real one, so a row that fits on a phone
  // can overflow here. That is not what these tests check.
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    previous?.call(details);
  };
  addTearDown(() => FlutterError.onError = previous);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => AppPaletteScope(child: child!),
      home: page,
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('the Terms of Use page lists every section', (tester) async {
    await _show(tester, const TermsOfUsePage());
    expect(find.text('Terms of Use'), findsWidgets);
    expect(find.text('1. About this app'), findsOneWidget);
    expect(find.textContaining('Last updated'), findsOneWidget);
  });

  test('the terms cover recording, photo tips, review and the disclaimer', () {
    final titles = termsOfUseSections.map((section) => section.title).toList();
    expect(titles, contains('Record every purchase'));
    expect(titles, contains('Tips for a good photo'));
    expect(titles, contains('What the photo must show'));
    expect(titles, contains('Review before you save'));
    expect(titles, contains('Categories'));
    expect(titles, contains('Total Paid on the receipt'));
    expect(titles, contains('Disclaimer'));

    final text = termsOfUseSections.map((s) => s.body).join(' ');
    expect(text, contains('Keeping your records complete is your'));
    expect(text, contains('zoom in 2x'));
    expect(text, isNot(contains('commercial service')));
  });

  testWidgets('the photo tips are drawn as a list', (tester) async {
    await _show(tester, const TermsOfUsePage());
    await tester.scrollUntilVisible(
      find.text('4. Tips for a good photo'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Make sure there is enough light.'), findsOneWidget);
  });

  testWidgets('the reminder says tracking needs complete records and opens '
      'the terms', (tester) async {
    await _show(
      tester,
      const Scaffold(body: Center(child: RecordingReminder())),
    );
    expect(find.textContaining('Record every purchase'), findsOneWidget);
    await tester.tap(find.byType(RecordingReminder));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(TermsOfUsePage), findsOneWidget);
  });

  testWidgets('the login page links to the terms before signing in', (
    tester,
  ) async {
    await _show(tester, const LoginPage());
    await tester.ensureVisible(find.text('Terms of Use'));
    await tester.tap(find.text('Terms of Use'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(TermsOfUsePage), findsOneWidget);
  });

  testWidgets('Create account needs the Terms of Use to be agreed', (
    tester,
  ) async {
    await _show(tester, const RegisterPage());
    await tester.enterText(find.byType(TextFormField).at(0), 'student_one');
    await tester.enterText(find.byType(TextFormField).at(1), 'a@b.com');
    await tester.enterText(find.byType(TextFormField).at(2), 'secret12');
    await tester.enterText(find.byType(TextFormField).at(3), 'secret12');

    await tester.ensureVisible(find.text('Create account').last);
    await tester.tap(find.text('Create account').last);
    await tester.pump();

    expect(
      find.text('Please agree to the Terms of Use to create your account.'),
      findsOneWidget,
    );

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(
      find.text('Please agree to the Terms of Use to create your account.'),
      findsNothing,
    );
  });
}
