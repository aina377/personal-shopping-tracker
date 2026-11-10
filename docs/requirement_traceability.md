# FYP Requirement Traceability and Initial Audit

## Reference baseline

- **FYP report:** `fyp_thesis.pdf`, Chapter 1 (especially Sections 1.3 to 1.5).
- **UCD:** `yangni_fyp-ucd.drawio.png`.
- **DCD:** `yangni_DCD_FYP.drawio.png`.

The application is a Flutter/Firebase mobile application for **UiTM Jasin
students**. Its approved scope is personal shopping-expense tracking, budgeting,
alerts, basic reports, receipt/price information extraction, and a temporary
pre-purchase budget check. It explicitly excludes banking/e-wallet integration
and advanced financial analytics.

## Requirements map

| Requirement or use case | Relevant UCD use case | Relevant DCD class / relationship | Existing source files | Status | Required action |
| --- | --- | --- | --- | --- | --- |
| Authenticate and create an account | Login; Create Account | `Student` / `Admin` | `lib/auth/*` | Partially completed | Firebase Auth supports email/password and Google sign-in. Create the documented student profile only after the role/profile decision below; do not store passwords in Firestore. |
| View, update, delete account | View Account; Update Account; Delete Account | `Student` / `Admin` | `lib/auth/*`, `lib/main.dart` | Missing | Needs profile persistence, account screen, and a safe account-deletion workflow. Defer until actor/role rules are resolved. |
| Record a manual expense with item, price, category, and automatic timestamp | Create Expense | `Expense` (`studentId`, `categoryId`, `itemName`, `price`, `dateTime`, `createdAt`, `updatedAt`) belongs to `Category` | `lib/add_expense_page.dart`, `lib/models/expense.dart` | Partially completed | Manual entry now writes DCD-aligned ownership, quantity, timestamps, source, and category name. `categoryId` remains deferred pending the category ownership conflict. |
| View, update, delete expenses | View Expense; Update Expense; Delete Expense | `Student` creates 0..* `Expense`; `Expense` belongs to one `Category` | `lib/main.dart`, `lib/add_expense_page.dart`, `lib/expense_list_page.dart` | Partially completed | An authenticated student can now view, edit, and delete only their own queried expenses. Category-ID migration remains deferred pending the documented conflict. |
| Scan/upload receipt and extract item, price, date; assign category | Scan Receipt extends Create Expense | `Expense.receiptImageUrl`, `Expense.source` | No implementation | Missing | Requires an approved OCR/image-storage implementation and category-keyword rules. Do not represent a failed scan as an actual expense. |
| Maintain categories | Create/View/Update/Delete Category | `Admin` manages 0..* `Category`; `Expense` belongs to `Category` | Hard-coded labels in `lib/add_expense_page.dart` | Partially completed | Keep the current dropdown temporarily. Do not introduce student or admin category CRUD until the conflict below is resolved. |
| Create, view, update, delete a weekly or monthly budget | Create/View/Update/Delete Budget | `Student` sets 0..* `Budget` (`amount`, `period`, `startDate`, `endDate`) | `lib/budget_page.dart`, `lib/models/budget.dart`, `lib/services/budget_service.dart` | Completed | Persisted current-period budgets support view, create, edit, and delete. Saving a target records its explicit active budget ID; without a selection, a sole active target remains readable, while multiple active targets are treated as ambiguous. |
| Show remaining budget and Safe/Warning/Exceeded status | Receive Budget Alert; View Budget | `Budget`; `ShoppingList` uses `Budget` | `lib/main.dart` | Completed | The dashboard now calculates spending inside the selected active weekly/monthly range and uses the documented three statuses. |
| Notify when approaching or exceeding a budget | Receive Budget Alert | `Student` receives 0..* `Notification` | Notification icon only | Missing | Requires a push-notification design and notification persistence/dispatch decision. It must only trigger on threshold transitions, not every dashboard refresh. |
| Check potential purchase(s) against the budget without recording an expense | Check Purchase Budget includes Add/Update/Delete Shopping Item List | `ShoppingList` contains 0..* `ShoppingListItem` and uses `Budget` | `lib/budget_check_page.dart` | Partially completed | The documented temporary list now supports manual add, view, update, delete, reset, and projected Safe/Warning/Exceeded feedback without Firestore writes. Image/barcode/OCR input awaits an approved OCR/product service. |
| View basic spending reports | View Reports | Derived from `Expense`, `Budget`, and `Category` | `lib/reports_page.dart` | Completed | Current budget-period (or current-month fallback) total, item count, remaining budget, and category summary are implemented; no advanced analytics were added. |
| Admin workflows | UCD associates an Admin with account/category-related use cases | `Admin` manages `Category` | No implementation | Missing | Requires a confirmed role model, admin creation process, and Firestore rules before implementation. |

## Firebase data alignment

Current `expenses/{expenseId}` documents contain `userId`, `itemName`, `price`,
`category`, and `date`. This does not yet fully match the DCD. New code should
use `studentId` as the authoritative ownership field, `dateTime` for the purchase
time, and `createdAt` / `updatedAt` metadata. During transition, reads may support
the legacy `userId` / `date` fields so existing student data stays visible.

