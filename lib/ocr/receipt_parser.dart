/// Pure receipt text parsing for UCD007 (Scan Receipt) and UCD021.
///
/// Everything in this file works on plain `List<String>` lines, so it has no
/// Flutter and no ML Kit import and can be unit tested on the Dart VM. The
/// device specific part lives in `mlkit_ocr_service.dart`.
library;

import 'category_keywords.dart';
import 'ocr_service.dart';
import 'reference_number.dart';

/// Turns the recognised receipt [lines] into reviewable items plus the receipt
/// date, when one could be detected.
///
/// Nothing is saved from here: the caller shows the result in the review list
/// first (SRS UCD007 step 3).
ReceiptScanResult parseReceiptLines(List<String> lines) {
  final normalised = _joinSplitTotals(
    lines
        .map(_normaliseLine)
        .map(_repairLostRinggit)
        .map(_tidyReceiptRow)
        .map(_completeWholeRinggit)
        .map(_repairSummaryLabel)
        .where((line) => line.isNotEmpty)
        .toList(growable: false),
  );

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
  // Tax and rounding rows, which only sometimes change what is paid.
  final possible = <ReceiptAdjustment>[];
  double? totalPaid;
  var totalRank = 0;
  double? printedSubtotal;

  // Prices whose item name the scanner could not read, with their place in the
  // list.
  final unnamed = <({int at, double price})>[];
  // Rows whose price lost its decimal point ("Frappe 1590" for 15.90). They
  // are only believed when they make the receipt add up to its total.
  final lostDecimal = <({int at, String name, double price})>[];
  // Rows with a unit price and a line amount that do not multiply exactly
  // ("17.90 53.20" for 3 x 17.90 = 53.70): the quantity column was lost and a
  // digit misread. Only believed when they make the items equal the printed
  // subtotal.
  final unitRows = <({int at, double unit, double line})>[];
  // A line that looks like an item name but whose price was not read, right
  // above a row that has a name of its own ("Frame P28 FR" over "R Lens 25.00").
  // Only believed when the total leaves exactly its price unaccounted for.
  final orphans = <({int at, String name})>[];
  // Purchases are always printed above the totals. Everything below them
  // (payment, wallet, tax summary, member details) is never an item.
  var reachedTotals = false;
  var nameContinuesBelow = false;
  // A quantity the scanner read on a line of its own ("3 *") between an item
  // name and its prices.
  int? pendingQuantity;
  // The lines of a product name above a "RM17.80 Qty: 1" row, from the shop
  // line ("BIGbox ASIA >") down.
  final nameBlock = <String>[];

  for (final line in normalised) {
    final continuesName = nameContinuesBelow;
    nameContinuesBelow = false;
    final lonelyQuantity = pendingQuantity;
    pendingQuantity = null;

    if (_isDateOrTimeLine(line)) {
      pendingName = null;
      continue;
    }

    // The prescription table of a spectacle order ("Distance -2.00 -2.25").
    if (_prescriptionRow.hasMatch(line)) {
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

    // A "Subtotal" column header comes before any item, so it does not count.
    // A subtotal with an amount ends the items even when none could be read.
    if (_totalsRow.hasMatch(line) &&
        (items.isNotEmpty ||
            (_endOfItemsRow.hasMatch(line) &&
                _trailingAmount.hasMatch(line)))) {
      reachedTotals = true;
    }

    printedSubtotal ??= _readSubtotal(line);

    final total = _readTotal(line);
    if (total != null) {
      if (total.rank >= totalRank) {
        totalRank = total.rank;
        totalPaid = total.amount;
      }
      pendingName = null;
      continue;
    }

    final charge = _readCharge(line);
    if (charge != null) {
      (charge.certain ? adjustments : possible).addAll(charge.lines);
      pendingName = null;
      continue;
    }

    if (_paymentRow.hasMatch(line)) {
      // What was paid by wallet or card is the total when no total row could
      // be read. Cash is left out: it is what was handed over, not the bill.
      final paid = _trailingAmount.firstMatch(line);
      final amount = paid == null ? null : parseAmount(paid.group(1)!);
      if (totalPaid == null &&
          amount != null &&
          amount > 0 &&
          amount <= _maxPlausiblePrice) {
        totalPaid = amount;
      }
      pendingName = null;
      continue;
    }

    // "RM17.80 Qty: 1" under the product name of an online order screenshot:
    // the price and the quantity share a row, the name is the lines above.
    final priceThenQuantity = reachedTotals
        ? null
        : _priceThenQuantity.firstMatch(line);
    if (priceThenQuantity != null) {
      // The name lines kept since the shop line, or the name that was being
      // joined when it wrapped inside a bracket: the longer one is the whole.
      final joined = nameBlock.join(' ');
      final waiting = pendingName ?? '';
      final name = _cleanItemName(
        joined.length >= waiting.length ? joined : waiting,
      );
      final unit = parseAmount(priceThenQuantity.group(1)!);
      pendingName = null;
      nameBlock.clear();
      if (_isPlausibleName(name) &&
          unit != null &&
          unit > 0 &&
          unit <= _maxPlausiblePrice) {
        items.add(
          ScannedItem(
            itemName: name,
            price: unit,
            quantity: int.parse(priceThenQuantity.group(2)!),
            suggestedCategoryId: matchCategoryId(name),
          ),
        );
      }
      continue;
    }

    if (reachedTotals || _isNonItemLine(line)) {
      pendingName = null;
      continue;
    }

    final match = _trailingAmount.firstMatch(line);
    if (match == null) {
      final lost = _lostDecimalRow.firstMatch(line);
      if (lost != null) {
        final name = _cleanItemName(lost.group(1)!);
        if (_isTableLabel(name) &&
            _editDistance(
                  name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), ''),
                  'subtotal',
                ) <=
                2) {
          // "Sublotal 1590": the subtotal row, so the items are over.
          reachedTotals = true;
          pendingName = null;
          continue;
        }
        if (_isPlausibleName(name) &&
            !_isTableLabel(name) &&
            !_taxRow.hasMatch(name) &&
            !_feeRow.hasMatch(name) &&
            !_roundingRow.hasMatch(name)) {
          lostDecimal.add((
            at: items.length,
            name: name,
            price: int.parse(lost.group(2)!) / 100,
          ));
          pendingName = null;
          continue;
        }
      }
      // "14.63 4389": the unit price, then the line amount with its decimal
      // point lost, under a product name that wrapped.
      final unitAndLost = _unitAndLostAmount.firstMatch(line);
      if (unitAndLost != null && pendingName != null) {
        final unit = parseAmount(unitAndLost.group(1)!);
        final lineAmount = int.parse(unitAndLost.group(2)!) / 100;
        final name = _cleanItemName(pendingName);
        if (unit != null &&
            unit > 0 &&
            _isPlausibleName(name) &&
            _wholeMultiple(unit, lineAmount) != null) {
          unitRows.add((at: items.length, unit: unit, line: lineAmount));
          items.add(
            ScannedItem(
              itemName: name,
              price: lineAmount,
              suggestedCategoryId: matchCategoryId(name),
            ),
          );
          pendingName = null;
          continue;
        }
      }
      final quantityLine =
          _quantityAlone.firstMatch(line) ?? _multiplierAlone.firstMatch(line);
      if (quantityLine != null && pendingName != null) {
        pendingQuantity = int.parse(quantityLine.group(1)!);
        continue;
      }
      final candidate = _cleanItemName(line);

      if (continuesName && _isPlausibleName(candidate)) {
        items[items.length - 1] = _renamed(
          items.last,
          '${items.last.itemName} $candidate',
        );
        continue;
      }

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

      // A badge printed between the name and the price ("Free Returns") is not
      // a name, and does not replace the name above it.
      if (_productBadge.hasMatch(candidate) ||
          _productBadge.hasMatch(line.trim())) {
        continue;
      }
      if (line.trimRight().endsWith('>')) {
        nameBlock.clear(); // The shop line: the product starts below it.
      } else if (candidate.length > 5 &&
          !RegExp(r'not specified', caseSensitive: false).hasMatch(candidate)) {
        nameBlock.add(candidate);
      }

      pendingName = _isPlausibleName(candidate) ? candidate : null;
      continue;
    }

    var price = parseAmount(match.group(1)!);
    if (price == null || price <= 0 || price > _maxPlausiblePrice) {
      pendingName = null;
      continue;
    }

    var beforeAmount = line.substring(0, match.start);
    // "x3" under the product name, then "RM20.90 RM17.90" (the old price and
    // the price paid): the name is the line above, the last price is for one.
    if (lonelyQuantity != null &&
        pendingName != null &&
        _hasStruckPrice(beforeAmount) &&
        _isPlausibleName(_cleanItemName(pendingName))) {
      final name = _cleanItemName(pendingName);
      pendingName = null;
      items.add(
        ScannedItem(
          itemName: name,
          price: price,
          quantity: lonelyQuantity,
          suggestedCategoryId: matchCategoryId(name),
        ),
      );
      continue;
    }
    if (lonelyQuantity != null && _onlyAmounts.hasMatch(beforeAmount)) {
      beforeAmount = '$lonelyQuantity x $beforeAmount';
    }
    final columns = _readPriceColumns(
      beforeAmount,
      lineAmount: price,
      hasQuantityColumn: hasQuantityColumn,
    );
    var quantity = 1;
    if (columns.unitPrice != null && columns.quantity != null) {
      price = columns.unitPrice!;
      quantity = columns.quantity!;
    } else {
      final unitBefore = _amountAtEnd.firstMatch(beforeAmount);
      final unit = unitBefore == null
          ? null
          : parseAmount(unitBefore.group(1)!);
      if (unit != null &&
          unit > 0 &&
          _wholeMultiple(unit, price, 0.06) != null) {
        unitRows.add((at: items.length, unit: unit, line: price));
      }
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
    // A row that only has an old price and the price paid has no name of its
    // own, and the line above is not its name (it is a heading or a picture
    // caption), so it is only kept when the total proves it.
    final priceOnly = _hasStruckPrice(beforeAmount);
    final orphan =
        pending != null &&
            _isPlausibleName(name) &&
            !name.contains(_cleanItemName(pending))
        ? _cleanItemName(pending)
        : null;
    if (!_isPlausibleName(name)) {
      name = priceOnly ? '' : (pendingName ?? '');
    }
    pendingName = null;

    if (!_isPlausibleName(name)) {
      if ((items.isNotEmpty && match.start == 0) || priceOnly) {
        unnamed.add((at: items.length, price: price));
      }
      continue;
    }

    if (_isUnreadTotals(name, price, items)) {
      reachedTotals = true;
      continue;
    }

    // A shop line of an app screenshot ("Watsons Malaysia >") is not an item.
    if (orphan != null && _isPlausibleName(orphan) && !orphan.contains('>')) {
      orphans.add((at: items.length, name: orphan));
    }
    items.add(
      ScannedItem(
        itemName: name,
        price: price,
        quantity: quantity,
        suggestedCategoryId: matchCategoryId(name),
      ),
    );
    // An online order receipt centres the price on a two line product name,
    // so a price row without a name of its own has the rest of it below.
    nameContinuesBelow =
        hasVariationColumn && !_isPlausibleName(_cleanItemName(columns.name));
  }

  _restoreQuantities(items, unitRows, printedSubtotal);
  _restoreUnnamedItems(items, unnamed, adjustments, totalPaid);
  _restoreLostDecimals(items, lostDecimal, adjustments, possible, totalPaid);

  final settled = _settleAdjustments(items, adjustments, possible, totalPaid);
  _restoreOrphan(items, orphans, settled, printedSubtotal, totalPaid);
  final unread = _unreadDifference(items, settled, printedSubtotal, totalPaid);

  final purchaseDate = findPurchaseDateDetail(lines);
  final references = findReferenceNumbers(lines);
  return ReceiptScanResult(
    items: List<ScannedItem>.unmodifiable(items),
    purchaseDate: purchaseDate?.date,
    purchaseDateHasTime: purchaseDate?.hasTime ?? false,
    adjustments: List<ReceiptAdjustment>.unmodifiable([...settled, ?unread]),
    totalPaid: totalPaid,
    referenceNumber: references.isEmpty ? null : references.first,
    otherReferences: references.skip(1).toList(growable: false),
  );
}

