/// Reads one amount, one date and the document numbers out of a screenshot or
/// photo of a payment: a bank or e-wallet transfer, an online order, an
/// e-receipt, a booking, an instalment plan, a bill or a subscription invoice.
///
/// It works on the text lines the recogniser returned, so it is plain Dart and
/// is tested with text typed from real screens. It never guesses silently:
/// whatever it could not find is left null and listed in [ScannedDocument.notes]
/// so the form can tell the student to check it.
library;

/// What the document is, which decides which form it fills.
enum DocumentKind {
  /// Paid once: a transfer, an order, an e-receipt, a booking.
  payment,

  /// A plan paid in parts: "[2/12] Unpaid" with a due date for each part.
  instalment,

  /// A bill or statement with an amount due and a due date.
  bill,

  /// A plan that renews by itself every month.
  subscription,
}

/// Something the form tells the student to look at again.
enum DocumentNote {
  amountMissing,
  dateMissing,

  /// The document printed a day and a month but no year.
  yearAssumed,

  /// The last payment date was worked out from the number of payments.
  endEstimated,

  /// The last instalment differs by a few sen, which is ignored.
  roundingIgnored,

  /// Instalments already paid were left out; the plan starts at the first
  /// unpaid one.
  startFromUnpaid,

  /// More than one instalment was already paid and only the last has a paid
  /// date, so the earlier ones are not offered for recording.
  earlierPaidSkipped,
}

/// An instalment of a plan that is already paid, with the day it was paid.
class PaidPart {
  const PaidPart({
    required this.number,
    required this.total,
    required this.paidOn,
    this.amount,
  });

  /// "1" of "12".
  final int number;
  final int total;
  final double? amount;
  final DateTime paidOn;
}

/// Everything read from one document.
class ScannedDocument {
  const ScannedDocument({
    required this.kind,
    this.name,
    this.amount,
    this.date,
    this.hasTime = false,
    this.references = const <String>[],
    this.endDate,
    this.notes = const <DocumentNote>[],
    this.isProof = false,
    this.paidPart,
    this.payee,
    this.imagePath,
  });

  /// The picture the document was read from, so a form it fills can keep the
  /// photo with the expense. Set by the scan screen, never by the parser.
  final String? imagePath;

  ScannedDocument withImage(String? path) => ScannedDocument(
    kind: kind,
    name: name,
    amount: amount,
    date: date,
    hasTime: hasTime,
    references: references,
    endDate: endDate,
    notes: notes,
    isProof: isProof,
    paidPart: paidPart,
    payee: payee,
    imagePath: path,
  );

  /// Who was paid, when the document says so ("Transfer To", "Recipient
  /// Name"). It is not what was bought: [name] equals it only when nothing
  /// else was found, and then [nameIsPayee] is true.
  final String? payee;

  bool get nameIsPayee => payee != null && name == payee;

  final DocumentKind kind;

  /// The last instalment already paid and the day it was paid ("Last Paid On"),
  /// for a plan that is partly paid. It belongs in the month it was paid, not
  /// the month it was due.
  final PaidPart? paidPart;

  /// True for the confirmation screen of a payment (bank, e-wallet, "Payment
  /// successful"). It has no list of items, so it is never read as a receipt.
  final bool isProof;

  /// What was bought or paid for, or who was paid. Null when not found.
  final String? name;

  /// What was paid (a payment), or what is paid each time (anything else).
  final double? amount;

  /// The day it was paid (a payment) or the first payment date (anything
  /// else). It carries a time of day only when [hasTime] is true.
  final DateTime? date;
  final bool hasTime;

  /// Every number that identifies the document, the best one first. One
  /// purchase shows different numbers on its order, payment and receipt screens.
  final List<String> references;

  /// The last payment date of a plan, or null when there is none or it could
  /// not be worked out.
  final DateTime? endDate;

  final List<DocumentNote> notes;

  bool get isFixed => kind != DocumentKind.payment;

  /// The best reference number, or null.
  String? get reference => references.isEmpty ? null : references.first;

  bool get isEmpty =>
      name == null && amount == null && date == null && references.isEmpty;

  ScannedDocument _asProof() => ScannedDocument(
    kind: kind,
    name: name,
    amount: amount,
    date: date,
    hasTime: hasTime,
    references: references,
    endDate: endDate,
    notes: notes,
    isProof: true,
    paidPart: paidPart,
    payee: payee,
    imagePath: imagePath,
  );
}

/// Reads [rawLines], the lines of text recognised in one image. [mainPrice] is
/// the amount printed largest, when the recogniser knows it. [clock] is for
/// tests.
ScannedDocument parseDocumentLines(
  List<String> rawLines, {
  double? mainPrice,
  DateTime Function()? clock,
}) {
  final now = (clock ?? DateTime.now)();
  final today = DateTime(now.year, now.month, now.day);
  final lines = <String>[
    for (final line in rawLines)
      if (line.replaceAll(_spaces, ' ').trim().isNotEmpty)
        _repairDateDigits(line.replaceAll(_spaces, ' ').trim()),
  ];

  final references = _findReferences(lines);
  final kind = _classify(lines);

  final result = _parseByKind(kind, lines, references, today, mainPrice);
  return kind == DocumentKind.payment && _looksLikeProof(lines)
      ? result._asProof()
      : result;
}

