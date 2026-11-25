/// The exact user-facing strings the SRS specifies for the pre-purchase
/// shopping list (UCD020 - UCD023).
///
/// They live in one place so the screen, the editor sheet and any future
/// widget always report the documented wording.
abstract final class ShoppingMessages {
  /// UCD020: the list has no planned purchase yet.
  static const String emptyList = 'No potential purchases added yet.';

  /// UCD020: the budget, the spending or the list could not be read.
  static const String connectionError =
      'Connection error. Please check your internet connection and try again.';

  /// UCD021 / UCD022 validation.
  static const String itemNameRequired = 'Enter an item name';
  static const String priceRequired = 'Enter a valid price greater than RM 0';
  static const String quantityRequired = 'Enter a quantity of at least 1';

  /// UCD021 failure.
  static const String itemNotAdded =
      'Connection error. Item could not be added.';

  /// UCD022 failure.
  static const String itemNotUpdated =
      'Connection error. Item could not be updated.';

  /// UCD023 failure, used for a single delete and for "Reset".
  static const String itemNotRemoved =
      'Connection error. Item could not be removed.';

  /// UCD021 optional image input: OCR found the item but no price.
  static const String priceNotDetected =
      'Price could not be detected. Please enter the price manually.';
}
