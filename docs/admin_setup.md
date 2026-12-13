# Firebase setup guide

The setup in this file is done once, by hand, in the Firebase Console. A
student can never give themselves the administrator role.

Firebase project: `personal-shopping-tracke-9b3a0`
Console: <https://console.firebase.google.com/project/personal-shopping-tracke-9b3a0>

---

## 1. Create the first administrator account

The first admin account is set up by the developer, by the steps below. Every
further admin is created in the app: sign in as an admin, tap **Add admin** on
the Admin Dashboard, and enter a username, email address and password. The new
admin must open the verification link sent to that address. This needs
the latest `firestore.rules` to be published.

1. Open the app and register a normal account with the email you want to use as
   the administrator, for example `admin@uitmjasin.test`. Registering through
   the app creates both the Firebase Authentication user and the matching
   `users/{uid}` profile document. The app will then show "Verify your email";
   leave it open (or sign out). An address that cannot receive mail does not
   matter here, because the verification screen is skipped for an administrator
   as soon as the role below is changed.
2. In the Console, open **Build → Authentication → Users** and copy the **User
   UID** of that account.
3. Open **Build → Firestore Database → Data → `users`** and click the document
   whose ID equals that UID.
4. Change the `role` field from `student` to `admin`:
   - click the pencil icon next to `role`
   - type `admin` (lower case, no spaces)
   - click **Update**
5. In the app, sign out and sign in again. The Admin Dashboard appears instead
   of the Student Dashboard.

The profile document is never overwritten on a later sign-in, so the admin role
survives signing in again.

### Seeding the 13 default categories

The first time the administrator opens **Manage Categories**, the application
writes the 13 default categories into the `categories` collection, reusing
their existing slugs as document IDs (`food-beverages`, `transportation`, ...).
Expenses recorded before this seeding keep working because they already store
the same slug in `categoryId`.

Running it again is harmless: categories that already exist are left untouched.

---

## 2. Publish the Firestore security rules

The rules live in `firestore.rules`. Without them any signed-in student can
read every other student's data, so publish them before any demonstration.

**Option A — Firebase Console (no tooling needed)**

1. Open **Build → Firestore Database → Rules**.
2. Delete the contents of the editor.
3. Paste the whole contents of `firestore.rules`.
4. Click **Publish**.

**Option B — Firebase CLI**

```powershell
npm install -g firebase-tools
firebase login
firebase deploy --only firestore:rules --project personal-shopping-tracke-9b3a0
```

`firebase.json` already points at `firestore.rules` and `firestore.indexes.json`.

### What the rules enforce

| Collection | Student | Admin |
| --- | --- | --- |
| `users/{uid}` and `users/{uid}/settings` | own document only, cannot change own `role` | own document only; may also create the profile of a new admin |
| `usernames/{name}` | read one by name (needed to log in by username), cannot list; create or delete only their own | same as a student |
| `expenses`, `budgets`, `notifications` | own documents only (`studentId`) | no access |
| `receipts` (scanned receipt photos) | own photos only; create (size capped) and delete, no edit | no access |
| `shoppingLists/{uid}` and its `items` | own list only | no access |
| `categories` | read only | create, update, delete |

Anything not listed is denied.

Republish `firestore.rules` after every change to it. Logging in by username
does not work until the `usernames` rule is published.

### Checking the data itself

`tools/firestore_audit/` compares the stored documents with what the app
expects (legacy `userId` expenses, missing `role` or `username`, usernames
without a mapping, expenses in a deleted category, and so on). It only reports
unless run with `--fix`, which fills in missing fields and never deletes or
promotes anyone. See the README in that folder.

### How UCD014 reads expenses without exposing spending

Deleting a category must first check whether an expense still uses it
(SDD 5.3.2.5), while SRS section 2.3 says the admin cannot view student expense
records. The approved compromise is a narrow allowance: an administrator may
run a list query against `expenses` that returns **at most one document**,
which answers "used or not used" and cannot be used to browse spending. The
admin can never fetch an expense by ID, and no admin screen displays expense
details.

Verified limitation: security rules can read `request.query.limit` but cannot
inspect a query's `where()` filters, so the `categoryId` filter is applied by
`CategoryService.isCategoryInUse()` in the app, not by the rules. An
administrator could therefore retrieve one arbitrary expense document at a
time. Removing that residual access would require keeping the usage count
outside the `expenses` collection.

The rules are proved by an automated test: see `test/firestore_rules/`.

---

## 3. Register the SHA-1 fingerprint for Google Sign-In

Google Sign-In fails on Android with `ApiException: 10` until the debug signing
certificate of this machine is registered with the Firebase project.

1. Get the fingerprint. In PowerShell, from the project folder:

   ```powershell
   cd android
   .\gradlew signingReport
   ```

   Look for the `Variant: debug` block and copy the value next to `SHA1:`
   (40 hex characters separated by colons).

   If Gradle is not usable, the same value comes from the debug keystore:

   ```powershell
   keytool -list -v -alias androiddebugkey -keystore $env:USERPROFILE\.android\debug.keystore -storepass android -keypass android
   ```

2. In the Console, open **Project settings (gear icon) → General**.
3. Scroll to **Your apps** and select the Android app
   `com.example.personal_shopping_tracker`.
4. Click **Add fingerprint**, paste the SHA-1, click **Save**.
5. Click **google-services.json** to download the refreshed file and replace
   `android/app/google-services.json` with it.
6. Stop the app and run it again (a hot restart is not enough).

`google-services.json` is listed in `.gitignore` and must never be committed.

---

## 4. Testing on the Android emulator

The project targets Android. An iOS configuration is not included.

**Emulator requirements**

- Create the virtual device from an image whose Target column says
  **Google Play** (not "Google APIs" and not a plain AOSP image). Google
  Sign-In needs the Play Store services.
- Android 13 (API 33) or newer is recommended so the notification permission
  prompt can be exercised.
- On a laptop with 8 GB of RAM, give the emulator 2 GB and close Chrome while
  it runs.

**Running the app**

```powershell
cd C:\Users\nikai\Downloads\FYP\personal_shopping_tracker
flutter devices          # confirm the emulator is listed
flutter run
```

**Notification permission (Android 13+)**

The notification permission is requested when the app starts. If it is denied by mistake, reset it in the emulator:
**Settings → Apps → personal_shopping_tracker → Notifications**.

**Receipt images for OCR**

The emulator camera is a simulated scene and the laptop webcam is not used, so
use **Upload from Gallery**:

1. Drag a receipt image file from Windows onto the running emulator window; it
   is copied into the emulator's Downloads folder.
2. In the app choose **Upload from Gallery** and pick that image.

Taking a photo with the camera remains available but is not the tested path.