/// Joins what several pictures of ONE document read. Screenshots of a long
/// order overlap: the same item, shipping fee or discount can be on two of
/// them, and it must be counted once. Only a row that an earlier picture
/// already read is dropped; two equal rows inside one picture stay.
ReceiptScanResult mergeReceiptScans(List<ReceiptScanResult> results) {
  DateTime? date;
  var hasTime = false;
  for (final result in results) {
    if (result.purchaseDate != null) {
      date = result.purchaseDate;
      hasTime = result.purchaseDateHasTime;
      break;
    }
  }
  // The total is printed at the bottom, so the last picture that has one wins.
  double? total;
  for (final result in results) {
    total = result.totalPaid ?? total;
  }

  String key(String name) =>
      name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  bool sameItem(ScannedItem a, ScannedItem b) {
    if (a.price != b.price || a.quantity != b.quantity) return false;
    final x = key(a.itemName);
    final y = key(b.itemName);
    if (x.isEmpty || y.isEmpty) return x == y;
    final length = x.length < y.length ? x.length : y.length;
    final prefix = length < 10 ? length : 10;
    return x.substring(0, prefix) == y.substring(0, prefix);
  }

  final items = <ScannedItem>[];
  final adjustments = <ReceiptAdjustment>[];
  for (final result in results) {
    final before = items.length;
    final earlierAdjustments = adjustments.length;
    for (final item in result.items) {
      final seen = items.take(before).any((other) => sameItem(other, item));
      if (!seen) items.add(item);
    }
    for (final adjustment in result.adjustments) {
      final seen = adjustments
          .take(earlierAdjustments)
          .any(
            (other) =>
                other.kind == adjustment.kind &&
                other.amount == adjustment.amount,
          );
      if (!seen) adjustments.add(adjustment);
    }
  }

  final references = mergeReferences([
    for (final result in results) ...[
      ?result.referenceNumber,
      ...result.otherReferences,
    ],
  ], const <String>[]);
  return ReceiptScanResult(
    items: items,
    purchaseDate: date,
    purchaseDateHasTime: hasTime,
    adjustments: adjustments,
    totalPaid: total,
    referenceNumber: references.isEmpty ? null : references.first,
    otherReferences: references.skip(1).toList(growable: false),
  );
}

