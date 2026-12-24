/// Finds the code that names a product on a price tag or product label: the
/// barcode digits printed under the bars, or a labelled code such as
/// "SKU: AB12345" or "Item Code 0012345".
///
/// Two photos of the same product show the same code, which is how the
/// shopping list notices that an item was already added. It returns null when
/// it is not sure: a missing code only means the list falls back to comparing
/// names and prices.
library;

/// Labels that introduce a product code.
const String _labels =
    r'(?:sku|upc|ean|bar\s*code|item\s*(?:code|no\.?|number|#)|'
    r'product\s*(?:code|no\.?|number|id)|article\s*(?:code|no\.?|number)|'
    r'part\s*(?:no\.?|number)|plu|kod\s*(?:produk|barang|bar|item))';

final RegExp _labelled = RegExp(
  '\\b$_labels\\s*[:#\\-]?\\s*([A-Z0-9][A-Z0-9\\-/]{3,})',
  caseSensitive: false,
);

/// A barcode printed as digits only: 13 (EAN-13) or 12 (UPC-A), with the
/// spaces printed between the groups.
final RegExp _barcodeDigits = RegExp(r'^(?:\d[ ]?){11,12}\d$');

final RegExp _date = RegExp(r'^\d{1,2}[/\-]\d{1,2}[/\-]\d{2,4}$');

bool _usable(String value) {
  final letters = value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  return letters.length >= 5 &&
      RegExp(r'\d').hasMatch(letters) &&
      !_date.hasMatch(value);
}

String? findProductCode(List<String> lines) {
  for (final line in lines) {
    final value = _labelled.firstMatch(line)?.group(1);
    if (value != null && _usable(value)) return value;
  }
  for (final line in lines) {
    final text = line.trim();
    if (_barcodeDigits.hasMatch(text)) return text.replaceAll(' ', '');
  }
  return null;
}
