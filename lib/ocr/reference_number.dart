/// Finds the number that identifies a document: the receipt, invoice, order or
/// transaction number printed on it. Two photos of the same document carry the
/// same number, which is how the app notices that a document was uploaded
/// before.
///
/// It reads only a number that has a label in front of it, such as
/// "Receipt Number: 260808T3HYU63C", and returns null when it is not sure.
/// A missing number only means the duplicate check falls back to the other
/// checks; a wrong one could stop a real expense, so the rules are strict.
library;

/// The labels, most reliable first. The first label found in the text wins.
const List<String> _labels = [
  r'receipt',
  r'invoice',
  r'inv',
  r'order',
  r'transaction',
  r'trans',
  r'trx',
  r'reference',
  r'ref',
  r'bill',
  r'document',
  r'doc',
];

/// A word that says "this is a number": No, Number, ID, SN or #.
const String _numberWord = r'(?:no\.?|number|num\.?|id|sn|#)';

String? findReferenceNumber(List<String> lines) {
  for (final label in _labels) {
    // "Receipt No: 123", "Receipt Number 123", "Receipt #123" or, with a
    // colon, "Receipt: 123".
    final withWord = RegExp(
      '\\b$label\\s*$_numberWord\\s*[:#\\-]?\\s*([A-Z0-9][A-Z0-9\\-/]{3,})',
      caseSensitive: false,
    );
    final withColon = RegExp(
      '\\b$label\\s*:\\s*([A-Z0-9][A-Z0-9\\-/]{3,})',
      caseSensitive: false,
    );

    for (final line in lines) {
      for (final pattern in [withWord, withColon]) {
        final match = pattern.firstMatch(line);
        final value = match?.group(1);
        if (value != null && _looksLikeReference(value)) return value;
      }
    }

    // The scanner often reads a table of labels and a table of values as two
    // blocks: "Document No. :" in one line and the number a few lines later,
    // after the other labels' values. The first value that looks like a
    // reference after a label that stands alone is taken.
    final alone = RegExp(
      '\\b$label\\s*$_numberWord\\s*[:#\\-]?\\s*\$',
      caseSensitive: false,
    );
    for (var i = 0; i < lines.length; i++) {
      if (!alone.hasMatch(lines[i].trim())) continue;
      final end = i + 1 + _lookAhead < lines.length
          ? i + 1 + _lookAhead
          : lines.length;
      for (final next in lines.sublist(i + 1, end)) {
        for (final token in next.split(RegExp(r'\s+'))) {
          final value = token.replaceAll(RegExp(r'^[:#]+|[:,.;]+$'), '');
          if (_looksLikeReference(value)) return value;
        }
      }
    }
  }
  return null;
}

/// How many lines after a label standing alone are searched for its value.
const int _lookAhead = 5;

/// At least five letters or digits with a digit among them, and not a date.
bool _looksLikeReference(String value) {
  final letters = value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (letters.length < 5) return false;
  if (!RegExp(r'\d').hasMatch(letters)) return false;
  if (RegExp(r'^\d{1,2}[/-]\d{1,2}[/-]\d{2,4}$').hasMatch(value)) return false;
  return true;
}