The budget foundation will use `budgets/{budgetId}` with `studentId`, `amount`,
`period`, `startDate`, `endDate`, `createdAt`, and `updatedAt`, which directly
matches the DCD. The active budget is derived from the student's current period;
creating extra fields or a separate non-DCD budget class is unnecessary.

## Approved decisions (2026-11-10)

The conflicts previously listed here were resolved by the project owner. The
decisions below supersede the earlier entries, including the superseded
in-memory shopping-list decision.

1. **Default categories:** the catalogue keeps all **13** entries, including
   `Accommodation`. The SRS figure of 12 will be corrected instead of the code.
2. **Shopping-list persistence (supersedes the previous decision):** the
   temporary list now follows the DCD and SDD and is stored in Firestore as
   `shoppingLists/{studentId}` with an `items` subcollection. Items are still
   never recorded as expenses and never change the budget.
3. **Category ownership:** categories are managed by the **Admin only**, as in
   the SRS and SDD. Students only read the catalogue.
4. **Quantity and note:** expenses carry `quantity` (default 1) and `note`, and
   every total is `price x quantity`. Only the expense form shows a unit price.
5. **Category identifiers:** the `categories` documents reuse the existing
   slugs (`food-beverages`, ...) as document IDs, so expenses recorded before
   the catalogue existed keep a valid `categoryId`.
6. **Platform:** Android only, tested on an Android Studio emulator with Google
   Play. No iOS configuration is included and no iOS testing is claimed.
7. **Account deletion:** a Google account has no password, so deletion
   re-authenticates through Google instead.
8. **Admin provisioning:** the admin role is set by hand in the Firebase
   Console (`docs/admin_setup.md`). There is no admin registration screen.

### Technology decisions

| Area | Chosen | Consequence |
| --- | --- | --- |
| Budget alerts | `flutter_local_notifications` | On-device alerts, Spark plan, no Cloud Functions. Recorded as a documented deviation from the SRS wording "push notification". |
| OCR | `google_mlkit_text_recognition` | On-device, no cloud cost, matches the SDD. |
| Receipt images | Not uploaded | Cloud Storage is not enabled, so `receiptImageUrl` and `imageUrl` stay null. Documented deviation from SDD 3.4 and 3.7. |

## Resolved: UCD014 in-use check versus SRS 2.3 (2026-11-10)

Deleting a category must first check whether an expense still uses it
(SDD 5.3.2.5), while SRS 2.3 says the admin cannot view student expense
records. Approved resolution: option (a) with a restriction. An administrator
may run a list query against `expenses` that returns at most one document, and
may never read an expense by ID. Admin screens show only the yes or no result.

Verified limitation: `request.query.limit` is enforceable in security rules but
the `where()` filters of a query are not, so the `categoryId` filter lives in
`CategoryService.isCategoryInUse()` rather than in the rules. The rules are
covered by an automated emulator test in `test/firestore_rules/` (26 checks).

## Implementation status (2026-11-10)

Phase 1 (shared foundation) and phase 2 (features) are complete. The project
analyses cleanly, 14 Dart unit tests pass, 26 Firestore rules checks pass, the
OCR parser self-check passes, and a debug APK builds.

| Use case | Status |
| --- | --- |
| UCD001 Login | Done, now role aware |
| UCD002 Create Account | Done |
| UCD003 View Account | Done |
| UCD004 Update Account | Done |
| UCD005 Delete Account | Done, with Google re-authentication |
| UCD006 Create Expense | Done, with quantity and note |
| UCD007 Scan Receipt | Done, on-device OCR, no image upload |
| UCD008 View Expense | Partial: list and details exist, filters are outstanding |
| UCD009 Update Expense | Done |
| UCD010 Delete Expense | Done |
| UCD011 to UCD014 Categories | Done, admin only |
| UCD015 to UCD018 Budget | Done |
| UCD019 Receive Budget Alert | Done, on-device notification plus an in-app list |
| UCD020 to UCD023 Shopping list | Done, stored in Firestore |
| UCD024 View Reports | Partial: totals and category summary exist; the weekly/monthly selector and the category drill-down are outstanding |

## Messages introduced that are not in SRS v1.2

These were needed to make the approved flows usable and should be added to the
SRS before submission.

| Message | Use case | Reason |
| --- | --- | --- |
| `Current password is incorrect.` | UCD004 | Re-authentication is required before a password change, and the SRS gives no wording for a wrong current password. |
| `Enter your current password.` | UCD004 | Validation for the re-authentication field. |
| `The new passwords do not match.` | UCD004 | The change-password form confirms the new password. |
| `Please choose the Google account you are deleting. Account not deleted.` | UCD005 | Google re-authentication can return a different account than the one being deleted. |
| `Please select a category` | UCD007 | A receipt line whose keyword matched nothing has no category, and the SRS only says the field is left unselected. |
| `Add at least one item before saving.` | UCD007 | The review list can be emptied by removing every extracted row. |
| `N default categories added.` | UCD011 | Feedback for the first-time seeding, which the SRS does not describe. |

## Remaining backlog

1. UCD008: filter the expense list by date range and category.
2. UCD024: weekly and monthly selector, choosing another week or month, and
   tapping a category to list its expenses.
3. UCD006: suggest recently purchased items while typing an item name.
4. Optional: close the residual admin read access described above by keeping a
   category usage counter outside the `expenses` collection.