/// Reads several pictures of ONE document: an order page and its payment
/// proof, or a plan cut into two screenshots. The text is read together, so
/// every reference number is kept. What the joined text could not settle is
/// then taken from a single picture: a payment confirmation says what was
/// actually paid, even when the order page above it printed other totals.
ScannedDocument parseDocumentPictures(
  List<List<String>> pictures, {
  double? mainPrice,
  DateTime Function()? clock,
}) {
  if (pictures.length == 1) {
    return parseDocumentLines(
      pictures.single,
      mainPrice: mainPrice,
      clock: clock,
    );
  }
  final merged = parseDocumentLines(
    [for (final picture in pictures) ...picture],
    mainPrice: mainPrice,
    clock: clock,
  );
  final each = [
    for (final picture in pictures)
      parseDocumentLines(picture, mainPrice: mainPrice, clock: clock),
  ];

  var amount = merged.amount;
  if (merged.kind == DocumentKind.payment) {
    for (final one in each) {
      if (one.isProof && one.amount != null) {
        amount = one.amount;
        break;
      }
    }
  }
  amount ??= each
      .where((one) => one.kind == merged.kind)
      .map((one) => one.amount)
      .whereType<double>()
      .firstOrNull;

  var date = merged.date;
  var hasTime = merged.hasTime;
  if (date == null) {
    for (final one in each) {
      if (one.date != null) {
        date = one.date;
        hasTime = one.hasTime;
        break;
      }
    }
  }
  final name =
      merged.name ??
      each.map((one) => one.name).whereType<String>().firstOrNull;

  return ScannedDocument(
    kind: merged.kind,
    name: name,
    amount: amount,
    date: date,
    hasTime: hasTime,
    references: merged.references,
    endDate: merged.endDate,
    notes: [
      for (final note in merged.notes)
        if (!(note == DocumentNote.amountMissing && amount != null) &&
            !(note == DocumentNote.dateMissing && date != null))
          note,
    ],
    isProof: merged.isProof || each.any((one) => one.isProof),
    paidPart: merged.paidPart,
  );
}

/// A payment confirmation: it says the payment worked and carries a
/// transaction number, and has no items to list.
bool _looksLikeProof(List<String> lines) => RegExp(
  r'successful|\bsuccess\b|berjaya|payment details|transaction (?:id|no|sn)|'
  r'wallet ref|duitnow ref|you paid|pay to\b',
  caseSensitive: false,
).hasMatch(lines.join('\n'));

ScannedDocument _parseByKind(
  DocumentKind kind,
  List<String> lines,
  List<String> references,
  DateTime today,
  double? mainPrice,
) {
  switch (kind) {
    case DocumentKind.instalment:
      return _parseInstalment(lines, references, today);
    case DocumentKind.bill:
      return _parseBill(lines, references, today, mainPrice);
    case DocumentKind.subscription:
      return _parseSubscription(lines, references, today);
    case DocumentKind.payment:
      return _parsePayment(lines, references, today, mainPrice);
  }
}

final RegExp _spaces = RegExp(r'\s+');

/// "0612/2026" is "06/12/2026" and "1807:38" is "18:07:38": the recogniser
/// sometimes loses the first slash or colon of a printed date or time.
String _repairDateDigits(String line) => line
    // "11/12/ 2026": a space after the second slash.
    .replaceFirstMapped(
      RegExp(r'\b(\d{1,2})/(\d{1,2})/\s+(20\d{2})\b'),
      (m) => '${m[1]}/${m[2]}/${m[3]}',
    )
    .replaceFirstMapped(
      RegExp(r'\b(0[1-9]|[12]\d|3[01])(0[1-9]|1[0-2])/(20\d{2})\b'),
      (m) => '${m[1]}/${m[2]}/${m[3]}',
    )
    .replaceFirstMapped(
      RegExp(r'(?<![\d:])([01]\d|2[0-3])([0-5]\d):([0-5]\d)(?!\d)'),
      (m) => '${m[1]}:${m[2]}:${m[3]}',
    );

// ------------------------------------------------------------ classification

DocumentKind _classify(List<String> lines) {
  final text = lines.join('\n').toLowerCase();
  // "[2/12] Unpaid" (Shopee) or "2/3 installment" (TikTok).
  final hasPlanRow = RegExp(
    r'\[\s*\d{1,2}\s*/\s*\d{1,2}\s*\]|'
    r'^\s*\d{1,2}\s*/\s*\d{1,2}\s+instal{1,2}ment',
    multiLine: true,
  ).hasMatch(text);
  if (hasPlanRow || text.contains('instalment details')) {
    return DocumentKind.instalment;
  }

  final recurring = RegExp(r'\b(monthly|bulanan)\b').hasMatch(text);
  if (text.contains('renews') && recurring) return DocumentKind.subscription;
  // An Apple invoice for a plan. The recogniser sometimes garbles "(Monthly)"
  // and drops the "Renews" row, but the plan is still named a subscription
  // ("Subscriptions" in the footer links is plural and does not count).
  if (text.contains('apple account') &&
      (RegExp(r'\bsubscription\b').hasMatch(text) ||
          text.contains('billed each plan period'))) {
    return DocumentKind.subscription;
  }

  final paidNow = RegExp(
    r'pembayaran berjaya|payment successful|successful|success\b|berjaya',
  ).hasMatch(text);
  // "Total Amount Due" is also how a shop's receipt names what the customer
  // owes, even when it was paid on the spot ("E-Wallet Received", "Balance
  // RM0.00"). It only makes a bill when the page is not that kind of receipt.
  final paidOnTheSpot = RegExp(
    r'\breceived\b|\bbalance\b|\bchange\b|order date|official receipt|'
    r'computer generated receipt|\bcash\b',
  ).hasMatch(text);
  final billWords =
      RegExp(
            r'jumlah perlu dibayar|tarikh bayaran akhir|'
            r'tarikh akhir bayaran|payment due|due date|monthly payment|'
            r'ansuran bulanan|bayaran bulanan|amount payable|'
            r'amount due',
          )
          .allMatches(text)
          .any((match) => match.group(0) != 'amount due' || !paidOnTheSpot);
  if (billWords && !paidNow) return DocumentKind.bill;
  // A statement that says "amount due" is a bill even beside a status word.
  if (RegExp(r'amount due').hasMatch(text) &&
      RegExp(r'due date').hasMatch(text)) {
    return DocumentKind.bill;
  }
  return DocumentKind.payment;
}

// ------------------------------------------------------------------ amounts

/// Money anywhere in a line: digits with exactly two decimals.
final RegExp _money = RegExp(
  r'(?<![\d.,])(\d{1,3}(?:,\d{3})+\.\d{2}|\d+\.\d{2})(?!\d|\.\d)',
);

/// A line that is only an amount, with an optional sign and currency.
final RegExp _pureAmount = RegExp(
  // "RIM15.96" is how the recogniser sometimes reads a large "RM15.96".
  r'^[-−–]?\s*(?:rm|myr|r[il1]m)?\s*[-−–]?\s*(\d{1,3}(?:,\d{3})+\.\d{2}|\d+\.\d{2})$',
  caseSensitive: false,
);

