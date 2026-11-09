import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/main.dart';

void main() {
  test('App class can be instantiated', () {
    const app = PersonalShoppingTrackerApp();

    expect(app, isNotNull);
  });
}