/// Gives a price to the one item name whose price was not read, when what the
/// receipt says was bought (its subtotal, or its total when it has no charges)
/// is exactly that much more than the items that were read.
void _restoreOrphan(
  List<ScannedItem> items,
  List<({int at, String name})> orphans,
  List<ReceiptAdjustment> settled,
  double? printedSubtotal,
  double? totalPaid,
) {
  if (orphans.length != 1 || items.isEmpty) return;
  final orphan = orphans.single;
  final bought = printedSubtotal ?? (settled.isEmpty ? totalPaid : null);
  if (bought == null) return;
  var sum = 0.0;
  for (final item in items) {
    sum += (item.price ?? 0) * item.quantity;
  }
  final gap = double.parse((bought - sum).toStringAsFixed(2));
  if (gap < 0.5 || gap > _maxPlausiblePrice || orphan.at > items.length) return;
  items.insert(
    orphan.at,
    ScannedItem(
      itemName: orphan.name,
      price: gap,
      suggestedCategoryId: matchCategoryId(orphan.name),
    ),
  );
}

/// "14.63 4389": a unit price and a line amount without its decimal point.
final RegExp _unitAndLostAmount = RegExp(r'^(\d+[.,]\d{2})\s+(\d{3,6})$');

/// The last amount of a row's text in front of the line amount.
final RegExp _amountAtEnd = RegExp(
  r'(?:rm\s?)?(\d+[.,]\d{2})\s*$',
  caseSensitive: false,
);

/// How many times [unit] goes into [line] (at least 2), when it does within
/// [tolerance] of the line amount; otherwise null.
int? _wholeMultiple(double unit, double line, [double tolerance = 0]) {
  final count = (line / unit).round();
  if (count < 2 || count > 99) return null;
  return (unit * count - line).abs() <= line * tolerance + 0.015 ? count : null;
}

/// Sets the quantity (and the unit price) on the rows whose quantity column
/// was lost, but only when that makes the items add up to the printed
/// subtotal exactly.
void _restoreQuantities(
  List<ScannedItem> items,
  List<({int at, double unit, double line})> rows,
  double? printedSubtotal,
) {
  if (rows.isEmpty) return;
  // A unit price that goes into the line amount exactly changes nothing in the
  // total, it only shows the quantity.
  final loose = <({int at, double unit, double line})>[];
  for (final row in rows) {
    final count = _wholeMultiple(row.unit, row.line);
    if (count != null && row.at < items.length) {
      final old = items[row.at];
      items[row.at] = ScannedItem(
        itemName: old.itemName,
        price: row.unit,
        quantity: count,
        suggestedCategoryId: old.suggestedCategoryId,
      );
    } else {
      loose.add(row);
    }
  }
  rows = loose;
  if (rows.isEmpty || printedSubtotal == null || rows.length > 8) return;
  double sumOf(List<ScannedItem> list) {
    var sum = 0.0;
    for (final item in list) {
      sum += (item.price ?? 0) * item.quantity;
    }
    return sum;
  }

  if ((sumOf(items) - printedSubtotal).abs() < 0.005) return;

  for (var size = 1; size <= rows.length; size++) {
    for (var mask = 1; mask < (1 << rows.length); mask++) {
      if (_bitCount(mask) != size) continue;
      final tentative = List<ScannedItem>.of(items);
      var valid = true;
      for (var i = 0; i < rows.length && valid; i++) {
        if (mask & (1 << i) == 0) continue;
        final row = rows[i];
        final count = _wholeMultiple(row.unit, row.line, 0.06);
        if (count == null || row.at >= tentative.length) {
          valid = false;
          break;
        }
        final old = tentative[row.at];
        tentative[row.at] = ScannedItem(
          itemName: old.itemName,
          price: row.unit,
          quantity: count,
          suggestedCategoryId: old.suggestedCategoryId,
        );
      }
      if (valid && (sumOf(tentative) - printedSubtotal).abs() < 0.005) {
        items
          ..clear()
          ..addAll(tentative);
        return;
      }
    }
  }
}

/// Adds back the prices whose names could not be read, with an empty name for
/// the student to type. Done only when they make the items add up to the total
/// exactly, which proves they are purchases and not stray numbers.
void _restoreUnnamedItems(
  List<ScannedItem> items,
  List<({int at, double price})> unnamed,
  List<ReceiptAdjustment> adjustments,
  double? totalPaid,
) {
  if (unnamed.isEmpty || totalPaid == null) return;
  var sum = 0.0;
  for (final item in items) {
    sum += (item.price ?? 0) * item.quantity;
  }
  for (final adjustment in adjustments) {
    sum += adjustment.amount;
  }
  for (final missing in unnamed) {
    sum += missing.price;
  }
  if ((sum - totalPaid).abs() >= 0.005) return;

  // From the end, so the earlier places stay correct.
  for (final missing in unnamed.reversed) {
    items.insert(missing.at, ScannedItem(itemName: '', price: missing.price));
  }
}

/// A row of an optician's prescription table, which has amounts that are not
/// money.
final RegExp _prescriptionRow = RegExp(
  r'^(?:distanc\w*|reading|near|sph|cyl|axis|prism\s*\d?|pd)\b',
  caseSensitive: false,
);

/// "1 Double Choc Chip Frappe 1590": an item row whose price lost its decimal
/// point. The name has letters, the last number has three or four digits.
final RegExp _lostDecimalRow = RegExp(
  r'^(?:\d{1,2}\s+)?(?:\d{5,}\s*-\s*)?([A-Za-z&][^\d]*?[A-Za-z\)])\s+(\d{3,4})$',
);

