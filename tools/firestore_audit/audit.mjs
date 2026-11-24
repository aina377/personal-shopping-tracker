// Checks the live Firestore data against what the app expects, and optionally
// repairs the safe problems.
//
//   node audit.mjs --key serviceAccount.json          report only (default)
//   node audit.mjs --key serviceAccount.json --fix    also apply the safe fixes
//
// Reading is the default. `--fix` only fills in missing or legacy fields (see
// audit_rules.mjs); it never deletes a document and never changes a role to
// admin. Anything that needs a decision is only reported.
//
// The service account key gives full access to the project: keep it out of git
// (this folder's .gitignore already excludes *.json keys) and delete it after.

import { readFileSync } from 'node:fs';
import admin from 'firebase-admin';
import { analyse, SERVER_TIMESTAMP } from './audit_rules.mjs';

const args = process.argv.slice(2);
const keyPath = args[args.indexOf('--key') + 1];
const applyFixes = args.includes('--fix');

if (!args.includes('--key') || !keyPath || keyPath.startsWith('--')) {
  console.error('Usage: node audit.mjs --key <serviceAccount.json> [--fix]');
  process.exit(2);
}

admin.initializeApp({
  credential: admin.credential.cert(JSON.parse(readFileSync(keyPath, 'utf8'))),
});
const db = admin.firestore();

const readAll = async (collection) =>
  (await db.collection(collection).get()).docs.map((d) => ({
    id: d.id,
    data: d.data(),
    ref: d.ref,
  }));

const users = await readAll('users');
for (const user of users) {
  user.settings = (await user.ref.collection('settings').get()).docs.map((d) => ({
    id: d.id,
    data: d.data(),
  }));
}
const shoppingLists = await readAll('shoppingLists');
for (const list of shoppingLists) {
  list.items = (await list.ref.collection('items').get()).docs.map((d) => ({
    id: d.id,
    data: d.data(),
  }));
}

const snapshot = {
  users,
  usernames: await readAll('usernames'),
  categories: await readAll('categories'),
  expenses: await readAll('expenses'),
  budgets: await readAll('budgets'),
  notifications: await readAll('notifications'),
  receipts: await readAll('receipts'),
  shoppingLists,
};

console.log(
  Object.entries(snapshot)
    .map(([name, docs]) => `${name}: ${docs.length}`)
    .join('  '),
);

const problems = analyse(snapshot);
const fixable = problems.filter((p) => p.patch);
const manual = problems.filter((p) => !p.patch);

if (problems.length === 0) {
  console.log('\nNo problems found. The data matches what the app expects.');
  process.exit(0);
}

if (manual.length > 0) {
  console.log(`\nNeeds a decision (${manual.length}), never changed by this tool:`);
  for (const p of manual) console.log(`  ! ${p.where}: ${p.message}`);
}
if (fixable.length > 0) {
  console.log(`\nSafe to fix (${fixable.length}):`);
  for (const p of fixable) console.log(`  + ${p.where}: ${p.message}`);
}

if (!applyFixes) {
  console.log(
    fixable.length > 0
      ? '\nNothing was changed. Run again with --fix to apply the safe fixes.'
      : '\nNothing was changed.',
  );
  process.exit(manual.length === 0 ? 0 : 1);
}

let batch = db.batch();
let inBatch = 0;
for (const { patch } of fixable) {
  const data = Object.fromEntries(
    Object.entries(patch.data).map(([key, value]) => [
      key,
      value === SERVER_TIMESTAMP
        ? admin.firestore.FieldValue.serverTimestamp()
        : value,
    ]),
  );
  batch.set(db.doc(patch.path), data, { merge: true });
  if (++inBatch === 400) {
    await batch.commit();
    batch = db.batch();
    inBatch = 0;
  }
}
if (inBatch > 0) await batch.commit();

console.log(`\nApplied ${fixable.length} fixes. Run the audit again to confirm.`);
process.exit(manual.length === 0 ? 0 : 1);
