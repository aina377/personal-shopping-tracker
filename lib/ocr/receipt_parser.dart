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

  // Online order receipts (Shopee, Lazada) print a Variation column between
  // the product and the price. When the product name wraps onto two lines,
  // the row that carries the price only holds the variation ("Classic"), and
  // the product name sits on the line above it.
  final hasVariationColumn = normalised.any(_isVariationHeader);
  final hasQuantityColumn = normalised.any(_isQuantityHeader);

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

      // The rest of a product name that wrapped past the price row, such as
      // "20s)" after "Party Pack (12g x".
      if (items.isNotEmpty &&
          _hasOpenBracket(items.last.itemName) &&
          _isNameContinuation(candidate)) {
        items[items.length - 1] = _renamed(
          items.last,
          '${items.last.itemName} $candidate',
        );
        continue;
      }

      // The second line of a wrapped name that is still waiting for its price.
      final pending = pendingName;
      if (pending != null &&
          _hasOpenBracket(pending) &&
          _isNameContinuation(candidate)) {
        pendingName = '$pending $candidate';
        continue;
      }

      pendingName = _isPlausibleName(candidate) ? candidate : null;
      continue;
    }

    var price = parseAmount(match.group(1)!);
    if (price == null || price <= 0 || price > _maxPlausiblePrice) {
      pendingName = null;
      continue;
    }

    final columns = _readPriceColumns(
      line.substring(0, match.start),
      lineAmount: price,
      hasQuantityColumn: hasQuantityColumn,
    );
    var quantity = 1;
    if (columns.unitPrice != null && columns.quantity != null) {
      price = columns.unitPrice!;
      quantity = columns.quantity!;
    }

    var name = _cleanItemName(columns.name);
    final pending = pendingName;
    if (pending != null && _looksLikeWrappedProduct(pending)) {
      if (_closesBracket(name) && _hasOpenBracket(pending)) {
        // "...(12g x" above and "20s) Classic" on the price row. The row
        // number in front ("2 20s) Classic") belongs to the No. column.
        name = '$pending ${name.replaceFirst(_leadingRowNumber, '')}';
      } else if ((hasVariationColumn || _hasOpenBracket(pending)) &&
          _isShortFragment(name)) {
        // The price row only carries the variation; the product is above.
        name = pending;
      }
    }
    if (!_isPlausibleName(name)) {
      name = pendingName ?? '';
    }
    pendingName = null;

    if (!_isPlausibleName(name)) continue;

    items.add(
      ScannedItem(
        itemName: name,
        price: price,
        quantity: quantity,
        suggestedCategoryId: matchCategoryId(name),
      ),
    );
  }

  final purchaseDate = findPurchaseDateDetail(lines);
  return ReceiptScanResult(
    items: List<ScannedItem>.unmodifiable(items),
    purchaseDate: purchaseDate?.date,
    purchaseDateHasTime: purchaseDate?.hasTime ?? false,
    adjustments: List<ReceiptAdjustment>.unmodifiable(adjustments),
    totalPaid: totalPaid,
  );
}

/// The table header of an online order receipt with a Variation column.
bool _isVariationHeader(String line) {
  final lower = ' ${line.toLowerCase()} ';
  return const [
    'variation',
    'variations',
    'variasi',
  ].any((word) => _containsWholeWord(lower, word));
}

/// A receipt that prints a quantity column.
bool _isQuantityHeader(String line) {
  final lower = ' ${line.toLowerCase()} ';
  return const [
    'qty',
    'quantity',
    'kuantiti',
  ].any((word) => _containsWholeWord(lower, word));
}

final RegExp _unitPriceAndQuantity = RegExp(
  r'\s+(\d+[.,]\d{2})\s+(\d{1,3})\s*$',
);
final RegExp _unitPriceOnly = RegExp(r'\s+(\d+[.,]\d{2})\s*$');
final RegExp _quantityOnly = RegExp(r'\s+(\d{1,3})\s*$');

