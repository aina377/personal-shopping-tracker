/// Finds the number that identifies a document: the receipt, invoice, order or
/// transaction number printed on it. Two photos of the same document carry the
/// same number, which is how the app notices that a document was uploaded
/// before.
///
/// It reads only a number that has a label in front of it, such as
/// "Receipt Number: 260808T3HYU63C", and returns null when it is not sure.
/// A missing number only means the duplicate check falls back to the other
/// checks; a wrong one could stop a real expense, so the rules are strict.
///
/// The labels are tried in a fixed order, so scanning the same receipt twice
/// gives the same main number: the receipt, invoice or bill number the shop
/// printed first, then the order number, then the transaction or reference
/// number of the payment. Every number found is returned, because a second
/// photo of the same receipt may read a different line well.
library;

/// The labels, most reliable first. A label may match the wrong way a scanner
/// reads it ("Eill No" for "Bill No").
const List<String> _labels = [
  r'receipt',
  r'(?:inv(?:oice)?|ivoice|invoce|inoice)',
  r'(?:bill|eill|b[1il]{2}l)',
  r'order',
  r'txn',
  r'trx',
  r'reference',
  r'ref',
  r'transaction',
  r'trans',
  r'document',
  r'doc',
];

/// "No. BIL" as a label of its own, as on a water or electricity bill. The
/// recogniser reads the B of BIL as an S now and then.
const String _noBillLabel = r'no\.?\s*[bs][1il]l';

/// A word that says "this is a number": No, Number, ID, SN or #. "ho" is how a
/// scanner often reads a small "no".
const String _numberWord =
    r'(?:no(?![a-z])\.?|ho\b|n0\b|number|num\.?|id|sn|#)';

/// The most numbers kept for one document.
const int _maxNumbers = 6;

/// The main number of the document, or null.
String? findReferenceNumber(List<String> lines) {
  final all = findReferenceNumbers(lines);
  return all.isEmpty ? null : all.first;
}

/// Every number found, the main one first. Numbers that are the same once the
/// punctuation is ignored are listed once.
List<String> findReferenceNumbers(List<String> lines) {
  final found = <String>[];
  final seen = <String>{};

  void add(String value) {
    final key = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (key.isEmpty || !seen.add(key)) return;
    if (found.length < _maxNumbers) found.add(value);
  }

  for (final label in [..._labels, _noBillLabel]) {
    final needsWord = label != _noBillLabel;
    final word = needsWord ? '\\s*$_numberWord' : '';
    // "Receipt No: 123", "Receipt Number 123", "Receipt #123", "INV NO #: 123"
    // or, with a colon, "Receipt: 123".
    final withWord = RegExp(
      '\\b$label$word[\\s:#\\-.]*([A-Z0-9][A-Z0-9\\-/]{3,})',
      caseSensitive: false,
    );
    final withColon = RegExp(
      '\\b$label\\s*:\\s*([A-Z0-9][A-Z0-9\\-/]{3,})',
      caseSensitive: false,
    );

    for (final line in lines) {
      for (final pattern in [withWord, if (needsWord) withColon]) {
        final match = pattern.firstMatch(line);
        final value = match?.group(1);
        if (value != null && _looksLikeReference(value)) add(value);
      }
    }

    // The scanner often reads a table of labels and a table of values as two
    // blocks: "Document No. :" in one line and the number a few lines later,
    // after the other labels' values. The first value that looks like a
    // reference after a label that stands alone is taken.
    final alone = RegExp(
      needsWord
          ? '\\b$label\\s*$_numberWord\\s*[:#\\-]?\\s*\$'
          : '\\b$label\\s*[:#\\-.]?\\s*\$',
      caseSensitive: false,
    );
    for (var i = 0; i < lines.length; i++) {
      if (!alone.hasMatch(lines[i].trim())) continue;
      final end = i + 1 + _lookAhead < lines.length
          ? i + 1 + _lookAhead
          : lines.length;
      var taken = false;
      for (final next in lines.sublist(i + 1, end)) {
        final tokens = next.trim().split(RegExp(r'\s+'));
        for (final token in tokens) {
          final value = token.replaceAll(RegExp(r'^[:#]+|[:,.;]+$'), '');
          if (!_looksLikeReference(value)) continue;
          // "0159450K" and "734055-M" are the registration numbers of
          // companies, which sit near the first labels of a receipt's header.
          // A reference of a payment may end in a letter, so it is only
          // refused after the receipt, invoice, bill and order labels.
          if (_labels.indexOf(label) < 4 &&
              RegExp(r'^\d{5,}-?[A-Za-z]$').hasMatch(value)) {
            continue;
          }
          // A number beside other words (an address line) must be a real
          // number, not a word with a digit in it.
          if (tokens.length > 1 && _digitCount(value) < 3) continue;
          add(value);
          taken = true;
          break;
        }
        if (taken) break;
      }
    }
  }

  // A number printed near the top with no label, in the shape shops use for
  // their own document numbers: "CR-GMT26000613" (letters, a dash, a branch
  // code, then at least eight digits). Only this strict shape is trusted.
  if (found.isEmpty) {
    final shape = RegExp(r'\b([A-Z]{1,3}-[A-Z]{2,5}\d{8,})\b');
    for (final line in lines.take(15)) {
      final match = shape.firstMatch(line);
      if (match != null) {
        add(match.group(1)!);
        break;
      }
    }
  }
  return found;
}

/// How many lines after a label standing alone are searched for its value.
const int _lookAhead = 5;

int _digitCount(String value) => RegExp(r'\d').allMatches(value).length;

/// At least five letters or digits with a digit among them, and not a date.
bool _looksLikeReference(String value) {
  final letters = value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (letters.length < 5) return false;
  if (!RegExp(r'\d').hasMatch(letters)) return false;
  if (RegExp(r'^\d{1,2}[/-]\d{1,2}[/-]\d{2,4}$').hasMatch(value)) return false;
  return true;
}

/// [first] and [second] as one list without repeats, [first] leading. Numbers
/// that are the same once punctuation is ignored count as one.
List<String> mergeReferences(List<String> first, List<String> second) {
  final merged = <String>[];
  final seen = <String>{};
  for (final value in [...first, ...second]) {
    final key = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (key.isEmpty || !seen.add(key)) continue;
    if (merged.length < _maxNumbers) merged.add(value);
  }
  return merged;
}
