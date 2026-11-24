import 'package:flutter_test/flutter_test.dart';
import 'package:personal_shopping_tracker/utils/username.dart';

void main() {
  group('normalizeUsername', () {
    test('is not case sensitive and drops a leading @', () {
      expect(normalizeUsername('  @Aina_99 '), 'aina_99');
      expect(normalizeUsername('AINA'), 'aina');
    });
  });

  group('validateUsername', () {
    test('accepts letters, numbers, dots and underscores', () {
      expect(validateUsername('aina_99'), isNull);
      expect(validateUsername('nik.aina'), isNull);
      expect(validateUsername('@Aina99'), isNull);
      expect(validateUsername('abc'), isNull);
      expect(validateUsername('a' * 20), isNull);
    });

    test('rejects empty, too short and too long names', () {
      expect(validateUsername(null), kUsernameRequiredMessage);
      expect(validateUsername('   '), kUsernameRequiredMessage);
      expect(validateUsername('ab'), kUsernameLengthMessage);
      expect(validateUsername('a' * 21), kUsernameLengthMessage);
    });

    test('rejects spaces, symbols and an email address', () {
      expect(validateUsername('aina 99'), kUsernameCharactersMessage);
      expect(validateUsername('aina-99'), kUsernameCharactersMessage);
      expect(validateUsername('aina!'), kUsernameCharactersMessage);
      expect(validateUsername('aina@gmail.com'), kUsernameCharactersMessage);
    });
  });

  group('looksLikeEmail', () {
    test('tells an email address from a username', () {
      expect(looksLikeEmail('aina@gmail.com'), isTrue);
      expect(looksLikeEmail('aina_99'), isFalse);
    });

    test('a leading @ on a username is not an email address', () {
      expect(looksLikeEmail('@aina_99'), isFalse);
      expect(looksLikeEmail(' @Aina '), isFalse);
    });
  });

  group('maskEmail', () {
    test('hides the middle of the address', () {
      expect(maskEmail('nikainanashuha@gmail.com'), startsWith('ni'));
      expect(maskEmail('nikainanashuha@gmail.com'), endsWith('@gmail.com'));
      expect(maskEmail('nikainanashuha@gmail.com'), contains('*'));
      expect(maskEmail('nikainanashuha@gmail.com'), isNot(contains('kai')));
    });

    test('copes with very short names and non-emails', () {
      expect(maskEmail('a@b.com'), 'a*@b.com');
      expect(maskEmail('no-at-sign'), 'no-at-sign');
    });
  });
}
