/// Pure receipt text parsing for UCD007 (Scan Receipt) and UCD021.
///
/// Everything in this file works on plain `List<String>` lines, so it has no
/// Flutter and no ML Kit import and can be unit tested on the Dart VM. The
/// device specific part lives in `mlkit_ocr_service.dart`.
library;

import 'category_keywords.dart';
import 'ocr_service.dart';

/// Turns the recognised receipt [lines] into reviewable items plus the receipt
/// date, when one could be detected.
///
/// Nothing is saved from here: the caller shows the result in the review list
/// first (SRS UCD007 step 3).
ReceiptScanResult parseReceiptLines(List<String> lines) {
  final normalised = lines
      .map(_normaliseLine)
      .where((line) => line.isNotEmpty)
      .toList(growable: false);

  final items = <ScannedItem>[];
  // A receipt often prints the item name and its amount on separate lines.
  // The name of the previous amount-less line is remembered so an amount-only
  // line can still be paired with it.
  String? pendingName;

  final adjustments = <ReceiptAdjustment>[];
  double? totalPaid;
  var totalRank = 0;

  for (final line in normalised) {
    if (_isDateOrTimeLine(line)) {
      pendingName = null;
      continue;
    }

    // Discount, voucher and shipping lines are read as signed adjustments
    // instead of being thrown away or mistaken for purchased items.
    final adjustment = _readAdjustment(line);
    if (adjustment != null) {
      adjustments.add(adjustment);
      pendingName = null;
      continue;
    }

    final total = _readTotal(line);
    if (total != null) {
      if (total.rank >= totalRank) {
        totalRank = total.rank;
        totalPaid = total.amount;
      }
      pendingName = null;
      continue;
    }

    if (_isNonItemLine(line)) {
      pendingName = null;
      continue;
    }

    final match = _trailingAmount.firstMatch(line);
    if (match == null) {
      final candidate = _cleanItemName(line);
      pendingName = _isPlausibleName(candidate) ? candidate : null;
      continue;
    }

    final price = parseAmount(match.group(1)!);
    if (price == null || price <= 0 || price > _maxPlausiblePrice) {
      pendingName = null;
      continue;
    }

    var name = _cleanItemName(line.substring(0, match.start));
    if (!_isPlausibleName(name)) {
      name = pendingName ?? '';
    }
    pendingName = null;

    if (!_isPlausibleName(name)) continue;

    items.add(
      ScannedItem(
        itemName: name,
        price: price,
        suggestedCategoryId: matchCategoryId(name),
      ),
    );
  }

  return ReceiptScanResult(
    items: List<ScannedItem>.unmodifiable(items),
    purchaseDate: findPurchaseDate(lines),
    adjustments: List<ReceiptAdjustment>.unmodifiable(adjustments),
    totalPaid: totalPaid,
  );
}

/// Reads a Discount, Voucher, shipping fee or shipping discount line.
///
/// Discount, voucher and shipping discount lines are always negative, whatever
/// sign the OCR printed. A shipping fee is positive, so a fee and an equal
/// shipping discount cancel each other when the adjustments are summed.
/// Returns null when the line is none of these or carries no amount.
ReceiptAdjustment? _readAdjustment(String line) {
  final lower = ' ${line.toLowerCase()} ';
  bool has(List<String> words) =>
      words.any((word) => _containsWholeWord(lower, word));

  final isShipping = has(const [
    'shipping',
    'delivery',
    'postage',
    'penghantaran',
  ]);
  final isReduction = has(const [
    'discount',
    'diskaun',
    'rebate',
    'voucher',
    'baucar',
  ]);

  ReceiptAdjustmentKind kind;
  if (isShipping && isReduction) {
    kind = ReceiptAdjustmentKind.shippingDiscount;
  } else if (isShipping) {
    kind = ReceiptAdjustmentKind.shippingFee;
  } else if (has(const ['voucher', 'baucar'])) {
    kind = ReceiptAdjustmentKind.voucher;
  } else if (isReduction) {
    kind = ReceiptAdjustmentKind.discount;
  } else {
    return null;
  }

  final match = _trailingAmount.firstMatch(line);
  if (match == null) return null;
  final value = parseAmount(match.group(1)!);
  if (value == null || value <= 0 || value > _maxPlausiblePrice) return null;

  final signed = kind == ReceiptAdjustmentKind.shippingFee ? value : -value;
  return ReceiptAdjustment(
    kind: kind,
    label: _cleanItemName(line.substring(0, match.start)),
    amount: signed,
  );
}