/// Puts back the rows whose price lost its decimal point, but only when the
/// receipt then adds up to its printed total exactly. Otherwise they could be
/// any number printed next to a word (a table number, a postcode).
void _restoreLostDecimals(
  List<ScannedItem> items,
  List<({int at, String name, double price})> lost,
  List<ReceiptAdjustment> certain,
  List<ReceiptAdjustment> possible,
  double? totalPaid,
) {
  if (lost.isEmpty || totalPaid == null || lost.length > 8) return;

  // The smallest group of rows that makes the receipt add up. Rows that are
  // not purchases (a table number beside a word) are left out that way.
  for (var size = 1; size <= lost.length; size++) {
    for (var mask = 1; mask < (1 << lost.length); mask++) {
      if (_bitCount(mask) != size) continue;
      final chosen = [
        for (var i = 0; i < lost.length; i++)
          if (mask & (1 << i) != 0) lost[i],
      ];
      final tentative = List<ScannedItem>.of(items);
      for (final row in chosen.reversed) {
        tentative.insert(
          row.at,
          ScannedItem(
            itemName: row.name,
            price: row.price,
            suggestedCategoryId: matchCategoryId(row.name),
          ),
        );
      }
      final settled = _settleAdjustments(
        tentative,
        certain,
        possible,
        totalPaid,
      );
      var sum = 0.0;
      for (final item in tentative) {
        sum += (item.price ?? 0) * item.quantity;
      }
      for (final adjustment in settled) {
        sum += adjustment.amount;
      }
      if ((sum - totalPaid).abs() < 0.005) {
        items
          ..clear()
          ..addAll(tentative);
        return;
      }
    }
  }
}

int _bitCount(int value) {
  var count = 0;
  for (var rest = value; rest != 0; rest &= rest - 1) {
    count++;
  }
  return count;
}

/// "RM17.80 Qty: 1": a price and the quantity bought on one row.
final RegExp _priceThenQuantity = RegExp(
  r'^(?:rm\s?)?(\d+[.,]\d{2})\s+(?:qty|quantity|kuantiti)\s*[:.]?\s*(\d{1,3})\s*$',
  caseSensitive: false,
);

/// Labels a shop app prints under a product name.
final RegExp _productBadge = RegExp(
  r'^(?:(?:\d+\s*days\s+)?free returns?|100%\s*authentic|change of mind|'
  r'return/refund|try before you decide)(?:\s+(?:(?:\d+\s*days\s+)?'
  r'free returns?|100%\s*authentic|change of mind|'
  r'try before you decide))*$',
  caseSensitive: false,
);

/// A row that starts with a totals label, after any item count. A product such
/// as "Colgate Total" does not start with one.
final RegExp _totalsRow = RegExp(
  r'^(?:\d{1,3}\s+)?(?:merchandise\s+)?'
  r'(?:sub[\s-]?total|(?:net\s*|grand\s*)?total|jumlah)\b',
  caseSensitive: false,
);

/// A totals row that is only ever printed below the items.
final RegExp _endOfItemsRow = RegExp(
  r'^(?:\d{1,3}\s+)?(?:sub[\s-]?total|net[\s-]*total)\b',
  caseSensitive: false,
);

/// "RM" misread as "RH", "RN" or "RA" in front of an amount.
final RegExp _misreadRinggit = RegExp(
  r'\bR[HNA]\b(?=\s*-?\.?\d)',
  caseSensitive: false,
);
final RegExp _textBesideAmount = RegExp(
  r'^(.*\b[Rr][Mm]\s?\d+\.\d{2})(?:\s+[A-Z]{3,}){1,2}$',
);
final RegExp _centsOnly = RegExp(r'(\s|RM)\.(\d{2})$', caseSensitive: false);
final RegExp _minusWithoutDot = RegExp(r'(?<!\d)-\s?(\d{1,4})\s(\d{2})$');

/// "Subtotal 18 92": the decimal point of a summary amount read as a space.
final RegExp _spacedSummaryAmount = RegExp(
  r'^(.*\b(?:sub[\s-]?total|total)\b.*?)\s(\d{1,5})\s(\d{2})$',
  caseSensitive: false,
);

/// "SST (6%) I14" for 1.14 and "SERVICE CHARGE (2%) 038" for 0.38: a tax or
/// service charge row whose amount lost its decimal point. They only count
/// when the total proves them, like any tax row.
final RegExp _chargeWithoutDot = RegExp(
  r'^(.*\b(?:sst|gst|tax|cukai|service\s*(?:charge|chg)|svc\s*(?:charge|chg)|'
  r'round\s?ing)\b.*?)\s([0-9Il|])(\d{2})$',
  caseSensitive: false,
);

String _digitLike(String char) => 'Il|'.contains(char) ? '1' : char;

final RegExp _minusAfter = RegExp(r'(?<![\d.])(\d+\.\d{2})\s?-$');

/// Repairs the ways an amount at the end of a row is commonly misread, such as
/// "-25 56" for "-25.56", or words from behind the receipt joined to the row.
String _tidyReceiptRow(String line) {
  return line
      .replaceFirstMapped(
        _spacedSummaryAmount,
        (m) => '${m[1]} ${m[2]}.${m[3]}',
      )
      .replaceFirstMapped(
        _chargeWithoutDot,
        (m) => '${m[1]} ${_digitLike(m[2]!)}.${m[3]}',
      )
      .replaceAll(_misreadRinggit, 'RM')
      .replaceFirstMapped(_textBesideAmount, (m) => m[1]!)
      .replaceFirstMapped(_centsOnly, (m) => '${m[1]} 0.${m[2]}')
      .replaceFirstMapped(_minusWithoutDot, (m) => '-${m[1]}.${m[2]}')
      .replaceFirstMapped(_minusAfter, (m) => '-${m[1]}');
}

final RegExp _notACharge = RegExp(
  r'\b(change|baki|cash|tunai|points?|balance|total|subtotal|jumlah)\b',
  caseSensitive: false,
);
final RegExp _minusAmount = RegExp(
  r'(?<!\d)[-−–]\s?(?:(?:rm|myr)\s?)?\d+[.,]\d{2}$',
  caseSensitive: false,
);
final RegExp _subsidyRow = RegExp(
  r'\bbudi\s?(?:95|madani)\b|\bsubsid[iy]\b',
  caseSensitive: false,
);
final RegExp _feeRow = RegExp(
  r'\b(?:service|svc)\s*(?:charge|chg)\b'
  r'|\b(?:platform|handling|processing|packaging|booking|admin)\s+'
  r'(?:fee|charge)\b',
  caseSensitive: false,
);
final RegExp _roundingRow = RegExp(r'\bround\s?ing\b', caseSensitive: false);
final RegExp _taxRow = RegExp(
  r'\b(?:sst|gst|tax|cukai)\b',
  caseSensitive: false,
);