/// Lines that carry a number which is not what was paid.
final RegExp _notThePaidAmount = RegExp(
  r'sub[\s-]?total|purchase amount|profit|point|reward|\bfees?\b|\btax|sst|'
  r'discount|voucher|coin|delivery|shipping|saving|cashback|\boff\b|'
  r'base fare|surcharge|quantity|easipoint|refund|deposit|original|'
  r'was\b|packaging|platform|service charge',
  caseSensitive: false,
);

/// "Total (inclusive of SST where applicable)" is the total even though its
/// label names a tax.
final RegExp _startsAsTotal = RegExp(
  r'^(?:grand\s+|order\s+)?total\b(?!\s*(?:quantity|rewards?|points?|saving|discount|statement))',
);

double? _lastMoney(String line) {
  final matches = _money.allMatches(line).toList();
  if (matches.isEmpty) return null;
  return _toAmount(matches.last.group(1)!);
}

double _toAmount(String text) => double.parse(text.replaceAll(',', ''));

/// The amount that goes with a label: on the same line, or alone on the next.
double? _amountAt(List<String> lines, int index) {
  final same = _lastMoney(lines[index]);
  if (same != null) return same;
  if (index + 1 < lines.length) {
    final next = _pureAmount.firstMatch(lines[index + 1]);
    if (next != null) return _toAmount(next.group(1)!);
  }
  return null;
}

/// The amount under the best label in [ranked]. Each entry is a rank and the
/// phrases that earn it. Higher rank wins; on a tie the first line wins.
double? _rankedAmount(
  List<String> lines,
  List<(int, List<String>)> ranked, {
  bool skipNotPaid = true,
}) {
  double? best;
  var bestRank = 0;
  for (var index = 0; index < lines.length; index++) {
    final lower = lines[index].toLowerCase();
    if (skipNotPaid &&
        _notThePaidAmount.hasMatch(lower) &&
        !_startsAsTotal.hasMatch(lower)) {
      continue;
    }
    for (final (rank, phrases) in ranked) {
      if (rank <= bestRank) continue;
      if (!phrases.any((phrase) => _hasPhrase(lower, phrase))) continue;
      final amount = _amountAt(lines, index);
      if (amount == null || amount <= 0) continue;
      best = amount;
      bestRank = rank;
    }
  }
  return best;
}

bool _hasPhrase(String lower, String phrase) {
  // A phrase that starts with \b or ^ is a pattern; any other is plain text.
  if (phrase.startsWith(r'\b') || phrase.startsWith('^')) {
    return RegExp(phrase).hasMatch(lower);
  }
  return lower.contains(phrase);
}

const List<(int, List<String>)> _paidAmountLabels = [
  (
    3,
    [
      'you paid',
      "you've paid",
      'youve paid',
      'total paid',
      'amount paid',
      'paid amount',
      'total payment',
      'total charge',
      'jumlah keseluruhan',
      'jumlah bayaran',
      'amount debited',
    ],
  ),
  (
    2,
    [
      'grand total',
      'order total',
      'total amount',
      'total (',
      r'\btotal\b',
      'jumlah perlu dibayar',
    ],
  ),
  (1, [r'^amount\b', r'^jumlah\b']),
];

/// The amount printed large with no label, as on a wallet receipt: "-RM3.90"
/// near the top.
double? _bareTopAmount(List<String> lines) {
  for (var index = 0; index < lines.length && index < 16; index++) {
    // Touch 'n Go prints "-RM1.00 +1 points": the points are not the amount.
    final line = lines[index].replaceFirst(
      RegExp(r'\s+[+-]?[\dOo]+\s*points?$', caseSensitive: false),
      '',
    );
    final match = _pureAmount.firstMatch(line);
    if (match != null) return _toAmount(match.group(1)!);
  }
  return null;
}

// -------------------------------------------------------------------- dates

const Map<String, int> _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'mac': 3,
  'apr': 4,
  'may': 5,
  'mei': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'ogo': 8,
  'sep': 9,
  'oct': 10,
  'okt': 10,
  'nov': 11,
  'dec': 12,
  'dis': 12,
};

/// A month in English or Malay, written out or short. Only whole names count,
/// so "Macbook 12" is not a date. The first three letters pick the month.
const String _monthWord =
    r'(jan(?:uary|uari)?|feb(?:ruary|ruari)?|mar(?:ch)?|mac|apr(?:il)?|may|'
    r'mei|june?|jul(?:y|ai)?|aug(?:ust)?|ogos|sept?(?:ember)?|oct(?:ober)?|'
    r'okt(?:ober)?|nov(?:ember)?|dec(?:ember)?|dis(?:ember)?)\.?(?![a-z])';

final RegExp _dayMonthYear = RegExp(
  r'(?<!\d)(\d{1,2})(?:st|nd|rd|th)?[\s\-]+' +
      _monthWord +
      r',?[\s\-]+(\d{4})(?!\d)',
  caseSensitive: false,
);
final RegExp _monthDayYear = RegExp(
  _monthWord + r'\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})(?!\d)',
  caseSensitive: false,
);
final RegExp _dayMonthOnly = RegExp(
  r'(?<!\d)(\d{1,2})\s+' + _monthWord + r'(?![a-z\d])(?!\s*,?\s*\d{4})',
  caseSensitive: false,
);
final RegExp _monthDayOnly = RegExp(
  r'\b' + _monthWord + r'\s+(\d{1,2})(?![\d:])(?!\s*,?\s*\d{4})',
  caseSensitive: false,
);
final RegExp _isoDate = RegExp(
  r'(?<!\d)(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})(?!\d)',
);
final RegExp _dayFirst = RegExp(
  r'(?<!\d)(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})(?!\d)',
);

final RegExp _time12 = RegExp(
  r'(?<!\d)(\d{1,2}):(\d{2})(?::\d{2})?\s*([ap])\.?m\b',
  caseSensitive: false,
);
final RegExp _time24 = RegExp(
  r'(?<!\d)([01]?\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?(?!\d)',
);

class _DateHit {
  const _DateHit({
    required this.date,
    required this.hasTime,
    required this.yearAssumed,
    required this.index,
    required this.rank,
  });

