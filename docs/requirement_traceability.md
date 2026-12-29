# Requirement traceability

Personal Shopping Tracker Mobile Application for UiTM Jasin Students
Flutter + Firebase (Authentication, Cloud Firestore), Android.

Baseline documents: the FYP report (Chapters 1 to 3), the SRS v1.2 (UCD001 to
UCD024), the SDD v1.0, the use case diagram and the domain class diagram.

Last updated: 2026-11-24.

---

## 1. Verification status

| Check | Result |
| --- | --- |
| `flutter analyze` | No issues found |
| `flutter test` | 149 tests pass |
| Firestore rules test (`test/firestore_rules/`) | 58 checks pass (run 2026-11-25 in the local emulator) |
| Data audit rules (`tools/firestore_audit/`, `node --test`) | 22 tests pass; the audit itself has not been run against the live project |
| OCR parser self-check (`dart run lib/ocr/receipt_parser_check.dart`) | 24 assertions pass |
| `flutter build apk --debug` | Builds successfully |

---

## 2. Use case traceability

Status values: **Done** means the use case is implemented as specified, apart
from the approved deviations in section 4.

| Use case | Status | Implementation files |
| --- | --- | --- |
| UCD001 Login | Done | `lib/auth/login_page.dart`, `lib/auth/auth_service.dart`, `lib/auth/auth_gate.dart`, `lib/main.dart` |
| UCD002 Create Account | Done | `lib/auth/register_page.dart`, `lib/auth/auth_service.dart`, `lib/services/profile_service.dart` |
| UCD003 View Account | Done | `lib/profile/profile_page.dart`, `lib/services/profile_service.dart`, `lib/models/user_profile.dart` |
| UCD004 Update Account | Done | `lib/profile/profile_page.dart`, `lib/profile/profile_update_sheets.dart` |
| UCD005 Delete Account | Done | `lib/profile/delete_account_flow.dart`, `lib/profile/account_deletion_service.dart` |
| UCD006 Create Expense | Done | `lib/add_expense_page.dart`, `lib/services/expense_service.dart`, `lib/models/expense.dart` |
| UCD007 Scan Receipt | Done | `lib/ocr/receipt_scan_page.dart`, `lib/ocr/mlkit_ocr_service.dart`, `lib/ocr/receipt_parser.dart`, `lib/ocr/category_keywords.dart`, `lib/ocr/ocr_service.dart` |
| UCD008 View Expense | Done | `lib/expense_list_page.dart`, `lib/expense_detail_page.dart`, `lib/services/expense_service.dart` |
| UCD009 Update Expense | Done | `lib/add_expense_page.dart`, `lib/services/expense_service.dart` |
| UCD010 Delete Expense | Done | `lib/expense_list_page.dart`, `lib/services/expense_service.dart` |
| UCD011 Create Category | Done | `lib/admin/admin_category_page.dart`, `lib/admin/category_form_sheet.dart`, `lib/admin/category_icon_picker.dart`, `lib/services/category_service.dart` |
| UCD012 View Category | Done | `lib/admin/admin_category_page.dart`, `lib/admin/category_detail_sheet.dart` |
| UCD013 Update Category | Done | `lib/admin/category_form_sheet.dart`, `lib/services/category_service.dart` |
| UCD014 Delete Category | Done, with a residual risk (section 4.6) | `lib/admin/admin_category_page.dart`, `lib/services/category_service.dart`, `firestore.rules` |
| UCD015 Create Budget | Done | `lib/budget_page.dart`, `lib/services/budget_service.dart`, `lib/models/budget.dart` |
| UCD016 View Budget | Done | `lib/main.dart`, `lib/budget_page.dart`, `lib/models/budget.dart` |
| UCD017 Update Budget | Done | `lib/budget_page.dart`, `lib/services/budget_service.dart` |
| UCD018 Delete Budget | Done | `lib/budget_page.dart`, `lib/services/budget_service.dart` |
| UCD019 Receive Budget Alert | Done, as an on-device alert (section 4.1) | `lib/services/budget_alert_service.dart`, `lib/notifications/local_push_notification_service.dart`, `lib/notifications/notifications_page.dart`, `lib/notifications/notification_bootstrap.dart`, `lib/services/notification_service.dart`, `lib/models/app_notification.dart` |
| UCD020 Check Purchase Budget | Done | `lib/budget_check_page.dart`, `lib/shopping/shopping_list_screen.dart`, `lib/models/shopping_list.dart` |
| UCD021 Add Shopping Item List | Done | `lib/shopping/shopping_item_editor.dart`, `lib/shopping/shopping_list_screen.dart`, `lib/services/shopping_list_service.dart` |
| UCD022 Update Shopping Item List | Done | `lib/shopping/shopping_item_editor.dart`, `lib/services/shopping_list_service.dart` |
| UCD023 Delete Shopping Item List | Done | `lib/shopping/shopping_list_screen.dart`, `lib/services/shopping_list_service.dart` |
| UCD024 View Reports | Done | `lib/reports_page.dart`, `lib/models/budget.dart`, `lib/models/expense.dart` |