/// Reads any other row that takes money off or adds to the bill, such as a fuel
/// subsidy or a service charge. None of these is ever a purchased item.
///
/// [certain] is false for tax and rounding: tax is often already inside the
/// prices, and rounding can go either way, so they count only when the total
/// needs them.
({List<ReceiptAdjustment> lines, bool certain})? _readCharge(String line) {
  if (_notACharge.hasMatch(line)) return null;
  final match = _trailingAmount.firstMatch(line);
  if (match == null) return null;
  final value = parseAmount(match.group(1)!);
  if (value == null || value <= 0 || value > _maxPlausiblePrice) return null;

  final label = _cleanItemName(
    line
        .substring(0, match.start)
        .replaceFirst(RegExp(r'[\s\-−–]+$'), '')
        .replaceFirst(RegExp(r'\s*\b(rm|myr)$', caseSensitive: false), ''),
  );
  ReceiptAdjustment signed(double amount) => ReceiptAdjustment(
    kind: ReceiptAdjustmentKind.other,
    label: _roundingRow.hasMatch(line) ? 'Rounding' : label,
    amount: amount,
  );

  if (_subsidyRow.hasMatch(line) || _minusAmount.hasMatch(line)) {
    return (lines: [signed(-value)], certain: true);
  }
  if (_feeRow.hasMatch(line)) return (lines: [signed(value)], certain: true);
  if (_roundingRow.hasMatch(line)) {
    return (lines: [signed(value), signed(-value)], certain: false);
  }
  if (_taxRow.hasMatch(line)) return (lines: [signed(value)], certain: false);
  return null;
}

/// Chooses the rows that turn the item prices into the Total Paid exactly: the
/// certain ones, plus as few tax or rounding rows as needed. A certain row is
/// left out only when the receipt printed the same amount twice. Without a
/// total, or when nothing adds up, the certain rows are kept as read.
List<ReceiptAdjustment> _settleAdjustments(
  List<ScannedItem> items,
  List<ReceiptAdjustment> certain,
  List<ReceiptAdjustment> possible,
  double? totalPaid,
) {
  final all = [...certain, ...possible];
  if (totalPaid == null || all.length > 12) return certain;

  int cents(double amount) => (amount * 100).round();
  var needed = cents(totalPaid);
  for (final item in items) {
    needed -= cents((item.price ?? 0) * item.quantity);
  }

  List<ReceiptAdjustment>? best;
  var bestCost = 1 << 30;
  for (var mask = 0; mask < (1 << all.length); mask++) {
    bool used(int index) => mask & (1 << index) != 0;
    var sum = 0;
    var cost = 0;
    var allowed = true;
    for (var index = 0; index < all.length; index++) {
      if (used(index)) {
        sum += cents(all[index].amount);
        if (index >= certain.length) cost++;
      } else if (index < certain.length) {
        cost += 100;
        allowed =
            allowed &&
            Iterable<int>.generate(certain.length).any(
              (other) =>
                  other != index &&
                  used(other) &&
                  cents(certain[other].amount) == cents(certain[index].amount),
            );
      }
    }
    if (allowed && sum == needed && cost < bestCost) {
      bestCost = cost;
      best = [
        for (var index = 0; index < all.length; index++)
          if (used(index)) all[index],
      ];
    }
  }
  return best ?? certain;
}

final RegExp _subtotalRow = RegExp(
  r'^(?:\d{1,3}\s+)?(?:merchandise\s+)?sub[\s-]?total\b',
  caseSensitive: false,
);

double? _readSubtotal(String line) {
  if (!_subtotalRow.hasMatch(line)) return null;
  final match = _trailingAmount.firstMatch(line);
  return match == null ? null : parseAmount(match.group(1)!);
}

/// What the receipt took off or added between the items and the Total Paid
/// when the row saying so could not be read.
///
/// It is only trusted when it is a few sen of rounding, or when the printed
/// subtotal proves the items were read correctly. Otherwise an item may be
/// missing, and the student is warned about the difference instead.
ReceiptAdjustment? _unreadDifference(
  List<ScannedItem> items,
  List<ReceiptAdjustment> adjustments,
  double? subtotal,
  double? totalPaid,
) {
  if (totalPaid == null || items.isEmpty) return null;

  int cents(double amount) => (amount * 100).round();
  var itemCents = 0;
  for (final item in items) {
    itemCents += cents((item.price ?? 0) * item.quantity);
  }
  var counted = itemCents;
  for (final adjustment in adjustments) {
    counted += cents(adjustment.amount);
  }
  final gap = cents(totalPaid) - counted;
  if (gap == 0) return null;

  final isRounding = gap.abs() <= 5;
  if (!isRounding) {
    if (subtotal == null) return null;
    final printed = cents(subtotal);
    if (printed != itemCents && printed != counted) return null;
    // A larger gap is more likely a misread total than a deduction.
    if (gap.abs() * 2 > printed) return null;
  }
  return ReceiptAdjustment(
    kind: ReceiptAdjustmentKind.other,
    label: isRounding ? 'Rounding' : 'Other discounts or charges',
    amount: gap / 100,
  );
}

/// How the receipt was paid, for when its totals row could not be read.
final RegExp _paymentRow = RegExp(
  r'(?:\bfeedme|\bgrab|\bboost|\bshopee|\be)[\s_-]?(?:wallet|pay)(?![a-z])'
  r'|\bqr\s?pay\b|\bcashless\b|\b[a-z]ykasih\b|\bsumbangan\s+asas\b'
  // "FEEDME WALLET 15.90" read as "FELDME WALLET", "DUIT NOW 20.45", "Card".
  r'|^(?:f[a-z]{3,5}me|e|tng|touch\s?n\s?go)[\s_-]?wallet\b'
  r'|^duit\s?now\b|^(?:credit\s|debit\s)?card\b',
  caseSensitive: false,
);

/// The words in front of the amount on a summary row, after any item count.
final RegExp _rowLabel = RegExp(r'^(?:\d{1,3}\s+)?(.*?)(\s*\d+[.,]\d{2})?$');

/// Faded print is often misread: "SubTotal" arrives as "sublotal" or
/// "Siblotal", and "Net Total" as "Net Tota1" or only "Net". Such a row is
/// given its real label back, so it is never listed as a purchased item.
String _repairSummaryLabel(String line) {
  final tax = line.replaceAll(r'$ST', 'SST');
  final match = _rowLabel.firstMatch(tax);
  if (match == null) return tax;
  // The amount keeps a space in front: "Subtotal RM49.02" must not become
  // "Subtotal49.02", which no longer starts with the word "Subtotal".
  final amount = match.group(2) == null ? '' : ' ${match.group(2)!.trim()}';
  final label = match
      .group(1)!
      .toLowerCase()
      .replaceAll(RegExp(r'[1|]'), 'l')
      .replaceAll('0', 'o')
      .replaceAll(RegExp(r'[^a-z]'), '')
      // "NET TOTAL RM 3.00": the currency is not part of the label.
      .replaceFirst(RegExp(r'(rm|myr)$'), '');

  if (label == 'net' && amount.isNotEmpty) return 'Net Total$amount';
  final subtotalDistance = _editDistance(label, 'subtotal');
  if (subtotalDistance <= 2 ||
      (label.startsWith('sub') && subtotalDistance <= 3)) {
    return 'Subtotal$amount';
  }
  if (_editDistance(label, 'nettotal') <= 2) return 'Net Total$amount';
  if (_editDistance(label, 'total') <= 1) return 'Total$amount';
  return tax;
}

