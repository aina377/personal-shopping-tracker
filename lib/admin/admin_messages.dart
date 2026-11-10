/// User-facing messages for the admin category use cases.
///
/// The wording is taken verbatim from the SRS (UCD011 to UCD014) and is kept
/// in one place so every admin screen reports the same sentence.
class AdminMessages {
  const AdminMessages._();

  // ---- Shared validation (UCD011 and UCD013) ----------------------------
  static const String nameRequired = 'Category name is required.';
  static const String duplicateCategory = 'This category already exists.';

  // ---- UCD011 Create Category -------------------------------------------
  static const String createSuccess = 'Category created successfully!';
  static const String createFailure =
      'Connection error. Category could not be saved.';

  // ---- UCD012 View Category ---------------------------------------------
  static const String emptyCatalogue = 'No categories available.';
  static const String loadFailure =
      'Unable to load categories. Please try again.';

  // ---- UCD013 Update Category -------------------------------------------
  static const String updateSuccess = 'Category updated successfully!';
  static const String updateFailure =
      'Connection error. Category could not be updated.';

  // ---- UCD014 Delete Category -------------------------------------------
  static const String deleteConfirmation =
      'Are you sure you want to delete this category?';

  /// The in-use check answers yes or no only. No expense detail, count,
  /// student name or amount may ever be added to this message (SRS 2.3).
  static const String categoryInUse =
      'This category is used by existing expenses and cannot be deleted.';
  static const String deleteSuccess = 'Category deleted successfully.';
  static const String deleteFailure =
      'Connection error. Category could not be deleted.';

  // ---- Catalogue seeding (kept from phase 1) ----------------------------
  static const String seedFailure =
      'Connection error. Default categories could not be saved.';
}