### Supporting components

| Component | Purpose |
| --- | --- |
| `lib/app_routes.dart` | Single named-route table for every screen reached from a dashboard |
| `lib/models/budget.dart` | `SpendingStatus`, the one Safe / Warning / Exceeded rule, and `BudgetRange.forPeriodOffset` |
| `lib/models/app_category.dart` | `Category` plus the 13 seeded defaults and the fixed icon table |
| `lib/services/push_notification_service.dart` | Contract plus the registry the notification implementation plugs into |
| `firestore.rules` | Access control, proven by `test/firestore_rules/` |

---

## 3. Approved decisions

Recorded on 2026-11-10. These supersede the conflicts listed in earlier
versions of this document.

1. **Default categories:** 13 entries are kept, including `Accommodation`. The
   SRS figure of 12 is to be corrected.
2. **Shopping-list persistence:** the list follows the DCD and SDD and lives in
   `shoppingLists/{studentId}` with an `items` subcollection. This reverses the
   earlier decision to keep it in memory.
3. **Category ownership:** categories are managed by the administrator only.
4. **Quantity and note:** expenses carry `quantity` (default 1) and `note`, and
   every total is `price x quantity`.
5. **Category identifiers:** `categories` document IDs reuse the original slugs
   (`food-beverages`, ...), so expenses recorded before the catalogue existed
   keep a valid `categoryId`.
6. **Platform:** Android only, tested on an Android Studio emulator with Google
   Play. No iOS configuration is included and no iOS testing is claimed.
7. **Account deletion:** a Google account has no password, so deletion
   re-authenticates through Google.
8. **Admin provisioning:** the system has one administrator, whose role is set
   by hand in the Firebase Console. The administrator only manages the
   categories and their own account, so the app has no screen for creating
   another admin.
9. **UCD014 in-use check:** the administrator may run a list query against
   `expenses` that returns at most one document. See section 4.6.

---

## 4. Deviations from the SRS and SDD

### 4.1 On-device notifications instead of push notifications

The SRS and SDD describe Firebase Cloud Messaging. Sending a push from a server
requires Cloud Functions and therefore the paid Blaze plan, which is out of
scope for this project.

**Implemented instead:** `flutter_local_notifications` raises the alert on the
device at the moment the expense is saved, and the alert is also stored in the
`notifications` collection so it can be read later on the Notifications page.
The student sees the same thing: a notification in the tray plus a record in
the app. Only the delivery mechanism differs.

Affected: SDD 2.1, 2.2, 4.1 (`PushNotificationService`), SRS UCD019.

**Alert frequency (UCD019).** There is no once-per-level-per-period check. Every
Save of an expense (manual, edited or receipt) whose resulting spending is
Warning or Exceeded raises exactly one notification per Save action, so a
receipt with many lines still raises one. Safe never notifies, and Check
Purchase Budget never notifies. The permission is requested at app start, not
only when the Notifications page opens.

**Receipt reconciliation (UCD007).** Discount, Voucher and shipping lines are
no longer dropped or mistaken for items. Discount, Voucher and shipping
discount are read as negative values; Voucher is kept as its own negative line,
separate from Discount. A shipping fee and a shipping discount are summed, so
they cancel. The review screen shows items total, adjustments, the calculated
total, the Total Paid read from the receipt and the difference before saving.
A difference is a warning only and does not block Save. Adjustment lines are
never saved as expenses, so saved expenses still hold the item prices.
Implemented in `lib/ocr/receipt_parser.dart`, `lib/ocr/ocr_service.dart` and
`lib/ocr/receipt_scan_page.dart`.