/// Reads the receipt total. "Total Paid" outranks "Grand Total", which
/// outranks a plain "Total"; a subtotal is never a total.
({int rank, double amount})? _readTotal(String line) {
  final lower = ' ${line.toLowerCase()} ';
  bool has(List<String> words) =>
      words.any((word) => _containsWholeWord(lower, word));

  int rank;
  if (has(const ['total paid', 'amount paid', 'jumlah bayaran'])) {
    rank = 3;
  } else if (has(const ['grand total', 'amount due', 'jumlah besar'])) {
    rank = 2;
  } else if (has(const ['total', 'jumlah']) &&
      !has(const [
        'sub',
        'subtotal',
        'item',
        'items',
        'qty',
        'tax',
        'sst',
        'gst',
      ])) {
    rank = 1;
  } else {
    return null;
  }

  final match = _trailingAmount.firstMatch(line);
  if (match == null) return null;
  final value = parseAmount(match.group(1)!);
  if (value == null || value <= 0 || value > _maxPlausiblePrice) return null;
  return (rank: rank, amount: value);
}

/// UCD021: best guess of a single item from a price tag, product label or
/// checkout screenshot. [ScannedItem.price] is null when no amount was found.
///
/// Address, phone and postcode lines are ignored. The price is the amount
/// actually payable (a Total line) when there is one, otherwise the single price
/// on the tag or label; "Original price", subtotals, discounts, vouchers and
/// shipping are never taken as the price. On a checkout summary the name is left
/// empty rather than guessed, so the student types it. When several items are
/// listed, they are returned in [ScannedItem.alternatives] for the student to
/// choose from; they are never added together.
ScannedItem parseSingleItemFromLines(List<String> lines) {
  final normalised = lines
      .map(_normaliseLine)
      .where((line) => line.isNotEmpty && !_isAddressLine(line))
      .toList(growable: false);

  final isSummary = _isCheckoutSummary(normalised);
  final total = _checkoutTotal(normalised);
  final price = total ?? _bestSingleItemPrice(normalised);
  final name = isSummary ? '' : _bestSingleItemName(normalised);

  final candidates = isSummary ? const <ScannedItem>[] : _itemCandidates(normalised);

  return ScannedItem(
    itemName: name,
    price: price,
    suggestedCategoryId: name.isEmpty ? null : matchCategoryId(name),
    alternatives: candidates.length >= 2 ? candidates : const <ScannedItem>[],
  );
}

const List<String> _addressWords = <String>[
  'jalan', 'jln', 'taman', 'tmn', 'lorong', 'lrg', 'kampung', 'kpg',
  'persiaran', 'bandar', 'malaysia', 'melaka', 'malacca', 'selangor',
  'johor', 'perak', 'kedah', 'pahang', 'penang', 'pulau pinang', 'sabah',
  'sarawak', 'kelantan', 'terengganu', 'perlis', 'negeri sembilan',
  'kuala lumpur', 'putrajaya', 'labuan',
];

final RegExp _postcode = RegExp(r'(?<!\d)\d{5}(?!\d)');
final RegExp _phoneNumber = RegExp(
  r'\(?\+?60\)?[\s-]?\d{1,2}[\d\s*-]{5,}|(?<!\d)0\d{1,2}[\s-]?\d{3,4}[\s-]?\d{4}(?!\d)|\d{2}\*{3,}\d{2}',
);

/// A delivery address, recipient or phone line on a checkout screen.
bool _isAddressLine(String line) {
  final lower = ' ${line.toLowerCase()} ';
  if (_postcode.hasMatch(line) || _phoneNumber.hasMatch(line)) return true;
  return _addressWords.any((word) => _containsWholeWord(lower, word));
}

/// Words that mark a checkout or order screen rather than a product line.
const List<String> _summaryNoiseWords = <String>[
  'order summary', 'select', 'collection point', 'congrats', 'saving',
  'activate', 'expires', 'free shipping', 'included', 'original price',
  'product', 'payment method', 'shipping', 'tiktok shop', 'items', 'pay',
  'applicable', 'subtotal', 'sub total', 'fee', 'voucher', 'vouchers',
  'discount', 'deliver', 'delivery',
];

/// Phrases that must never be read as the final price.
const List<String> _notFinalPriceWords = <String>[
  'original price', 'subtotal', 'sub total', 'product discount', 'voucher',
  'vouchers', 'discount', 'diskaun', 'shipping', 'delivery', 'fee',
  'payment method', 'saving', 'saved', 'save',
];

final RegExp _negativeAmount = RegExp(
  r'[-−–]\s*(?:rm|myr)?\s*\d',
  caseSensitive: false,
);