/// A row too badly misread to repair by its letters alone is still a totals row
/// when it also costs exactly what the items above it add up to.
bool _isUnreadTotals(String name, double price, List<ScannedItem> above) {
  if (above.isEmpty) return false;
  var sum = 0.0;
  for (final item in above) {
    sum += (item.price ?? 0) * item.quantity;
  }
  if ((sum - price).abs() >= 0.005) return false;
  final lower = name.toLowerCase();
  if (lower.split(' ').any((word) => _editDistance(word, 'subtotal') <= 2)) {
    return true;
  }
  final label = lower.replaceAll(RegExp(r'[^a-z]'), '');
  return _editDistance(label, 'subtotal') <= 3 ||
      _editDistance(label, 'nettotal') <= 3;
}

/// How many letters must be added, removed or changed to turn [a] into [b].
int _editDistance(String a, String b) {
  var previous = List<int>.generate(b.length + 1, (index) => index);
  for (var i = 1; i <= a.length; i++) {
    final current = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final change = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final remove = previous[j] + 1;
      final add = current[j - 1] + 1;
      var best = change < remove ? change : remove;
      if (add < best) best = add;
      current[j] = best;
    }
    previous = current;
  }
  return previous[b.length];
}

final RegExp _totalLabelAlone = RegExp(
  r'^(?:(?:net |grand )?total(?: \(?(?:rm|myr)\)?)?|subtotal)\s*[:.]?$',
  caseSensitive: false,
);

/// A payment row with its amount: "FEEDME WALLET 15.90".
final RegExp _paymentWithAmount = RegExp(
  r'^[A-Za-z_ ()]+?\s+(?:rm|myr)?\s*\d+[.,]\d{2}$',
  caseSensitive: false,
);

/// The labels of a totals table that the scanner printed as a block of labels
/// and then a block of amounts.
const List<String> _tableLabels = <String>[
  'subtotal',
  'total',
  'totalrm',
  'rounding',
  'cash',
  'change',
  'sst',
  'tax',
  'balance',
];

/// True for a short line that is only the label of a totals row, however the
/// scanner misread it ("Subtatal", "Round ng", "Tota! n").
bool _isTableLabel(String line) {
  if (line.length > 20 || RegExp(r'\d').hasMatch(line)) return false;
  final letters = line
      .toLowerCase()
      .replaceAll('!', 'l')
      .replaceAll('|', 'l')
      .replaceAll(RegExp(r'[^a-z]'), '');
  if (letters.length < 3) return false;
  return _tableLabels.any(
    (label) =>
        _editDistance(letters, label) <= (label.length <= 5 ? 1 : 2) ||
        // "Tota! n" for "Total RM".
        (label == 'totalrm' && _editDistance(letters, 'totaln') <= 1),
  );
}

/// Puts "Total (MYR)" and the amount printed below it back on one row, and a
/// block of labels back beside the block of amounts printed after it.
List<String> _joinSplitTotals(List<String> lines) {
  final joined = <String>[];
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];

    // Two or more labels in a row, then as many amounts in a row.
    if (_isTableLabel(line)) {
      var labels = 1;
      while (index + labels < lines.length &&
          _isTableLabel(lines[index + labels])) {
        labels++;
      }
      var amounts = 0;
      while (index + labels + amounts < lines.length &&
          amounts < labels &&
          _amountAlone.hasMatch(lines[index + labels + amounts])) {
        amounts++;
      }
      if (labels >= 2 && amounts == labels) {
        for (var i = 0; i < labels; i++) {
          joined.add('${lines[index + i]} ${lines[index + labels + i]}');
        }
        index += labels * 2 - 1;
        continue;
      }
    }

    if (_totalLabelAlone.hasMatch(line) && index + 1 < lines.length) {
      final next = lines[index + 1];
      if (_amountAlone.hasMatch(next)) {
        joined.add('$line $next');
        index++;
        continue;
      }
      // "Total (MYR)" with what was paid on the next row.
      if (_paymentWithAmount.hasMatch(next) && _paymentRow.hasMatch(next)) {
        final amount = _trailingAmount.firstMatch(next)!.group(1)!;
        joined.add('$line $amount');
        index++;
        continue;
      }
    }
    joined.add(line);
  }
  return joined;
}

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

/// "3 * 1.70" or "3 x 1.70 0.00" at the end of a row: the quantity, a mark the
/// scanner reads as almost anything, the unit price and an optional discount.
/// It only counts when quantity x unit price equals the amount of the row.
final RegExp _quantityRow = RegExp(
  r'(?:^|\s)(\d{1,3})(?:\s*[^\d\s.,]{1,2})?\s+(\d+[.,]\d{2})(?:\s+(\d+[.,]\d{2}))?\s*$',
);

/// A quantity on a line of its own: "3", "3 *" or "3 x".
final RegExp _quantityAlone = RegExp(r'^(\d{1,3})\s*[^\d\s.,]{0,2}$');

/// "x3" or "X 3": the quantity of an online order, alone on its row.
final RegExp _multiplierAlone = RegExp(
  r'^[x×]\s?(\d{1,3})$',
  caseSensitive: false,
);

/// An old price printed before the price paid, only amounts and sizes in front
/// of it: "RM20.90", "100m RM20.90". A paper receipt's "1.70 0.00" columns are
/// not it, they never carry the RM sign.
bool _hasStruckPrice(String before) =>
    _priceOnlyPrefix.hasMatch(before) &&
    RegExp(r'rm\s?\d+[.,]\d{2}', caseSensitive: false).hasMatch(before);

/// What may stand in front of the price paid when the row has no name of its
/// own: an old price struck through ("RM20.90") or a size ("100m").
final RegExp _priceOnlyPrefix = RegExp(
  r'^\s*(?:(?:rm\s?)?\d+[.,]\d{2}\s*|\d+\s?(?:ml|m|g|kg|l)\b\s*)+$',
  caseSensitive: false,
);