### 4.2 Receipt and profile photos are stored in Firestore, not Cloud Storage

**Profile photos (added 2026-11-24).** Students and administrators can take,
choose or remove a profile photo on the account page. Cloud Storage is not
available, so the photo is scaled to at most 512 pixels by the image picker and
saved as a base64 JPEG in `users/{uid}.profileImageBase64`, capped at 500 KB
before encoding so the document stays far below Firestore's 1 MiB limit. The
existing Firestore rules already allow it (the owner may update their own
profile while the role is unchanged).
Implemented in `lib/profile/profile_photo_flow.dart`,
`lib/widgets/profile_avatar.dart` and `ProfileService.updateProfileImage`.

**Receipt photos (added 2026-11-25).** The photo of a scanned receipt is now
kept so a student can open the receipt an expense came from. On Save, the
photo is read by ML Kit as before, then shrunk (longest side 1280 px, JPEG,
at most 600 KB, smaller steps if needed) and stored as base64 in
`receipts/{id}` with `{studentId, imageBase64, createdAt}`. Every expense
created from that receipt carries `receiptId`, so one photo serves all its
lines. The expense details screen shows the photo; a tap opens it full screen
with pinch to zoom. The photo is kept in its own collection so the expense
list never downloads photos.

* If the photo cannot be stored, the expenses are still saved and the student
  is told. If the expenses cannot be saved, the photo is removed again.
* Deleting the last expense that uses a photo deletes the photo; deleting the
  account deletes all of the student's photos.
* Expenses scanned before this change have no photo, and the details screen
  says so.
* `firestore.rules`: only the owner can read, list, create or delete a photo;
  it cannot be edited, the size is capped, and an administrator has no access.
  Rules must be republished.
* Implemented in `lib/services/receipt_image.dart`,
  `lib/services/receipt_service.dart`, `lib/widgets/receipt_photo_card.dart`,
  `ExpenseService` and `lib/ocr/receipt_scan_page.dart`.

**Removed fields (2026-11-25).** Fields the app wrote but never read were
removed from the code and from the live database: `users.profileImageUrl`,
`expenses.receiptImageUrl` and shopping-list item `imageUrl` (always null,
since photos are stored as base64 instead of in Cloud Storage), item `listId`
(a copy of the parent document ID), `users/{uid}/settings/budget.activePeriod`
(only `activeBudgetId` is used), and the shopping list's `totalAmount`,
`remainingBudget` and `budgetStatus` (the screen always recomputes them from
the items and the active budget). Shopping-list item images are not stored.

The SDD stores images in Firebase Cloud Storage. Cloud Storage requires the
Blaze plan on this project, so every image is kept in Firestore instead.

Affected: SDD tables 3.1, 3.4, 3.7, and `StorageService` in SDD 4.1, which is
not implemented.

### 4.3 Thirteen default categories, not twelve

SRS UCD011 note 1 lists 12 default categories. The application ships 13: the
same 12 plus `Accommodation`, which was already in the expense dropdown before
the catalogue existed. Keeping it avoids orphaning expenses already recorded
against it. The SRS figure should be updated to 13.

### 4.4 The shopping list is persistent, not discarded

The FYP report describes the pre-purchase list as temporary and discarded when
the screen closes. The DCD and SDD model it as stored data. The stored model
was chosen, so the on-screen wording changed from promising the list is
discarded to stating that it is saved and that no item in it is recorded as an
expense. Items still never reach `expenses` and never change the budget.

### 4.5 User-facing messages that SRS v1.2 does not specify

Eight messages were needed to complete the approved flows. They should be added
to the SRS before submission.