  final DateTime date;
  final bool hasTime;
  final bool yearAssumed;
  final int index;

  /// 3 for a paid or order date, 2 for an unlabelled one, 1 for any other
  /// date on the page (delivery, due, expiry, departure, receipt print).
  final int rank;
}

/// Labels of the day something was paid or ordered.
const List<String> _paidDateLabels = [
  'payment time',
  'payment date',
  'paid on',
  'paid date',
  'paid time',
  'order paid date',
  'date/time',
  'date and time',
  'date & time',
  'tarikh & masa',
  'tarikh dan masa',
  'tarikh bayaran',
  'transaction date',
  'transaction time',
  'tarikh transaksi',
  'completed time',
  'order time',
  'order date',
  'placed on',
  'purchase date',
  'tarikh pembelian',
  'booking date',
];

/// Labels of a date that is not the day of payment.
const List<String> _otherDateLabels = [
  'receipt date',
  'invoice date',
  'issue date',
  'delivered',
  'delivery',
  'dispatch',
  'shipped',
  'ship ',
  'completed on',
  'last paid',
  'depart',
  'arriv',
  'renews',
  'due date',
  'expir',
  'valid',
  'statement period',
  'billing period',
  'check-in',
  'check-out',
  'return',
];

int _dateRank(String label) {
  final lower = label.toLowerCase();
  if (_otherDateLabels.any(lower.contains)) return 1;
  if (_paidDateLabels.any(lower.contains)) return 3;
  return 2;
}

/// Every date on the page, with what its label says it is. [allowFuture] is
/// false for a payment, which cannot have happened tomorrow.
List<_DateHit> _findDates(
  List<String> lines,
  DateTime today, {
  bool allowFuture = false,
}) {
  final hits = <_DateHit>[];
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final found = _dateOnLine(line, today);
    if (found == null) continue;
    if (!allowFuture &&
        found.date.isAfter(today.add(const Duration(days: 2)))) {
      continue;
    }

    // The label may be on the line above when this line is only the date.
    var label = line;
    if (index > 0 &&
        line.replaceAll(RegExp(r'[^A-Za-z]'), '').length < 4 &&
        _dateOnLine(lines[index - 1], today) == null) {
      label = '${lines[index - 1]} $line';
    }
    hits.add(
      _DateHit(
        date: found.date,
        hasTime: found.hasTime,
        yearAssumed: found.yearAssumed,
        index: index,
        rank: _dateRank(label),
      ),
    );
  }
  return hits;
}

({DateTime date, bool hasTime, bool yearAssumed})? _dateOnLine(
  String line,
  DateTime today,
) {
  int? year;
  int? month;
  int? day;
  var assumed = false;

  Match? match = _dayMonthYear.firstMatch(line);
  if (match != null) {
    day = int.parse(match.group(1)!);
    month = _monthNumber(match.group(2)!);
    year = int.parse(match.group(3)!);
  }
  if (month == null) {
    match = _monthDayYear.firstMatch(line);
    if (match != null) {
      month = _monthNumber(match.group(1)!);
      day = int.parse(match.group(2)!);
      year = int.parse(match.group(3)!);
    }
  }
  if (month == null) {
    match = _isoDate.firstMatch(line);
    if (match != null) {
      year = int.parse(match.group(1)!);
      month = int.parse(match.group(2)!);
      day = int.parse(match.group(3)!);
    }
  }
  if (month == null) {
    match = _dayFirst.firstMatch(line);
    if (match != null) {
      day = int.parse(match.group(1)!);
      month = int.parse(match.group(2)!);
      var y = int.parse(match.group(3)!);
      if (y < 100) y += 2000;
      year = y;
    }
  }
  if (month == null) {
    match = _dayMonthOnly.firstMatch(line);
    if (match != null) {
      day = int.parse(match.group(1)!);
      month = _monthNumber(match.group(2)!);
      assumed = true;
    }
  }
  if (month == null) {
    match = _monthDayOnly.firstMatch(line);
    if (match != null) {
      month = _monthNumber(match.group(1)!);
      day = int.parse(match.group(2)!);
      assumed = true;
    }
  }
  if (month == null || day == null) return null;

  if (assumed) {
    year = today.year;
    final guess = _safeDate(year, month, day);
    if (guess != null && guess.isAfter(today.add(const Duration(days: 2)))) {
      year -= 1;
    }
  }
  if (year == null || year < 2000) return null;
  final date = _safeDate(year, month, day);
  if (date == null) return null;

  final time = _timeOn(line);
  return (
    date: time == null ? date : date.add(time),
    hasTime: time != null,
    yearAssumed: assumed,
  );
}

int? _monthNumber(String word) {
  final lower = word.toLowerCase();
  return _months[lower.length < 3 ? lower : lower.substring(0, 3)];
}

DateTime? _safeDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return date.month == month && date.day == day ? date : null;
}

Duration? _timeOn(String line) {
  final twelve = _time12.firstMatch(line);
  if (twelve != null) {
    var hours = int.parse(twelve.group(1)!);
    final minutes = int.parse(twelve.group(2)!);
    if (hours > 12) return null;
    final pm = twelve.group(3)!.toLowerCase() == 'p';
    if (pm && hours < 12) hours += 12;
    if (!pm && hours == 12) hours = 0;
    return Duration(hours: hours, minutes: minutes);
  }
  final twentyFour = _time24.firstMatch(line);
  if (twentyFour == null) return null;
  return Duration(
    hours: int.parse(twentyFour.group(1)!),
    minutes: int.parse(twentyFour.group(2)!),
  );
}

_DateHit? _bestDate(List<_DateHit> hits) {
  _DateHit? best;
  for (final hit in hits) {
    if (best == null || hit.rank > best.rank) best = hit;
  }
  return best;
}

/// [day] plus [months], on the same day of the month or the last day of a
/// shorter month.
DateTime addMonths(DateTime day, int months) {
  final index = day.month - 1 + months;
  final year = day.year + index ~/ 12;
  final month = index % 12 + 1;
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.day > last ? last : day.day);
}

// --------------------------------------------------------------- references

