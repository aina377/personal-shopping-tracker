# Personal Shopping Tracker

A cross-platform mobile app (Flutter + Firebase) that helps university students plan their shopping, track what they spend and stay inside a budget. Built as a Final Year Project for the Bachelor of Information Systems (Hons.) Information Systems Engineering at UiTM Melaka, Jasin Campus.

## Features

**Students**

- Register and sign in with email and password, a username or Google, with email verification.
- Record expenses by category (13 default categories) and review them in a list with details.
- Scan a receipt or checkout screen with on-device OCR (Google ML Kit). The app reads the items, prices, total paid and purchase date and suggests a category for each item.
- Keep a shopping list, scan the checkout screen and review the items before they are saved as expenses.
- Set budgets and get budget alerts as notifications on the phone.
- A Cloud Function that sends each alert as a Firebase Cloud Messaging push is included in `functions/`. Deploying it needs the Firebase Blaze plan, so it is not deployed in the demo project.
- See spending charts and reports, and export them as PDF or Excel.
- Light and dark themes with a shared design system.

**Administrators**

- Manage the expense categories.
- Add further administrator accounts from inside the app.
- Cannot browse student spending: Firestore security rules limit what an administrator may read.

## Tech stack

| Area | Tools |
| --- | --- |
| App | Flutter, Dart |
| Backend | Firebase Authentication, Cloud Firestore, Firebase Cloud Messaging |
| Serverless | Cloud Functions (Node.js 22) |
| OCR | Google ML Kit text recognition |
| Charts and export | fl_chart, pdf, excel |
| Testing | flutter_test, Node test runner, Firestore rules tests |

## Project structure

```
lib/            App source: auth, dashboard, shopping, ocr, services, admin, theme
functions/      Cloud Function that sends budget alert pushes
firestore.rules Security rules for every collection
test/           Unit and widget tests, plus Firestore rules tests
docs/           Setup guide and requirement traceability
tools/          Data audit script for Firestore
```

## Run it locally

1. Install the Flutter SDK and run `flutter pub get`.
2. Create your own Firebase project and enable Authentication (email and Google) and Cloud Firestore.
3. Add your own `android/app/google-services.json` (it is git-ignored) and regenerate `lib/firebase_options.dart` with `flutterfire configure`.
4. Publish `firestore.rules`. The full setup, including the first administrator account, is in [docs/admin_setup.md](docs/admin_setup.md).
5. Run `flutter run` on an Android device or emulator.

## Tests

```
flutter test
cd functions && npm install && npm test
```

The Firestore rules tests are described in `test/firestore_rules/README.md`.

## Author

Nik Aina Nashuha binti Che Hassan, UiTM Melaka, Jasin Campus.