bool _isNoiseLine(String line) {
  final lower = ' ${line.toLowerCase()} ';
  return _summaryNoiseWords.any((word) => _containsWholeWord(lower, word));
}

bool _isNotFinalPriceLine(String line) {
  final lower = ' ${line.toLowerCase()} ';
  return _negativeAmount.hasMatch(line) ||
      _notFinalPriceWords.any((word) => _containsWholeWord(lower, word));
}

/// True for an order or checkout screen, where item lines are not reliable.
bool _isCheckoutSummary(List<String> lines) {
  for (final line in lines) {
    final lower = ' ${line.toLowerCase()} ';
    for (final marker in const [
      'order summary',
      'subtotal',
      'sub total',
      'original price',
      'payment method',
    ]) {
      if (_containsWholeWord(lower, marker)) return true;
    }
  }
  return false;
}

/// The amount payable: "Total Paid" or "Amount to pay" first, then a plain
/// "Total" or "Total (n items)". Subtotals and discount lines never count. The
/// amount may sit on the line after its label.
double? _checkoutTotal(List<String> lines) {
  double? best;
  var bestRank = 0;

  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final lower = ' ${line.toLowerCase()} ';
    bool has(List<String> words) =>
        words.any((word) => _containsWholeWord(lower, word));

    int rank;
    if (has(const [
      'total paid',
      'amount to pay',
      'amount due',
      'jumlah bayaran',
    ])) {
      rank = 3;
    } else if (has(const ['total', 'jumlah']) &&
        !has(const [
          'sub',
          'subtotal',
          'discount',
          'saving',
          'saved',
          'shipping',
          'tax',
        ])) {
      rank = 2;
    } else {
      continue;
    }
    if (rank <= bestRank) continue;
    if (_negativeAmount.hasMatch(line)) continue;

    var matches = _anyAmount.allMatches(line).toList();
    if (matches.isEmpty && index + 1 < lines.length) {
      final next = lines[index + 1];
      if (!_negativeAmount.hasMatch(next) && !_letter.hasMatch(next.replaceAll(RegExp(r'rm|myr', caseSensitive: false), ''))) {
        matches = _anyAmount.allMatches(next).toList();
      }
    }
    if (matches.isEmpty) continue;

    final value = parseAmount(matches.last.group(2)!);
    if (value == null || value <= 0 || value > _maxPlausiblePrice) continue;
    best = value;
    bestRank = rank;
  }

  return best;
}

/// Lines that carry both a product name and an amount, for the choice list.
List<ScannedItem> _itemCandidates(List<String> lines) {
  final seen = <String>{};
  final result = <ScannedItem>[];

  for (final line in lines) {
    if (_isDateOrTimeLine(line) ||
        _isNonItemLine(line) ||
        _isNoiseLine(line) ||
        _isNotFinalPriceLine(line)) {
      continue;
    }
    final match = _trailingAmount.firstMatch(line);
    if (match == null) continue;
    final price = parseAmount(match.group(1)!);
    if (price == null || price <= 0 || price > _maxPlausiblePrice) continue;
    final name = _cleanItemName(line.substring(0, match.start));
    if (!_isPlausibleName(name)) continue;
    if (!seen.add('${name.toLowerCase()}|$price')) continue;

    result.add(
      ScannedItem(
        itemName: name,
        price: price,
        suggestedCategoryId: matchCategoryId(name),
      ),
    );
  }

  return result;
}

/// Reads the first usable date out of [lines]. Supports `dd/mm/yyyy`,
/// `dd-mm-yyyy`, `dd.mm.yyyy`, two digit years and `yyyy-mm-dd`. Returns null
/// when no date was detected, and the caller then uses the current date and
/// time (SRS UCD007 alternative 2.2).
DateTime? findPurchaseDate(List<String> lines) {
  for (final raw in lines) {
    final line = _normaliseLine(raw);
    if (line.isEmpty) continue;

    final isoMatch = _isoDate.firstMatch(line);
    if (isoMatch != null) {
      final date = _buildDate(
        year: int.parse(isoMatch.group(1)!),
        month: int.parse(isoMatch.group(2)!),
        day: int.parse(isoMatch.group(3)!),
        time: _timeOfDay(line),
      );
      if (date != null) return date;
    }

    final localMatch = _dayFirstDate.firstMatch(line);
    if (localMatch != null) {
      final date = _buildDate(
        year: _expandYear(int.parse(localMatch.group(3)!)),
        month: int.parse(localMatch.group(2)!),
        day: int.parse(localMatch.group(1)!),
        time: _timeOfDay(line),
      );
      if (date != null) return date;
    }
  }

  return null;
}