/// Label groups, most telling first. One purchase shows its order number on the
/// order screen and a different transaction number on the payment screen, so
/// every number found is kept.
const List<String> _referenceLabels = [
  r'receipt\s*(?:no\.?|number|#)',
  r'inv(?:oice)?\s*(?:no\.?|number|#)',
  r'order\s*(?:id|no\.?|number|sn|code|#)',
  r'booking\s*(?:id|no\.?|number|ref(?:erence)?(?:\s*(?:no\.?|number|id))?)',
  r'document',
  r'txn\s*(?:ref(?:erence)?|id|no\.?|number)',
  r'(?:duitnow\s*)?ref(?:erence)?\s*(?:no\.?|number|id|#)',
  r'wallet\s*ref',
  r'(?:merchant\s*)?transaction\s*(?:id|no\.?|number|sn)',
  r'transaction\s*sn',
  r'id\s*transaksi',
  r'nombor\s*rujukan',
];

/// Only used when nothing else was found. On a bank confirmation "Bill Number"
/// is the biller's account (the same for every payment of that bill), not this
/// payment, so it must never sit beside a real transaction number. On a shop
/// receipt it is the receipt number, which the receipt reader finds first.
const List<String> _fallbackReferenceLabels = [
  r'(?:bill|eill)\s*(?:no\.?|number|#)',
  r'no\.?\s*[bs][1il]l\b',
];

final RegExp _referenceToken = RegExp(r'[A-Za-z0-9][A-Za-z0-9\-/]{4,}');

bool _looksLikeReference(String value) {
  final alnum = value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (alnum.length < 5) return false;
  // The recogniser reads the 0 in an Apple order id as the letter O, which can
  // leave a long code with no digit at all.
  final allCapitals = RegExp(r'^[A-Z]{8,}$').hasMatch(alnum);
  if (!RegExp(r'\d').hasMatch(alnum) && !allCapitals) return false;
  // A short run of digits is a postcode or a quantity, not a document.
  if (RegExp(r'^\d+$').hasMatch(alnum) && alnum.length < 7) return false;
  if (RegExp(r'^\d{1,2}[/-]\d{1,2}[/-]\d{2,4}$').hasMatch(value)) return false;
  return true;
}

List<String> _findReferences(List<String> lines) {
  final found = <String>[];
  final seen = <String>{};

  void add(String value) {
    final key = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (key.isEmpty || !seen.add(key)) return;
    if (found.length < 6) found.add(value);
  }

  // A Touch 'n Go transfer wraps its long wallet reference: the first part is
  // printed above "Wallet Ref" and the last few digits below it.
  for (var index = 1; index + 1 < lines.length; index++) {
    if (!RegExp(
      r'^wallet\s*ref$',
      caseSensitive: false,
    ).hasMatch(lines[index])) {
      continue;
    }
    final before = lines[index - 1].trim();
    final after = lines[index + 1].trim();
    if (RegExp(r'^[A-Za-z0-9]{24,}$').hasMatch(before) &&
        RegExp(r'^\d{1,8}$').hasMatch(after)) {
      add('$before$after');
    }
  }

  for (final source in [
    ..._referenceLabels,
    // A list is built up in order, so the fallbacks are tried last.
    ..._fallbackReferenceLabels,
  ]) {
    if (_fallbackReferenceLabels.contains(source) && found.isNotEmpty) break;
    final label = RegExp(source, caseSensitive: false);
    for (var index = 0; index < lines.length; index++) {
      final match = label.firstMatch(lines[index]);
      if (match == null) continue;

      final rest = lines[index]
          .substring(match.end)
          .replaceFirst(RegExp(r'^[\s:#.\-]+'), '');
      var foundHere = false;
      for (final token in _referenceToken.allMatches(rest)) {
        if (_looksLikeReference(token.group(0)!)) {
          add(token.group(0)!);
          foundHere = true;
          break;
        }
      }
      // The label stands alone, or only a date or time follows it: the number
      // is on one of the next lines, where a two column layout prints every
      // value of the row.
      final standsAlone =
          !RegExp(r'\d').hasMatch(rest) ||
          _dateOnLine(rest, DateTime.now()) != null;
      if (!foundHere && standsAlone) {
        for (
          var next = index + 1;
          next < lines.length && next <= index + 2 && !foundHere;
          next++
        ) {
          for (final token in _referenceToken.allMatches(lines[next])) {
            if (_looksLikeReference(token.group(0)!)) {
              add(token.group(0)!);
              foundHere = true;
            }
          }
        }
      }
    }
  }
  return found;
}

// -------------------------------------------------------------------- names

String? _cleanName(String? raw) {
  if (raw == null) return null;
  var name = raw
      .replaceAll(
        RegExp(r'(?:rm|myr)\s?\d[\d,]*\.\d{2}\s*$', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'[\u2026]|\.{3}'), '')
      // "Apple Services >" is a link, "(Monthly) Inclusive of SST at 8%" is
      // the tax note printed after the plan name.
      .replaceAll(RegExp(r'\s*[>\u203a]+\s*$'), '')
      .replaceAll(RegExp(r'\s+inclusive of\b.*$', caseSensitive: false), '')
      .replaceAll(_spaces, ' ')
      .trim();
  name = name.replaceFirst(RegExp(r'[\s\-:,.]+$'), '').trim();
  if (name.length > 60) name = name.substring(0, 60).trim();
  final letters = RegExp(r'[A-Za-z]').allMatches(name).length;
  return letters >= 2 ? name : null;
}

/// Labels that are followed by what was bought, most telling first.
const List<String> _productLabels = [
  r'^products?(?:\s*name)?\b',
  r'^item\b(?!\s*(?:discount|total|subtotal|price|count))',
];

/// Labels that are followed by who was paid.
const List<String> _payeeLabels = [
  r'^merchant\b(?!\s*(?:location|ref|transaction|id|copy))',
  r'^pay to\b',
  r'^paid to\b',
  r'^transfer to\b',
  r'^recipient name\b',
  r'^recipient details$',
  r'^seller\b(?!\s*order)',
  r'^beneficiary(?: details)?\b',
  r'^order from\b',
  r'^sold by\b',
  r'^to$',
];