/// Amounts and nothing else: "1.70 0.00".
final RegExp _onlyAmounts = RegExp(r'^\s*(?:\d+[.,]\d{2}\s*)+$');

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
  // "3 * 1.70 0.00 5.10": quantity, unit price, discount, then the amount.
  final row = _quantityRow.firstMatch(text);
  if (row != null) {
    final quantity = int.parse(row.group(1)!);
    final unit = parseAmount(row.group(2)!);
    final discount = row.group(3) == null ? 0.0 : parseAmount(row.group(3)!);
    if (unit != null &&
        discount != null &&
        unit > 0 &&
        quantity >= 1 &&
        discount.abs() < 0.005 &&
        (unit * quantity - lineAmount).abs() < 0.015) {
      return (
        name: text.substring(0, row.start),
        unitPrice: unit,
        quantity: quantity,
      );
    }
  }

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
    'discounts',
    'diskaun',
    'rebate',
    'voucher',
    'vouchers',
    'baucar',
  ]);

  ReceiptAdjustmentKind kind;
  if (isShipping && isReduction) {
    kind = ReceiptAdjustmentKind.shippingDiscount;
  } else if (isShipping) {
    kind = ReceiptAdjustmentKind.shippingFee;
  } else if (has(const ['voucher', 'vouchers', 'baucar'])) {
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
  // "Total (inclusive of tax, if any)": the bracket says tax is in the total,
  // it is not a tax row.
  final lower =
      ' ${line.toLowerCase().replaceAll(RegExp(r'\((?:inclusive|incl|including)[^)]*\)'), ' ')} ';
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
        'saving',
        'savings',
        'saved',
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
ScannedItem parseSingleItemFromLines(List<String> lines, {double? mainPrice}) {
  final normalised = lines
      .map(_normaliseLine)
      .where((line) => line.isNotEmpty && !_isAddressLine(line))
      .toList(growable: false);

  final isSummary = _isCheckoutSummary(normalised);
  final total = _checkoutTotal(normalised)?.amount;
  final price = total ?? mainPrice ?? _bestSingleItemPrice(normalised);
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
  var bestIndex = 0;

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
      bestIndex = index;
      if (rank == 2) break;
    }
  }

  if (best == null || best.hasTime) return best;
  final time = _timeBeside(normalised, bestIndex);
  return time == null
      ? best
      : ReceiptPurchaseDate(date: best.date.add(time), hasTime: true);
}

