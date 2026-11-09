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

## Documentation conflicts and decisions required

1. **Category ownership conflict:** the UCD associates the Student with
   Create/View/Update/Delete Category, while the DCD says an Admin manages
   categories and each expense belongs to a category. The report only requires a
   category dropdown and does not identify the managing actor. Options are:
   (a) student-managed personal categories, (b) admin-managed shared categories,
   or (c) a fixed admin-provisioned catalogue. Category CRUD is deliberately not
   implemented until this is decided.
2. **Actor/scope ambiguity:** the FYP report scopes the application to UiTM Jasin
   students, but the UCD/DCD include an Admin. No role field, admin provisioning
   process, or permission policy is specified. Student workflows can proceed;
   implementing an admin area or Firestore access policy needs confirmation.
3. **Shopping-list persistence mismatch:** the DCD models `ShoppingList` and
   `ShoppingListItem`, whereas the report explicitly says the pre-purchase list is
   temporary, not persisted, and discarded when closed/reset. The report is the
   behavioral authority, so the eventual budget-check UI will keep its list only
   in memory; the DCD relationship is documented as a justified deviation.
4. **Barcode wording mismatch:** Section 1.3 describes price-tag/product-label
   image scanning, while Section 1.5 additionally mentions barcode scanning and
   a product database. Both need a chosen product/OCR provider and a data source;
   neither is introduced silently.

## Development priority after the audit

1. Implement OCR/receipt imaging and notification delivery once their required
   platform services are selected and configured.
2. Resolve the category and role/admin conflicts before category CRUD, account
   profile management, or administrator workflows are added.
3. Add Firestore security rules and test authenticated student isolation against
   the deployed Firebase project.