final RegExp _headerWords = RegExp(
  r'variation|price|qty|subtotal|no\.|description|quantity',
  caseSensitive: false,
);

String? _valueFor(List<String> lines, List<String> labels) {
  for (final source in labels) {
    final label = RegExp(source, caseSensitive: false);
    for (var index = 0; index < lines.length; index++) {
      final match = label.firstMatch(lines[index]);
      if (match == null) continue;
      var value = lines[index]
          .substring(match.end)
          .replaceFirst(RegExp(r'^[\s:\-]+'), '')
          .trim();
      if (value.isEmpty && index + 1 < lines.length) {
        value = lines[index + 1];
      }
      if (_headerWords.hasMatch(value)) continue;
      final name = _cleanName(value);
      if (name != null && !_isJunkName(name)) return name;
    }
  }
  return null;
}

bool _isJunkName(String name) {
  final lower = name.toLowerCase();
  return const ['details', 'successful', 'status', 'success'].contains(lower) ||
      RegExp(r'^[\d\s.,:/\-]+$').hasMatch(lower);
}

/// "2 x Spicy Chicken McDeluxe RM30.22" gives the item name.
final RegExp _itemRow = RegExp(
  r'^(\d{1,3})\s*[xX×]\s+(.+?)(?:\s+(?:RM|MYR)\s?\d[\d,]*\.\d{2})?$',
);

String? _paymentName(List<String> lines) {
  final items = <String>[];
  for (final line in lines) {
    final match = _itemRow.firstMatch(line);
    if (match == null) continue;
    final name = _cleanName(match.group(2));
    if (name != null) items.add(name);
  }
  if (items.length == 1) return items.single;

  final product = _valueFor(lines, _productLabels);
  if (product != null) return product;

  final payee = _valueFor(lines, _payeeLabels);
  if (items.length > 1) {
    return payee ?? '${items.first} and ${items.length - 1} more';
  }
  return payee;
}

/// Who a transfer was sent to. A shop ("Merchant", "Seller") is not here: it
/// says what was bought from whom, so it stays the name.
const List<String> _transferLabels = [
  r'^pay to\b',
  r'^paid to\b',
  r'^transfer to\b',
  r'^recipient name\b',
  r'^recipient details$',
  r'^beneficiary(?: details)?\b',
  r'^to$',
];

String? _payeeOf(List<String> lines) => _valueFor(lines, _transferLabels);

/// Words the recogniser drops a letter from in printed Malay forms.
const Map<String, String> _malayRepairs = <String, String>{
  'perkhdmatan': 'perkhidmatan',
  'perkhidmatn': 'perkhidmatan',
  'kesihtan': 'kesihatan',
  'pergigan': 'pergigian',
};

const Set<String> _smallWords = <String>{'dan', 'and', 'of', 'the', 'for'};

String _titleCase(String text) {
  final words = text.trim().split(RegExp(r'\s+'));
  return [
    for (var i = 0; i < words.length; i++)
      () {
        var word = words[i].toLowerCase();
        word = _malayRepairs[word] ?? word;
        if (i > 0 && _smallWords.contains(word)) return word;
        if (word.isEmpty) return word;
        return '${word[0].toUpperCase()}${word.substring(1)}';
      }(),
  ].join(' ');
}

/// Names of providers and slip headings that are never the shop.
const Set<String> _notAShop = <String>{
  'adaptis',
  'invoice',
  'receipt',
  'resit',
  'sale',
  'payment',
  'duitnow',
  'merchant copy',
  'customer copy',
  'copy',
};