/// Reads a money amount such as `8.50`, `RM 12,90` or `1,234.50`.
double? parseAmount(String raw) {
  var text = raw.trim().toLowerCase().replaceAll(RegExp(r'(rm|myr)'), '');
  text = text.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (text.isEmpty) return null;

  final lastDot = text.lastIndexOf('.');
  final lastComma = text.lastIndexOf(',');
  final decimalIndex = lastDot > lastComma ? lastDot : lastComma;

  if (decimalIndex >= 0 && text.length - decimalIndex - 1 == 2) {
    // The last separator is followed by exactly two digits, so it is the
    // decimal separator and every other separator groups thousands.
    final whole = text
        .substring(0, decimalIndex)
        .replaceAll(RegExp(r'[.,]'), '');
    final fraction = text.substring(decimalIndex + 1);
    return double.tryParse('${whole.isEmpty ? '0' : whole}.$fraction');
  }

  return double.tryParse(text.replaceAll(RegExp(r'[.,]'), ''));
}

/// Lines that are receipt bookkeeping rather than purchased items.
///
/// The first group is required by the SRS; the rest are the footer lines that
/// Malaysian receipts print and that would otherwise be saved as expenses.
const List<String> nonItemKeywords = <String>[
  'total',
  'subtotal',
  'sub total',
  'sub-total',
  'cash',
  'change',
  'gst',
  'sst',
  'rounding',
  'tel',
  'invoice',
  'receipt',
  // Safe additions.
  'resit',
  'jumlah',
  'tunai',
  'baki',
  'nett',
  'net amount',
  'amount due',
  'amount paid',
  'tendered',
  'tender',
  'service charge',
  'svc charge',
  'discount',
  'diskaun',
  'balance',
  'taxable',
  'tax',
  'visa',
  'mastercard',
  'master card',
  'debit card',
  'credit card',
  'approval',
  'terminal',
  'merchant',
  'cashier',
  'operator',
  'counter',
  'bill no',
  'ref no',
  'reg no',
  'roc',
  'gst id',
  'table no',
  'pax',
  'qty',
  'quantity',
  'total item',
  'item count',
  'thank you',
  'terima kasih',
  'please come again',
  'void',
  'refund',
  'voucher',
  'member',
  'point',
  'points',
  'ewallet',
  'e-wallet',
  'duitnow',
  'touch n go',
  'tng',
  'paid',
  'payment',
  'date',
  'time',
  'tarikh',
  'masa',
  'order no',
  'cheque',
];

const double _maxPlausiblePrice = 100000;

/// Money at the end of a line, with an optional `RM` prefix and an optional
/// trailing tax code such as `SR` or `ZRL`.
final RegExp _trailingAmount = RegExp(
  r'(?:rm|myr)?\s*(\d{1,3}(?:,\d{3})+\.\d{2}|\d+[.,]\d{2})\s*(?:[a-z*#]{1,3})?[*#.]?$',
  caseSensitive: false,
);

/// Money anywhere in a line, used by the single item parser.
final RegExp _anyAmount = RegExp(
  r'(?:(rm|myr)\s*)?(\d{1,3}(?:,\d{3})+\.\d{2}|\d+[.,]\d{2})',
  caseSensitive: false,
);

final RegExp _isoDate = RegExp(r'(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})');
final RegExp _dayFirstDate = RegExp(r'(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})');
final RegExp _clockTime = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b');
final RegExp _anyDate = RegExp(r'\d{1,4}[/\-.]\d{1,2}[/\-.]\d{2,4}');
final RegExp _repeatedWhitespace = RegExp(r'\s+');
final RegExp _letter = RegExp(r'[A-Za-z]');

String _normaliseLine(String raw) {
  return raw.replaceAll(_repeatedWhitespace, ' ').trim();
}

bool _isNonItemLine(String line) {
  final lower = ' ${line.toLowerCase()} ';
  for (final keyword in nonItemKeywords) {
    if (_containsWholeWord(lower, keyword)) return true;
  }
  return false;
}

/// Whole word containment so `tax` does not match `taxi` and `tel` does not
/// match `telur`.
bool _containsWholeWord(String paddedLower, String keyword) {
  var index = paddedLower.indexOf(keyword);
  while (index >= 0) {
    final before = index > 0 ? paddedLower[index - 1] : ' ';
    final afterIndex = index + keyword.length;
    final after = afterIndex < paddedLower.length
        ? paddedLower[afterIndex]
        : ' ';
    if (!_isWordCharacter(before) && !_isWordCharacter(after)) return true;
    index = paddedLower.indexOf(keyword, index + 1);
  }
  return false;
}

