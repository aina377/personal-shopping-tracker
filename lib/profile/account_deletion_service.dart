import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../services/budget_service.dart';
import '../services/expense_service.dart';
import '../services/fixed_expense_service.dart';
import '../services/notification_service.dart';
import '../services/profile_service.dart';
import '../services/shopping_list_service.dart';

/// UCD005 messages taken from the SRS.
const String kIncorrectPasswordMessage =
    'Incorrect password. Account not deleted.';
const String kDeletionConnectionErrorMessage =
    'Connection error. Account could not be deleted. Please try again.';
const String kAccountDeletedMessage = 'Account deleted successfully.';

/// Raised with the exact message that has to be shown to the student, so the
/// user interface never has to translate Firebase error codes itself.
class AccountDeletionException implements Exception {
  const AccountDeletionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// UCD005. Re-authenticates the student, removes every document they own and
/// finally removes the Firebase Authentication user.
///
/// Navigation is deliberately not handled here: deleting the authentication
/// user makes the authentication state listener return the application to the
/// login page on its own.
class AccountDeletionService {
  AccountDeletionService({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
    ExpenseService? expenseService,
    FixedExpenseService? fixedExpenseService,
    BudgetService? budgetService,
    ShoppingListService? shoppingListService,
    NotificationService? notificationService,
    ProfileService? profileService,
  }) : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _expenseService = expenseService ?? ExpenseService(),
       // Not a plain initializing formal: the field is private and settable.
       // ignore: prefer_initializing_formals
       _fixedExpenseService = fixedExpenseService,
       _budgetService = budgetService ?? BudgetService(),
       _shoppingListService = shoppingListService ?? ShoppingListService(),
       _notificationService = notificationService ?? NotificationService(),
       _profileService = profileService ?? ProfileService();

  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  final ExpenseService _expenseService;

  /// Created when first needed, so a test that deletes an account without a
  /// Firebase connection does not have to supply one.
  FixedExpenseService? _fixedExpenseService;
  final BudgetService _budgetService;
  final ShoppingListService _shoppingListService;
  final NotificationService _notificationService;
  final ProfileService _profileService;

  Future<void>? _googleSignInInitialization;

  static const String passwordProviderId = 'password';

  /// A Google-only account has no password, so it cannot be re-authenticated
  /// with [EmailAuthProvider] and the password field must stay hidden.
  static bool hasPasswordProvider(User user) {
    return user.providerData.any(
      (provider) => provider.providerId == passwordProviderId,
    );
  }

  /// Re-authenticates with the current password and then deletes everything.
  ///
  /// Throws [AccountDeletionException] carrying the SRS message when the
  /// password is wrong or the network is unavailable.
  Future<void> deleteAccountWithPassword(String password) async {
    final user = _requireCurrentUser();
    final email = user.email;

    if (email == null || email.isEmpty) {
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    }

    await _reauthenticate(
      user,
      EmailAuthProvider.credential(email: email, password: password),
      isPasswordFlow: true,
    );
    await _deleteStudentData(user);
  }

  /// Re-authenticates through Google and then deletes everything.
  ///
  /// This path was approved by the project owner because an account created
  /// with Google Sign-In has no password to confirm.
  ///
  /// Returns false when the student dismissed the Google account chooser, in
  /// which case nothing has been deleted.
  Future<bool> deleteAccountWithGoogle() async {
    final user = _requireCurrentUser();
    final credential = await _googleCredential();

    if (credential == null) return false;

    await _reauthenticate(user, credential, isPasswordFlow: false);
    await _deleteStudentData(user);
    return true;
  }

  User _requireCurrentUser() {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    }
    return user;
  }

  Future<void> _reauthenticate(
    User user,
    AuthCredential credential, {
    required bool isPasswordFlow,
  }) async {
    try {
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      if (isPasswordFlow) {
        switch (error.code) {
          case 'wrong-password':
          case 'invalid-credential':
          case 'invalid-email':
          case 'user-mismatch':
            throw const AccountDeletionException(kIncorrectPasswordMessage);
        }
      } else if (error.code == 'user-mismatch') {
        throw const AccountDeletionException(
          'Please choose the Google account you are deleting. '
          'Account not deleted.',
        );
      }
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    } catch (_) {
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    }
  }

  Future<AuthCredential?> _googleCredential() async {
    try {
      await _ensureGoogleSignInInitialized();

      if (!_googleSignIn.supportsAuthenticate()) {
        throw const AccountDeletionException(
          'Google re-authentication is only available on supported mobile '
          'platforms.',
        );
      }

      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();
      final String? idToken = googleUser.authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        throw const AccountDeletionException(kDeletionConnectionErrorMessage);
      }

      return GoogleAuthProvider.credential(idToken: idToken);
    } on GoogleSignInException catch (error) {
      // A dismissed account chooser is a cancellation, not a failure.
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    }
  }

  /// Deletes the student's own documents before the authentication user, in
  /// the order required by UCD005: expenses, fixed expenses, budgets, shopping list,
  /// notifications, profile, then the Firebase Authentication user.
  Future<void> _deleteStudentData(User user) async {
    final uid = user.uid;

    try {
      await _expenseService.deleteExpensesForStudent(uid);
      _fixedExpenseService ??= FixedExpenseService();
      await _fixedExpenseService!.deleteFixedExpensesForStudent(uid);

      // BudgetService has no bulk delete, so the budgets are removed one by
      // one with the method that already exists.
      final settings = await _budgetService.fetchStudentBudgetSettings(uid);
      final budgets = await _budgetService.fetchStudentBudgets(uid);
      for (final budget in budgets) {
        await _budgetService.deleteBudget(budget, settings: settings);
      }

      await _shoppingListService.deleteListForStudent(uid);
      await _notificationService.deleteNotificationsForStudent(uid);
      await _profileService.deleteProfile(uid);

      await user.delete();
    } on AccountDeletionException {
      rethrow;
    } catch (_) {
      // Every remaining failure is reported with the single SRS message.
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    }

    await _signOutOfGoogle();
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    _googleSignInInitialization ??= _googleSignIn.initialize();

    try {
      await _googleSignInInitialization;
    } catch (_) {
      _googleSignInInitialization = null;
      throw const AccountDeletionException(kDeletionConnectionErrorMessage);
    }
  }

  Future<void> _signOutOfGoogle() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // The account is already deleted, so clearing the cached Google session
      // is best effort only.
    }
  }
}