/// A name for a document that is only one price and no list of items: a water
/// bill, a hospital or clinic slip, a card terminal slip. It is taken from
/// what the paper says it is, never guessed from the numbers. Null when the
/// paper gives nothing to go on.
String? plainPaymentName(List<String> rawLines) {
  final lines = [
    for (final line in rawLines)
      if (line.trim().isNotEmpty) line.replaceAll(_spaces, ' ').trim(),
  ];

  for (final line in lines) {
    // The title may share its line with the logo text ("SAMB BIL AIR").
    final bill = RegExp(
      r'\b(bil|bill)\s+(air|elektrik|api|telefon|internet|water|electricity|gas)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (bill != null) return _titleCase(bill.group(0)!);
  }

  // "RESIT BAYARAN" is followed by what was paid for, over one to three lines,
  // before the form fields start.
  for (var i = 0; i < lines.length; i++) {
    if (!RegExp(
      r'^(?:resit\s+bayaran|payment\s+receipt|official\s+receipt)$',
      caseSensitive: false,
    ).hasMatch(lines[i])) {
      continue;
    }
    final parts = <String>[];
    for (var next = i + 1; next < lines.length && parts.length < 3; next++) {
      final line = lines[next];
      if (RegExp(r'\d').hasMatch(line) ||
          RegExp(
            r'\b(?:no\.?|tarikh|date|nama|name)\b',
            caseSensitive: false,
          ).hasMatch(line)) {
        break;
      }
      parts.add(line);
    }
    final name = parts.join(' ').trim();
    if (RegExp(r'[A-Za-z]{3}').hasMatch(name)) return _titleCase(name);
  }

  // A card or DuitNow terminal slip: the shop is the first heading in capitals
  // that is not the terminal company.
  final text = lines.join('\n').toLowerCase();
  if (RegExp(r'terminal id|merchant copy|customer copy').hasMatch(text)) {
    for (final line in lines.take(8)) {
      if (!RegExp(r"^[A-Z][A-Z0-9 &'\-.]{2,}$").hasMatch(line)) continue;
      if (_notAShop.contains(line.toLowerCase())) continue;
      return _titleCase(line);
    }
  }
  return null;
}

// ------------------------------------------------------------------ payment

ScannedDocument _parsePayment(
  List<String> lines,
  List<String> references,
  DateTime today,
  double? mainPrice,
) {
  final amount =
      _rankedAmount(lines, _paidAmountLabels) ??
      mainPrice ??
      _bareTopAmount(lines);
  final date = _bestDate(_findDates(lines, today));

  return ScannedDocument(
    kind: DocumentKind.payment,
    name: _paymentName(lines) ?? plainPaymentName(lines),
    payee: _payeeOf(lines),
    amount: amount,
    date: date?.date,
    hasTime: date?.hasTime ?? false,
    references: references,
    notes: [
      if (amount == null) DocumentNote.amountMissing,
      if (date == null) DocumentNote.dateMissing,
      if (date != null && date.yearAssumed) DocumentNote.yearAssumed,
    ],
  );
}

// ---------------------------------------------------------------- instalment

class _Part {
  _Part(
    this.number,
    this.total,
    this.paid,
    this.amount,
    this.due,
    this.name, {
    this.yearAssumed = false,
  });
  final int number;
  final int total;

  /// True for "Paid", false for "Unpaid", null when the screen says neither.
  final bool? paid;
  final double? amount;
  DateTime? due;
  final String? name;

  /// The due date was printed without a year ("Due date Jan 10").
  bool yearAssumed;
}

/// "[2/12]" or "2/3 installment": a row of a payment plan.
final RegExp _partRow = RegExp(
  r'\[\s*(\d{1,2})\s*/\s*(\d{1,2})\s*\]|'
  r'^(\d{1,2})\s*/\s*(\d{1,2})\s+instal{1,2}ments?',
  caseSensitive: false,
);

int _partNumber(Match match) => int.parse(match.group(1) ?? match.group(3)!);
int _partTotal(Match match) => int.parse(match.group(2) ?? match.group(4)!);

ScannedDocument _parseInstalment(
  List<String> lines,
  List<String> references,
  DateTime today,
) {
  final parts = <_Part>[];
  for (var index = 0; index < lines.length; index++) {
    final match = _partRow.firstMatch(lines[index]);
    if (match == null) continue;
    final lower = lines[index].toLowerCase();
    final bool? paid = lower.contains('unpaid')
        ? false
        : lower.contains('paid')
        ? true
        : null;

    var amount = _lastMoney(lines[index]);
    var dueHit = _dateOnLine(lines[index], today);
    DateTime? due = dueHit?.date;
    // The amount and the due date can be on the next line or two.
    for (
      var next = index + 1;
      next < lines.length &&
          next <= index + 2 &&
          (amount == null || due == null);
      next++
    ) {
      if (_partRow.hasMatch(lines[next])) break;
      amount ??= _lastMoney(lines[next]);
      if (due == null) {
        dueHit = _dateOnLine(lines[next], today);
        due = dueHit?.date;
      }
    }

    final tail = lines[index]
        .substring(match.end)
        .replaceAll(RegExp(r'(?:un)?paid', caseSensitive: false), '');
    parts.add(
      _Part(
        _partNumber(match),
        _partTotal(match),
        paid,
        amount,
        due,
        _cleanName(tail),
        yearAssumed: dueHit?.yearAssumed ?? false,
      ),
    );
  }

  // A statement that prints one "Due date" for the part it shows.
  final dueLine = lines.indexWhere(
    (line) => RegExp(r'^due date', caseSensitive: false).hasMatch(line),
  );
  final statementDue = dueLine < 0
      ? null
      : _dateOnLine(lines[dueLine], today)?.date ??
            (dueLine + 1 < lines.length
                ? _dateOnLine(lines[dueLine + 1], today)?.date
                : null);
  if (parts.length == 1 && statementDue != null) {
    parts.single.due = statementDue;
  }

  // A plan that prints "Due date Jan 10" with no year: the first due date is
  // the next such day after the plan was made, and each later one the next
  // after the one before it (Jan, Feb, Mar of the year after December).
  final assumed = parts.any((part) => part.yearAssumed && part.due != null);
  if (assumed) {
    final dated = _findDates(
      lines,
      today,
    ).where((hit) => !hit.yearAssumed).map((hit) => hit.date).toList()..sort();
    var previous = dated.isEmpty ? today : dated.first;
    final inOrder = [...parts]..sort((a, b) => a.number.compareTo(b.number));
    for (final part in inOrder) {
      final due = part.due;
      if (due == null) continue;
      if (!part.yearAssumed) {
        previous = due;
        continue;
      }
      var candidate = DateTime(previous.year, due.month, due.day);
      if (candidate.isBefore(previous)) {
        candidate = DateTime(previous.year + 1, due.month, due.day);
      }
      part.due = candidate;
      previous = candidate;
    }
  }

  final amounts = <int, int>{};
  for (final part in parts) {
    final cents = part.amount == null ? null : (part.amount! * 100).round();
    if (cents != null) amounts[cents] = (amounts[cents] ?? 0) + 1;
  }
  double? monthly;
  if (amounts.isNotEmpty) {
    final top = amounts.entries.reduce((a, b) => b.value > a.value ? b : a);
    monthly = top.key / 100;
  }
  monthly ??= _rankedAmount(lines, const [
    (3, ['amount due', 'monthly payment', 'ansuran bulanan']),
  ]);

  var count = parts.isEmpty
      ? 0
      : parts.map((part) => part.total).reduce((a, b) => a > b ? a : b);
  final period = RegExp(
    r'period\D{0,6}(\d{1,3})',
    caseSensitive: false,
  ).firstMatch(lines.join('\n'));
  if (count == 0 && period != null) count = int.parse(period.group(1)!);

  _Part? first;
  var skippedPaid = false;
  if (parts.isNotEmpty) {
    final sorted = [...parts]..sort((a, b) => a.number.compareTo(b.number));
    first = sorted.firstWhere(
      (part) => part.paid == false,
      orElse: () => sorted.firstWhere(
        (part) => part.paid == null,
        orElse: () => sorted.last,
      ),
    );
    skippedPaid = sorted.any(
      (part) => part.paid == true && part.number < first!.number,
    );
  }

  // The last part that is paid, and the day "Last Paid On" says it was paid.
  // Earlier paid parts have no date of their own, so they are not offered.
  PaidPart? paidPart;
  final paidParts = parts.where((part) => part.paid == true).toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  if (paidParts.isNotEmpty) {
    final paidLine = lines.indexWhere(
      (line) => RegExp(r'last paid on', caseSensitive: false).hasMatch(line),
    );
    final hit = paidLine < 0
        ? null
        : _dateOnLine(lines[paidLine], today) ??
              (paidLine + 1 < lines.length
                  ? _dateOnLine(lines[paidLine + 1], today)
                  : null);
    if (hit != null && !hit.date.isAfter(today)) {
      final last = paidParts.last;
      paidPart = PaidPart(
        number: last.number,
        total: last.total,
        amount: last.amount,
        paidOn: DateTime(hit.date.year, hit.date.month, hit.date.day),
      );
    }
  }

  DateTime? start = first?.due;
  DateTime? end;
  var estimated = false;
  if (first != null && start != null && count > 0) {
    final last = parts.where(
      (part) => part.number == count && part.due != null,
    );
    if (last.isNotEmpty) {
      end = last.first.due;
    } else {
      end = addMonths(start, count - first.number);
      estimated = true;
    }
  }
  if (end != null && start != null && end.isBefore(start)) end = null;

  var rounding = false;
  if (monthly != null) {
    for (final part in parts) {
      final value = part.amount;
      if (value != null && (value - monthly).abs() > 0.004) rounding = true;
    }
  }

  final name =
      _valueFor(lines, const [
        r'^products?(?:\s*name)?\b',
        r'^order details\s+(?=\S)',
      ]) ??
      parts.map((part) => part.name).whereType<String>().firstOrNull ??
      'Instalment';

  return ScannedDocument(
    kind: DocumentKind.instalment,
    name: name,
    amount: monthly,
    date: start,
    endDate: end,
    references: references,
    notes: [
      if (monthly == null) DocumentNote.amountMissing,
      if (start == null) DocumentNote.dateMissing,
      if (estimated) DocumentNote.endEstimated,
      if (rounding) DocumentNote.roundingIgnored,
      if (skippedPaid) DocumentNote.startFromUnpaid,
      if (paidParts.length > 1) DocumentNote.earlierPaidSkipped,
      if (assumed) DocumentNote.yearAssumed,
    ],
    paidPart: paidPart,
  );
}

// --------------------------------------------------------------------- bill

const Map<String, String> _providers = {
  r'tenaga nasional|\btnb\b|mytnb': 'TNB electricity bill',
  r'air selangor|syabas|\bsaj\b|\bpba\b|air kelantan|air melaka': 'Water bill',
  r'indah water|\biwk\b': 'Sewerage bill',
  r'unifi|telekom malaysia|\btm\b': 'Unifi bill',
  r'maxis': 'Maxis bill',
  r'celcomdigi|celcom|\bdigi\b': 'CelcomDigi bill',
  r'u mobile|umobile': 'U Mobile bill',
  r'astro': 'Astro bill',
  r'ptptn': 'PTPTN',
};

String? _providerName(List<String> lines) {
  final text = lines.join('\n').toLowerCase();
  for (final entry in _providers.entries) {
    if (RegExp(entry.key).hasMatch(text)) return entry.value;
  }
  return null;
}

const List<(int, List<String>)> _billAmountLabels = [
  (
    3,
    [
      'jumlah perlu dibayar',
      'amount due',
      'amount payable',
      'total statement',
      'monthly payment',
      'ansuran bulanan',
      'bayaran bulanan',
    ],
  ),
];

const List<String> _dueDateLabels = [
  'due date',
  'tarikh bayaran akhir',
  'tarikh akhir bayaran',
  'payment due',
  'bayar sebelum',
  'tarikh mula',
  'start date',
  'first payment',
];

ScannedDocument _parseBill(
  List<String> lines,
  List<String> references,
  DateTime today,
  double? mainPrice,
) {
  final amount =
      _rankedAmount(lines, _billAmountLabels, skipNotPaid: false) ?? mainPrice;

  DateTime? due;
  for (var index = 0; index < lines.length && due == null; index++) {
    final lower = lines[index].toLowerCase();
    if (!_dueDateLabels.any(lower.contains)) continue;
    due =
        _dateOnLine(lines[index], today)?.date ??
        (index + 1 < lines.length
            ? _dateOnLine(lines[index + 1], today)?.date
            : null);
  }

  DateTime? end;
  final tenure = RegExp(
    r'(?:tempoh|tenure|bilangan bulan|jumlah bulan)\D{0,14}(\d{1,3})',
    caseSensitive: false,
  ).firstMatch(lines.join('\n'));
  if (tenure != null && due != null) {
    final months = int.parse(tenure.group(1)!);
    if (months > 1) end = addMonths(due, months - 1);
  }

  return ScannedDocument(
    kind: DocumentKind.bill,
    name: _providerName(lines),
    amount: amount,
    date: due,
    endDate: end,
    references: references,
    notes: [
      if (amount == null) DocumentNote.amountMissing,
      if (due == null) DocumentNote.dateMissing,
    ],
  );
}

// ------------------------------------------------------------- subscription

ScannedDocument _parseSubscription(
  List<String> lines,
  List<String> references,
  DateTime today,
) {
  var amount = _rankedAmount(lines, _paidAmountLabels);
  if (amount == null) {
    // An App Store invoice has no "Total" label: the largest amount is the
    // price, the others are the tax and the part before tax.
    for (final line in lines) {
      final value = _lastMoney(line);
      if (value != null && (amount == null || value > amount)) amount = value;
    }
  }

  final renews = lines.indexWhere(
    (line) => line.toLowerCase().startsWith('renews'),
  );
  String? name;
  if (renews > 0) {
    name = _cleanName(
      lines[renews - 1]
          .replaceAll(
            RegExp(
              r'[-–]?\s*\((?:monthly|bulanan)\)|[-–]\s*monthly',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll(RegExp(r'\s*\(\s*\)'), ''),
    );
  }

  // No "Renews" row: the app is named on the line under the Apple account.
  if (name == null) {
    final account = lines.indexWhere(
      (line) => line.toLowerCase().startsWith('apple account'),
    );
    if (account >= 0 && account + 1 < lines.length) {
      name = _cleanName(lines[account + 1]);
    }
  }

  final date = _bestDate(
    _findDates(lines, today).where((hit) => hit.rank >= 2).toList(),
  );

  return ScannedDocument(
    kind: DocumentKind.subscription,
    name: name,
    amount: amount,
    date: date?.date,
    references: references,
    notes: [
      if (amount == null) DocumentNote.amountMissing,
      if (date == null) DocumentNote.dateMissing,
    ],
  );
}