| Message | Use case | Why it was needed |
| --- | --- | --- |
| `Current password is incorrect.` | UCD004 | Re-authentication precedes a password change; the SRS gives no wording for a wrong current password. |
| `Enter your current password.` | UCD004 | Validation for the re-authentication field. |
| `The new passwords do not match.` | UCD004 | The form confirms the new password. |
| `Please choose the Google account you are deleting. Account not deleted.` | UCD005 | Google re-authentication can return a different account than the one being deleted. |
| `Please select a category` | UCD007 | A receipt line whose keyword matched nothing has no category; the SRS only says the field is left unselected. |
| `Add at least one item before saving.` | UCD007 | Every extracted row can be removed during review. |
| `N default categories added.` | UCD011 | Feedback for the first-time seeding, which the SRS does not describe. |
| `No expenses match your filters.` | UCD008 | The SRS only covers an empty expense list, not an empty filter result. |

### 4.6 Residual risk in the UCD014 in-use check

UCD014 requires the administrator to check whether a category is still used by
an expense, while SRS 2.3 states the administrator cannot view student expense
records. The approved compromise allows a list query against `expenses` that
returns at most one document.

**Verified platform limitation:** Firestore security rules can enforce
`request.query.limit` but cannot inspect a query's `where()` filters. The
`categoryId` filter is therefore applied by
`CategoryService.isCategoryInUse()`, not by the rules, and an administrator
could retrieve one arbitrary expense document at a time. Reading an expense by
ID, and reading budgets, shopping lists and student profiles, all stay denied,
and no admin screen displays expense data. The `PROBE` case in
`test/firestore_rules/rules_test.mjs` documents the gap.

Closing it completely would require keeping the category usage count outside
the `expenses` collection.

### 4.7 Usernames and forgotten password (added 2026-11-24)

Not in the SRS. Added at the project owner's request.

* **Username.** A student chooses a username when registering (3 to 20
  characters: letters, numbers, dots, underscores; not case sensitive). Login
  and "Forgotten password?" accept a username or an email address. Firebase
  Authentication only knows email addresses, so `usernames/{name}` maps a name
  to `{uid, email}`; the app reads it to find the email, then signs in as usual.
  Accounts made before this, and Google accounts, have no username until they
  set one under My Account. The name is held in `users/{uid}.username` and freed
  when the account is deleted.
* **Privacy trade-off.** The lookup must work before signing in, so
  `firestore.rules` lets anyone `get` one `usernames` document. `list` is denied,
  so names cannot be enumerated, but anyone who already knows a username can read
  the email address behind it. Writes are limited to the signed-in owner, with
  their own uid and email. The login and reset screens give the same answer for
  an unknown username as for a wrong password.
* **Forgotten password.** Find your account (username or email) then Check your
  email. Firebase emails a reset *link*; a typed 6-digit code would need Cloud
  Functions and the Blaze plan, which is out of scope.
* **Email verification.** A student who registers with email and password gets a
  verification email and sees "Verify your email" until the link is opened; the
  page checks by itself every 3 seconds and offers a resend (60 second
  countdown), "Wrong email address? Start again" (removes the unverified
  account, profile and username) and Sign out. This stops an address that does
  not exist, or is mistyped, from becoming a working account that someone else
  could later claim by creating that address. Only accounts created after this
  change carry `users/{uid}.emailVerificationRequired: true`; older accounts,
  Google accounts and the administrator are never locked out. The gate is in
  the app (`AuthGate`), not in the Firestore rules, so it does not stop someone
  who calls Firestore directly with their own unverified account. Enforcing it
  in the rules would lock out every existing unverified account.

Implemented in `lib/utils/username.dart`, `lib/auth/auth_service.dart`,
`lib/auth/forgot_password_page.dart`, `lib/auth/verify_email_page.dart`,
`lib/auth/auth_gate.dart`, `lib/auth/register_page.dart`,
`lib/profile/profile_update_sheets.dart` and `ProfileService`.
`firestore.rules` must be republished: until it is, registering and logging in
by username fail with "permission-denied" because the live project still has
the older rules.

### 4.8 Not implemented, and out of scope by agreement

Barcode scanning and a product database (FYP report section 1.5), integration
with online banking or e-wallet services, and advanced financial analytics.
These are excluded by the project scope in SRS 1.2.

---

## 5. Firebase setup required before testing

See `docs/admin_setup.md` for the steps: publish `firestore.rules`, register
the debug SHA-1 fingerprint for Google Sign-In, and grant the admin role by
hand in the Firebase Console.