/// Splits the unit price and quantity columns off the text in front of the
/// line amount, so "Biscuit (390g) 12.00 1" becomes "Biscuit (390g)".
///
/// [unitPrice] and [quantity] are only returned when unit price x quantity
/// equals [lineAmount], which proves the columns were read correctly. A lone
/// trailing number is only taken as a quantity when the receipt has a
/// quantity column, so a name such as "Panadol 10" is left alone elsewhere.
({String name, double? unitPrice, int? quantity}) _readPriceColumns(
  String text, {
  required double lineAmount,
  required bool hasQuantityColumn,
}) {
  final both = _unitPriceAndQuantity.firstMatch(text);
  if (both != null) {
    final unit = parseAmount(both.group(1)!);
    final quantity = int.parse(both.group(2)!);
    final name = text.substring(0, both.start);
    if (unit != null &&
        unit > 0 &&
        quantity >= 1 &&
        (unit * quantity - lineAmount).abs() < 0.015) {
      return (name: name, unitPrice: unit, quantity: quantity);
    }
    return (name: name, unitPrice: null, quantity: null);
  }

  final unitOnly = _unitPriceOnly.firstMatch(text);
  if (unitOnly != null) {
    return (
      name: text.substring(0, unitOnly.start),
      unitPrice: null,
      quantity: null,
    );
  }

  if (hasQuantityColumn) {
    final quantityOnly = _quantityOnly.firstMatch(text);
    if (quantityOnly != null) {
      return (
        name: text.substring(0, quantityOnly.start),
        unitPrice: null,
        quantity: null,
      );
    }
  }

  return (name: text, unitPrice: null, quantity: null);
}

/// A No. column value in front of the rest of a wrapped name: "2 20s)".
final RegExp _leadingRowNumber = RegExp(r'^\d{1,3}\s+(?=[^\s(]*\))');

bool _hasOpenBracket(String text) =>
    '('.allMatches(text).length > ')'.allMatches(text).length;

/// True when [text] closes a bracket opened on an earlier line: "20s) Classic".
bool _closesBracket(String text) {
  final close = text.indexOf(')');
  if (close < 0) return false;
  final open = text.indexOf('(');
  return open < 0 || close < open;
}

int _wordCount(String text) =>
    text.split(' ').where((word) => word.isNotEmpty).length;

/// A short piece such as "20s)" that finishes a wrapped product name.
bool _isNameContinuation(String text) =>
    text.isNotEmpty &&
    text.length <= 30 &&
    _wordCount(text) <= 4 &&
    text.contains(')');

/// A variation such as "Classic" or "Dark Chocolate", too short to be the
/// product itself when a longer product line sits just above it.
bool _isShortFragment(String text) =>
    _wordCount(text) <= 3 && text.length <= 30;

/// The first line of a product name that wrapped: long, or with a bracket that
/// is still open. A lone variation word left over from the row above is not.
bool _looksLikeWrappedProduct(String text) =>
    _hasOpenBracket(text) || _wordCount(text) >= 4;