bool _isWordCharacter(String character) {
  if (character.isEmpty) return false;
  final code = character.codeUnitAt(0);
  const zero = 0x30;
  const nine = 0x39;
  const lowerA = 0x61;
  const lowerZ = 0x7A;
  return (code >= zero && code <= nine) || (code >= lowerA && code <= lowerZ);
}

bool _isDateOrTimeLine(String line) {
  if (_anyDate.hasMatch(line)) return true;
  // A line that is only a clock time, such as "12:45".
  return _clockTime.hasMatch(line) && !_letter.hasMatch(line);
}

bool _isPlausibleName(String name) {
  if (name.trim().length < 2) return false;
  final letters = _letter.allMatches(name).length;
  return letters >= 2;
}

String _cleanItemName(String raw) {
  var name = raw.trim();

  // Leading bullets, item codes and quantity columns.
  name = name.replaceFirst(RegExp(r'^[#*\-•.]+\s*'), '');
  name = name.replaceFirst(RegExp(r'^\d{5,}\s+'), '');
  name = name.replaceFirst(
    RegExp(r'^\d{1,3}\s*[x*]\s*', caseSensitive: false),
    '',
  );
  name = name.replaceFirst(RegExp(r'^\d{1,2}\s+(?=[A-Za-z])'), '');

  // Trailing unit price markers such as "2 x 4.25" or "@ 4.25".
  name = name.replaceFirst(
    RegExp(
      r'\s*\d+(?:[.,]\d+)?\s*[@x*]\s*\d+[.,]\d{2}\s*$',
      caseSensitive: false,
    ),
    '',
  );
  name = name.replaceFirst(
    RegExp(r'\s*[@x*]\s*\d+(?:[.,]\d{1,2})?\s*$', caseSensitive: false),
    '',
  );
  name = name.replaceFirst(
    RegExp(r'\s*\d{1,3}\s*[x*]\s*$', caseSensitive: false),
    '',
  );

  name = name.replaceFirst(RegExp(r'[\s.:;,\-*#]+$'), '');
  return name.replaceAll(_repeatedWhitespace, ' ').trim();
}

int _expandYear(int year) {
  if (year >= 1000) return year;
  return year <= 79 ? 2000 + year : 1900 + year;
}

Duration? _timeOfDay(String line) {
  final match = _clockTime.firstMatch(line);
  if (match == null) return null;
  return Duration(
    hours: int.parse(match.group(1)!),
    minutes: int.parse(match.group(2)!),
  );
}

DateTime? _buildDate({
  required int year,
  required int month,
  required int day,
  Duration? time,
}) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  if (year < 2000) return null;

  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;

  final now = DateTime.now();
  // Reject a date the OCR clearly misread, for example a loyalty card expiry.
  if (date.isAfter(now.add(const Duration(days: 2)))) return null;

  return time == null ? date : date.add(time);
}

double? _bestSingleItemPrice(List<String> lines) {
  double? best;
  var bestScore = -1;

  for (final line in lines) {
    // "Original price", subtotals, discounts, vouchers, shipping and negative
    // amounts are never the price to pay.
    if (_isNotFinalPriceLine(line)) continue;

    final lower = ' ${line.toLowerCase()} ';
    final mentionsTotal =
        _containsWholeWord(lower, 'total') ||
        _containsWholeWord(lower, 'jumlah') ||
        _containsWholeWord(lower, 'price') ||
        _containsWholeWord(lower, 'harga');

    for (final match in _anyAmount.allMatches(line)) {
      final value = parseAmount(match.group(2)!);
      if (value == null || value <= 0 || value > _maxPlausiblePrice) continue;

      var score = 0;
      if (mentionsTotal) score += 100;
      if (match.group(1) != null) score += 50;

      if (score > bestScore || (score == bestScore && value > (best ?? 0))) {
        best = value;
        bestScore = score;
      }
    }
  }

  return best;
}

String _bestSingleItemName(List<String> lines) {
  String? best;
  var inspected = 0;

  for (final line in lines) {
    if (inspected >= 6) break;
    if (_isDateOrTimeLine(line) || _isNonItemLine(line) || _isNoiseLine(line)) {
      continue;
    }

    final withoutAmount = _anyAmount.hasMatch(line)
        ? _cleanItemName(line.replaceAll(_anyAmount, ' '))
        : _cleanItemName(line);
    if (!_isPlausibleName(withoutAmount)) continue;

    inspected++;
    final letters = _letter.allMatches(withoutAmount).length;
    if (best == null || letters > _letter.allMatches(best).length) {
      best = withoutAmount;
    }
  }

  return best ?? '';
}
