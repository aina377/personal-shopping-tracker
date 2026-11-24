# Firestore data audit

Checks the data stored in the live Firebase project against what the app and
`firestore.rules` expect, and can repair the safe problems.

The app code is checked by `flutter analyze` and `flutter test`. This tool is
for the **data**: documents written by older versions of the app or edited by
hand in the Console can disagree with the current code, and the Firestore rules
then hide them from their owner without any error.

## What it finds

| Collection | Checked |
| --- | --- |
| `users` | `role` present and valid, email present, `username` field present and valid, a username that has a `usernames` document, active budget that still exists |
| `usernames` | valid name, points at an existing account whose username is the same, email equals the account email |
| `categories` | name present, an icon the app can draw, a `keywords` list |
| `expenses` | `studentId` (legacy `userId` is copied), `categoryId` (matched by name when unique), `categoryNameSnapshot`, `dateTime` (legacy `date`), `hasTime`, quantity, price, owner exists, category still in the catalogue |
| `receipts` | owner exists, has a photo, and some expense still points at it; an expense whose `receiptId` has no photo gets the link cleared |
| `budgets` | owner, positive amount, weekly or monthly, start and end dates |
| `notifications` | owner, `status`, `type` |
| `shoppingLists` | `studentId`, `createdAt`, each item's `listId` and `inputMethod` |

A legacy expense that only has `userId` is **invisible** in the app: queries and
rules use `studentId`. That is the main reason to run this once.

## Running it

1. In the Firebase Console open **Project settings → Service accounts →
   Generate new private key**. Save the file in this folder (git ignores it).
2. ```powershell
   cd tools\firestore_audit
   npm install
   node audit.mjs --key serviceAccount.json
   ```
   This only **reads** and prints two lists: problems that need a decision, and
   problems that are safe to fix.
3. Review the list, then apply the safe fixes:
   ```powershell
   node audit.mjs --key serviceAccount.json --fix
   node audit.mjs --key serviceAccount.json
   ```
   The second run should show nothing left to fix.
4. Delete the key file. It has full access to the project.

`--fix` only fills in missing or legacy fields. It never deletes a document,
never changes anyone's role, and never guesses an ambiguous category. Anything
else (an expense in a deleted category, an account with no email, a budget with
a bad amount) is only reported.

## Tests

The checks are plain functions with no Firebase code:

```powershell
cd tools\firestore_audit
node --test
```
