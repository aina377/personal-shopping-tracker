# Firestore security rules test

Automated proof that `firestore.rules` isolates each student's data and keeps
the category catalogue administrator-only, and that usernames cannot be listed,
stolen or pointed at someone else's email. 63 checks, all passing (last run
2026-12-10).

## Running it

Requires Node.js and a JDK (the one shipped with Android Studio works).

```powershell
cd test\firestore_rules
npm install @firebase/rules-unit-testing firebase
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
firebase emulators:exec --only firestore --project demo-rules-test "node rules_test.mjs"
```

Recent `firebase-tools` versions refuse a rules file outside the folder that
holds `firebase.json`, so the `firebase.json` here fails with "is outside of
project directory". Run it with a temporary config in the project root instead:

```powershell
# from the project root
'{"firestore":{"rules":"firestore.rules"},"emulators":{"firestore":{"port":8899},"ui":{"enabled":false},"singleProjectMode":true}}' | Set-Content firebase.rulestest.json
cd test\firestore_rules
firebase emulators:exec --config ..\..\firebase.rulestest.json --only firestore --project demo-rules-test "node rules_test.mjs"
cd ..\..; Remove-Item firebase.rulestest.json
```

Nothing touches the real Firebase project: the emulator runs locally against a
demo project ID.

## What is covered

| Area | Checks |
| --- | --- |
| UCD014 admin in-use check | admin may run a `limit(1)` query, but not `limit(2)`, not an unlimited list, and not a direct read of an expense document |
| Admin privacy (SRS 2.3) | admin cannot read a student budget, shopping list or profile |
| Student isolation | a student reads only their own expenses, budgets, shopping list items and notifications |
| Role escalation | a student cannot set `role: "admin"` on their own profile or create an admin profile, but can rename themselves; only an admin can create a new admin profile, and cannot promote an existing student |
| Categories | every signed-in user reads them; only an admin writes them |
| Usernames | anyone can read one by name (to log in), nobody can list them; a user can claim only a free, valid, lower-case name with their own uid and email, and delete only their own |
| Sign-up sequence | the exact steps the app performs: free-username check while signed out, profile and username created together in one transaction, own profile readable, removal of an unverified sign-up |
| Receipt photos | owner only (read, list, create, delete); no edit, no other student, no admin; size cap and a fixed set of fields |
| Signed out | no access at all |

## Known limitation, verified by the `PROBE` check

Security rules can read `request.query.limit` but cannot inspect the `where()`
filters of a query. The probe confirms that an administrator running
`expenses.limit(1)` **without** a `categoryId` filter is still allowed.

In practice that means an administrator can retrieve one expense document at a
time, so the page size is enforced but the filter is not. The `categoryId`
filter is applied by `CategoryService.isCategoryInUse()`, and the admin screens
never display expense details. Closing the gap completely would require moving
the usage count out of the `expenses` collection.