ScannedItem _renamed(ScannedItem item, String name) {
  return ScannedItem(
    itemName: name,
    price: item.price,
    quantity: item.quantity,
    suggestedCategoryId: matchCategoryId(name),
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
  final total = _checkoutTotal(normalised)?.amount;
  final price = total ?? _bestSingleItemPrice(normalised);
  final name = isSummary ? '' : _bestSingleItemName(normalised);

  final candidates = isSummary
      ? const <ScannedItem>[]
      : _itemCandidates(normalised);

  return ScannedItem(
    itemName: name,
    price: price,
    suggestedCategoryId: name.isEmpty ? null : matchCategoryId(name),
    alternatives: candidates.length >= 2 ? candidates : const <ScannedItem>[],
  );
}

/// UCD021: every item on an online checkout or order screenshot (Shopee,
/// Lazada, TikTok Shop), with its price and quantity, and the amount to pay.
///
/// A checkout usually needs two screenshots: one of the item list and one of
/// the payment details. Each screenshot is read on its own and the results are
/// joined with [CheckoutScanResult.merge], so it does not matter which one
/// holds which part.
///
/// An item is a line with a price and a quantity marker ("RM14.31 RM17.90
/// x1"). The first amount is the price paid; a struck-out original price
/// after it is ignored. The name is the longest text line above it since the
/// previous item, because the product title is longer than the small print on
/// the product photo. Add-ons such as "Allergy Care", instalment plans
/// ("RM10.30 x 3 mth"), coins, vouchers, shipping and subtotals are never
/// items.
CheckoutScanResult parseCheckoutLines(List<String> lines) {
  final normalised = lines
      .map(_normaliseLine)
      .where((line) => line.isNotEmpty && !_isAddressLine(line))
      .toList(growable: false);

  final items = <ScannedItem>[];
  final candidates = <String>[];

  for (final line in normalised) {
    final lower = ' ${line.toLowerCase()} ';
    final isNotItem =
        _checkoutNotItemWords.any((word) => _containsWholeWord(lower, word)) ||
        _negativeAmount.hasMatch(line);
    final amounts = _anyAmount.allMatches(line).toList();
    final quantity = _quantityMarker.firstMatch(line);

    if (!isNotItem && amounts.isNotEmpty && quantity != null) {
      final price = parseAmount(amounts.first.group(2)!);
      if (price != null && price > 0 && price <= _maxPlausiblePrice) {
        final inline = _cleanCheckoutName(
          line.substring(0, amounts.first.start),
        );
        var name = '';
        for (final candidate in [...candidates, inline]) {
          if (!_isPlausibleName(candidate)) continue;
          if (_letter.allMatches(candidate).length >
              _letter.allMatches(name).length) {
            name = candidate;
          }
        }
        items.add(
          ScannedItem(
            itemName: name,
            price: price,
            quantity: int.parse(quantity.group(1)!).clamp(1, 999),
            suggestedCategoryId: name.isEmpty ? null : matchCategoryId(name),
          ),
        );
      }
      candidates.clear();
      continue;
    }

    if (isNotItem || amounts.isNotEmpty || _isDateOrTimeLine(line)) {
      // Shipping, totals and add-ons separate one item from the next.
      candidates.clear();
      continue;
    }

    final candidate = _cleanCheckoutName(line);
    if (_isPlausibleName(candidate) && !_isCheckoutHeader(candidate)) {
      candidates.add(candidate);
    }
  }

  final total = _checkoutTotal(normalised);
  return CheckoutScanResult(
    items: List<ScannedItem>.unmodifiable(items),
    totalPayable: total?.amount,
    totalRank: total?.rank ?? 0,
  );
}

/// "x1", "x 2" or "×3" after a price. Not "x 3 mth", which is an instalment.
final RegExp _quantityMarker = RegExp(
  r'(?:^|\s)[x×]\s?(\d{1,3})(?![\d.,])(?!\s*(?:mth|months?|bulan))',
  caseSensitive: false,
);

/// Lines with these words are never a purchased item on a checkout.
const List<String> _checkoutNotItemWords = <String>[
  'allergy care',
  'insurance',
  'protection',
  'warranty',
  'instalment',
  'installment',
  'mth',
  'month',
  'months',
  'bulan',
  'coins',
  'coin',
  'paylater',
  'spaylater',
  'balance',
  'top up',
  'add card',
  'debit card',
  'credit card',
  'voucher',
  'vouchers',
  'discount',
  'subtotal',
  'sub total',
  'shipping',
  'delivery',
  'sst',
  'tax',
  'total',
  'saved',
  'payment',
  'locker',
  'lockers',
];

/// Text above a product that is not its name: the shop, notes, links.
bool _isCheckoutHeader(String line) {
  final lower = ' ${line.toLowerCase()} ';
  if (lower.startsWith(' mall ')) return true;
  return const [
    'official store',
    'flagship store',
    'learn more',
    'protect yourself',
    'message for seller',
    'shipping option',
    'view all',
    'checkout',
    'order summary',
    'select or enter code',
    'place order',
  ].any((word) => _containsWholeWord(lower, word));
}

/// A product name without the "..." of a cut-off title or a shop badge.
String _cleanCheckoutName(String raw) {
  var name = raw.trim();
  name = name.replaceFirst(
    RegExp(r'^.*?(official|flagship)\s+store\s*\|?\s*', caseSensitive: false),
    '',
  );
  name = name.replaceFirst(RegExp(r'(\.{2,}|…)\s*$'), '');
  return _cleanItemName(name);
}

const List<String> _addressWords = <String>[
  'jalan',
  'jln',
  'taman',
  'tmn',
  'lorong',
  'lrg',
  'kampung',
  'kpg',
  'persiaran',
  'bandar',
  'malaysia',
  'melaka',
  'malacca',
  'selangor',
  'johor',
  'perak',
  'kedah',
  'pahang',
  'penang',
  'pulau pinang',
  'sabah',
  'sarawak',
  'kelantan',
  'terengganu',
  'perlis',
  'negeri sembilan',
  'kuala lumpur',
  'putrajaya',
  'labuan',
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
  'order summary',
  'select',
  'collection point',
  'congrats',
  'saving',
  'activate',
  'expires',
  'free shipping',
  'included',
  'original price',
  'product',
  'payment method',
  'shipping',
  'tiktok shop',
  'items',
  'pay',
  'applicable',
  'subtotal',
  'sub total',
  'fee',
  'voucher',
  'vouchers',
  'discount',
  'deliver',
  'delivery',
];

/// Phrases that must never be read as the final price.
const List<String> _notFinalPriceWords = <String>[
  'original price',
  'subtotal',
  'sub total',
  'product discount',
  'voucher',
  'vouchers',
  'discount',
  'diskaun',
  'shipping',
  'delivery',
  'fee',
  'payment method',
  'saving',
  'saved',
  'save',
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
({int rank, double amount})? _checkoutTotal(List<String> lines) {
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
      if (!_negativeAmount.hasMatch(next) &&
          !_letter.hasMatch(
            next.replaceAll(RegExp(r'rm|myr', caseSensitive: false), ''),
          )) {
        matches = _anyAmount.allMatches(next).toList();
      }
    }
    if (matches.isEmpty) continue;

    final value = parseAmount(matches.last.group(2)!);
    if (value == null || value <= 0 || value > _maxPlausiblePrice) continue;
    best = value;
    bestRank = rank;
  }

  return best == null ? null : (rank: bestRank, amount: best);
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

/// The purchase date read from a receipt, and whether a time was printed
/// with it.
class ReceiptPurchaseDate {
  const ReceiptPurchaseDate({required this.date, required this.hasTime});

  /// Midnight of the purchase day when [hasTime] is false.
  final DateTime date;
  final bool hasTime;
}

/// Labels that mean "when the purchase was made or paid". A date with one of
/// these labels wins over any other date on the receipt.
const List<String> _purchaseDateLabels = <String>[
  'order paid date',
  'paid date',
  'date paid',
  'paid on',
  'paid at',
  'payment date',
  'payment time',
  'paid time',
  'purchase date',
  'purchase time',
  'order date',
  'order time',
  'order placed',
  'transaction date',
  'transaction time',
  'txn date',
  'trans date',
  'tarikh pembelian',
  'tarikh transaksi',
  'tarikh bayaran',
  'paid',
];

/// Labels for dates that are not the purchase: printing the receipt or
/// invoice, shipping, delivery, completion and expiry. Used only when no
/// purchase-labelled date exists, and only after an unlabelled date.
const List<String> _otherDateLabels = <String>[
  'receipt date',
  'invoice date',
  'print date',
  'printed',
  'issue date',
  'issued',
  'ship time',
  'ship date',
  'shipping time',
  'shipping date',
  'shipped',
  'completed time',
  'complete time',
  'completion',
  'completed',
  'delivery',
  'delivered',
  'expiry',
  'expiry date',
  'expires',
  'exp date',
  'valid until',
  'due date',
];

/// Reads the purchase date out of [lines]. Supports `dd/mm/yyyy`,
/// `dd-mm-yyyy`, `dd.mm.yyyy`, two digit years and `yyyy-mm-dd`.
///
/// A receipt can print several dates, for example "Receipt Date: 02/06/2026"
/// and "Order Paid Date: 28/05/2026". The dates are ranked by their label: a
/// purchase or payment label ("Order Paid Date", "Payment Date", "Order Time",
/// "Transaction Date", ...) wins; an unlabelled date comes next; a receipt,
/// invoice, print, shipping, completion, delivery or expiry date comes last.
/// Within one rank the first date wins, which is the old behaviour. The label
/// may be on the same line as the date or on the line just above it. A date
/// clearly in the future is rejected.
///
/// Returns null when no date was detected, and the caller then uses the
/// current date and time (SRS UCD007 alternative 2.2).
ReceiptPurchaseDate? findPurchaseDateDetail(List<String> lines) {
  final normalised = lines.map(_normaliseLine).toList(growable: false);

  ReceiptPurchaseDate? best;
  var bestRank = -1;

  for (var index = 0; index < normalised.length; index++) {
    final line = normalised[index];
    if (line.isEmpty) continue;

    final found = _dateOnLine(line);
    if (found == null) continue;

    var label = line;
    // "Order Paid Date" on one line and the date alone on the next. The line
    // above only counts as a label when it does not carry a date of its own.
    if (!_letter.hasMatch(line.replaceAll(_amPm, '')) &&
        index > 0 &&
        !_anyDate.hasMatch(normalised[index - 1])) {
      label = '${normalised[index - 1]} $line';
    }
    final rank = _dateLabelRank(label);
    if (rank > bestRank) {
      best = found;
      bestRank = rank;
      if (rank == 2) break;
    }
  }

  return best;
}

/// The purchase date only, kept for existing callers. See
/// [findPurchaseDateDetail].
DateTime? findPurchaseDate(List<String> lines) =>
    findPurchaseDateDetail(lines)?.date;

/// 2 for a purchase or payment label, 0 for a receipt, shipping, delivery or
/// expiry label, 1 otherwise.
int _dateLabelRank(String line) {
  final lower = ' ${line.toLowerCase()} ';
  bool has(List<String> words) =>
      words.any((word) => _containsWholeWord(lower, word));
  if (has(_purchaseDateLabels)) return 2;
  if (has(_otherDateLabels)) return 0;
  return 1;
}

ReceiptPurchaseDate? _dateOnLine(String line) {
  final time = _timeOfDay(line);

  final isoMatch = _isoDate.firstMatch(line);
  if (isoMatch != null) {
    final date = _buildDate(
      year: int.parse(isoMatch.group(1)!),
      month: int.parse(isoMatch.group(2)!),
      day: int.parse(isoMatch.group(3)!),
      time: time,
    );
    if (date != null) {
      return ReceiptPurchaseDate(date: date, hasTime: time != null);
    }
  }

  final localMatch = _dayFirstDate.firstMatch(line);
  if (localMatch != null) {
    final date = _buildDate(
      year: _expandYear(int.parse(localMatch.group(3)!)),
      month: int.parse(localMatch.group(2)!),
      day: int.parse(localMatch.group(1)!),
      time: time,
    );
    if (date != null) {
      return ReceiptPurchaseDate(date: date, hasTime: time != null);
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

/// "AM" or "PM" after a clock time, for example "2:32 PM".
final RegExp _amPm = RegExp(r'\b[ap]\.?\s?m\b\.?', caseSensitive: false);

Duration? _timeOfDay(String line) {
  final match = _clockTime.firstMatch(line);
  if (match == null) return null;
  var hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);

  // A 12-hour time: "2:32 PM" is 14:32 and "12:05 AM" is 00:05.
  final suffix = RegExp(
    r'^\s*([ap])\.?\s?m\b',
    caseSensitive: false,
  ).firstMatch(line.substring(match.end));
  if (suffix != null && hours <= 12) {
    final isPm = suffix.group(1)!.toLowerCase() == 'p';
    if (isPm && hours < 12) hours += 12;
    if (!isPm && hours == 12) hours = 0;
  }

  return Duration(hours: hours, minutes: minutes);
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