/// A time printed with AM or PM on a line next to the date. Opening hours are
/// left alone, because they give two times.
Duration? _timeBeside(List<String> lines, int dateIndex) {
  for (final offset in const [-1, 1]) {
    final index = dateIndex + offset;
    if (index < 0 || index >= lines.length) continue;
    final line = lines[index];
    final times = _clockTime.allMatches(line).toList();
    if (times.length != 1 || _anyDate.hasMatch(line)) continue;
    if (_timeSuffix.hasMatch(line.substring(times.single.end))) {
      return _timeOfDay(line);
    }
  }
  return null;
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
  'remarks',
  'remark',
  'storage',
  'issued by',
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
  'ewallet',
  'e-wallet',
  'duitnow',
  'touch n go',
  'tng',
  'paid',
  'payment',
  'tarikh',
  'order no',
  'cheque',
  'charges summary',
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

/// "18:52", and "09:24PM" printed without a space.
final RegExp _clockTime = RegExp(r'(?<!\d)([01]?\d|2[0-3]):\s?([0-5]\d)(?!\d)');

/// AM or PM after the minutes and any seconds. Faded print gives "PN" or "FM".
final RegExp _timeSuffix = RegExp(
  r'^(?::[0-5]\d)?\s*([apf])\.?\s?[mnhr](?![a-z])',
  caseSensitive: false,
);
// A real date: the month is 1 to 12 and the day 1 to 31. "3.25/50" in a product
// name ("Beef Stock (3.25/50gram)") is a price per weight, not a date.
final RegExp _anyDate = RegExp(
  r'(?<![\d.,])(?:\d{4}[/\-.](?:0?[1-9]|1[0-2])[/\-.](?:0?[1-9]|[12]\d|3[01])'
  r'|(?:0?[1-9]|[12]\d|3[01])[/\-.](?:0?[1-9]|1[0-2])[/\-.]\d{2,4})(?!\d)',
);
final RegExp _repeatedWhitespace = RegExp(r'\s+');
final RegExp _letter = RegExp(r'[A-Za-z]');

String _normaliseLine(String raw) {
  return raw
      .replaceAll(_repeatedWhitespace, ' ')
      .trim()
      // "2. 50" is "2.50".
      .replaceFirstMapped(_spacedCents, (m) => '${m[1]}.${m[2]}')
      // "1.5O" is "1.50": a letter O read in place of a zero.
      .replaceFirstMapped(
        _centsWithLetterO,
        (m) => '${m[1]}${m[2]!.replaceAll(RegExp('[Oo]'), '0')}',
      )
      // "11/12/ 2026" is "11/12/2026": a space after the second slash.
      .replaceFirstMapped(
        RegExp(r'\b(\d{1,2})/(\d{1,2})/\s+(20\d{2})\b'),
        (m) => '${m[1]}/${m[2]}/${m[3]}',
      )
      // "0612/2026" is "06/12/2026": the first slash was lost.
      .replaceFirstMapped(
        _dateWithoutFirstSlash,
        (m) => '${m[1]}/${m[2]}/${m[3]}',
      )
      // "1807:38" is "18:07:38": the first colon was lost.
      .replaceFirstMapped(
        _timeWithoutFirstColon,
        (m) => '${m[1]}:${m[2]}:${m[3]}',
      );
}

final RegExp _dateWithoutFirstSlash = RegExp(
  r'\b(0[1-9]|[12]\d|3[01])(0[1-9]|1[0-2])/(20\d{2})\b',
);
final RegExp _timeWithoutFirstColon = RegExp(
  r'(?<![\d:])([01]\d|2[0-3])([0-5]\d):([0-5]\d)(?!\d)',
);

final RegExp _spacedCents = RegExp(r'(\d)\. (\d{2})$');
final RegExp _centsWithLetterO = RegExp(r'(\d[.,])([Oo]\d|\d[Oo]|[Oo]{2})$');

final RegExp _centsWithoutRinggit = RegExp(r'\s[.,](\d{2})$');

/// The last column of a table row sometimes loses its first digits, so
/// "4.09 1 4.09" is read as "4.09 1 .09". The same amount earlier on the row
/// gives the missing digits back.
String _repairLostRinggit(String line) {
  final broken = _centsWithoutRinggit.firstMatch(line);
  if (broken == null) return line;
  final before = line.substring(0, broken.start);
  final twins = _anyAmount
      .allMatches(before)
      .where((match) => match.group(2)!.endsWith(broken.group(1)!));
  return twins.isEmpty ? line : '$before ${twins.last.group(2)}';
}

final RegExp _wholeRinggitAtEnd = RegExp(
  r'\b(?:rm|myr)\s*\d{1,5}$',
  caseSensitive: false,
);

/// "AIR MINERAL RM1" is a line priced RM1.00. Promotion text such as
/// "Spend RM50" is left alone.
String _completeWholeRinggit(String line) {
  final match = _wholeRinggitAtEnd.firstMatch(line);
  if (match == null) return line;
  final before = line.substring(0, match.start);
  final lower = ' ${before.toLowerCase()} ';
  if (!_isPlausibleName(before) ||
      _promotionWords.any((word) => _containsWholeWord(lower, word))) {
    return line;
  }
  return '$line.00';
}

const List<String> _promotionWords = <String>[
  'save',
  'saved',
  'saving',
  'spend',
  'free',
  'min',
  'minimum',
  'above',
  'get',
  'off',
];

/// Date, time and loyalty point lines. The words alone are not enough, because
/// "Ball Point Pen", "Tea Time Biscuit" and "Date Crunch Bar" are products.
final RegExp _bookkeepingLine = RegExp(
  r'^(points?|date|time|masa)\b[\s:#\-]*(rm)?[\d.,:/\s\-]*([ap]m)?$'
  // "Counter 3" is a till, "ECO COUNTER BAG" is a product.
  r'|^counter\s*(?:no\.?|#)?\s*[:\d]'
  r'|\b(date|time|masa)\s*:'
  r'|\b(order|paid|payment|receipt|invoice|print|purchase|transaction|ship|'
  r'shipping|completed|delivery|expiry)\s+(date|time)\b'
  r'|\bpoints?\s+(earned|redeemed|awarded|collected)\b'
  r'|\b(bonus|reward|rewards|loyalty|earned|current|new|redeemed)\s+points?\b',
  caseSensitive: false,
);

bool _isNonItemLine(String line) {
  if (_bookkeepingLine.hasMatch(line)) return true;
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
  // "RM39.90" is an amount, its two letters do not make it a name.
  final text = name
      .replaceAll(RegExp(r'\bRM\s?\d[\d.,]*', caseSensitive: false), ' ')
      .trim();
  if (text.length < 2) return false;
  final letters = _letter.allMatches(text).length;
  return letters >= 2;
}

String _cleanItemName(String raw) {
  var name = raw.trim();

  // Leading bullets, item codes and quantity columns.
  name = name.replaceFirst(RegExp(r'^[#*\-•.]+\s*'), '');
  name = name.replaceFirst(RegExp(r'^\d{5,}\s+'), '');
  // "10045001-EAGLE BRAND G": the product code in front of the name (a letter
  // may be read in front of the digits).
  name = name.replaceFirst(RegExp(r'^[A-Za-z]?\d{5,}\s*[-–]\s*'), '');
  name = name.replaceFirst(
    RegExp(r'^\d{1,3}\s*[x*]\s*', caseSensitive: false),
    '',
  );
  name = name.replaceFirst(RegExp(r'^\d{1,2}\s+(?=[A-Za-z])'), '');
  // A single letter in front of a capitalised word is the picture of a
  // Chinese character the recogniser tried to read: "k Beef Stock".
  name = name.replaceFirst(RegExp(r'^[a-z]\s+(?=[A-Z][a-z])'), '');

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

/// The colon of a time printed after the date is often lost: "18.52", "1852".
final RegExp _timeAfterDate = RegExp(
  r'\d{1,2}[/\-]\d{1,2}[/\-]\d{4}\s+([01]\d|2[0-3])\.?([0-5]\d)(?=\s|$)',
);

Duration? _timeOfDay(String line) {
  final match = _clockTime.firstMatch(line) ?? _timeAfterDate.firstMatch(line);
  if (match == null) return null;
  var hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);

  // A 12-hour time: "2:32 PM" is 14:32 and "12:05 AM" is 00:05.
  final suffix = _timeSuffix.firstMatch(line.substring(match.end));
  if (suffix != null && hours <= 12) {
    final isPm = suffix.group(1)!.toLowerCase() != 'a';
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

/// The price of one item. An old price ("WAS RM 25.90") is only used when the
/// picture shows nothing else. A price without cents ("RM5"), or with the cents
/// printed apart ("RM12" "90"), is read when no ordinary amount exists.
double? _bestSingleItemPrice(List<String> lines) {
  return _bestDecimalPrice(lines, skipOldPrices: true) ??
      _bestDecimalPrice(lines, skipOldPrices: false) ??
      _wholeRinggitPrice(lines);
}

const List<String> _oldPriceWords = <String>[
  'was',
  'usual price',
  'harga asal',
  'harga biasa',
  'rrp',
];

const List<String> _newPriceWords = <String>['now', 'kini', 'harga baru'];

double? _wholeRinggitPrice(List<String> lines) {
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    if (_isNotFinalPriceLine(line)) continue;
    final match = _ringgitWithoutDecimals.firstMatch(line);
    if (match == null) continue;

    var cents = match.group(2);
    if (cents == null &&
        match.end == line.length &&
        index + 1 < lines.length &&
        _centsAlone.hasMatch(lines[index + 1])) {
      cents = lines[index + 1];
    }
    final value = double.tryParse('${match.group(1)}.${cents ?? '00'}');
    if (value != null && value > 0 && value <= _maxPlausiblePrice) {
      return value;
    }
  }
  return null;
}

final RegExp _ringgitWithoutDecimals = RegExp(
  r'\b(?:rm|myr)\s*(\d{1,5})(?![\d.,])(?: (\d{2})(?![\w.,]))?',
  caseSensitive: false,
);
final RegExp _centsAlone = RegExp(r'^\d{2}$');

/// The price printed far larger than every other amount in a picture, as on a
/// shelf label, or null when no single amount stands out. [lines] carries each
/// recognised line with the height of its letters.
double? findProminentPrice(Iterable<({String text, double height})> lines) {
  final priced =
      lines.where((line) => _anyAmount.hasMatch(line.text.trim())).toList()
        ..sort((first, second) => second.height.compareTo(first.height));
  if (priced.isEmpty) return null;
  if (priced.length > 1 && priced.first.height < priced[1].height * 1.6) {
    return null;
  }
  final match = _amountAlone.firstMatch(_normaliseLine(priced.first.text));
  if (match == null) return null;
  final value = parseAmount(match.group(1)!);
  return value == null || value <= 0 || value > _maxPlausiblePrice
      ? null
      : value;
}

final RegExp _amountAlone = RegExp(
  r'^(?:rm|myr)?\s*(\d{1,3}(?:,\d{3})+\.\d{2}|\d+[.,]\d{2})$',
  caseSensitive: false,
);

double? _bestDecimalPrice(List<String> lines, {required bool skipOldPrices}) {
  double? best;
  var bestScore = -1;

  for (final line in lines) {
    // "Original price", subtotals, discounts, vouchers, shipping and negative
    // amounts are never the price to pay.
    if (_isNotFinalPriceLine(line)) continue;

    final lower = ' ${line.toLowerCase()} ';
    final newPriceAt = _newPriceWords
        .where((word) => _containsWholeWord(lower, word))
        .map((word) => lower.indexOf(word) - 1)
        .fold<int?>(null, (found, at) => found ?? at);
    if (skipOldPrices &&
        newPriceAt == null &&
        _oldPriceWords.any((word) => _containsWholeWord(lower, word))) {
      continue;
    }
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
      if (newPriceAt != null && match.start >= newPriceAt) score += 80;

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
