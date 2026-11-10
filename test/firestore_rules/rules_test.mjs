import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  limit,
  getDocs,
} from 'firebase/firestore';

const STUDENT = 'student-uid-1';
const OTHER_STUDENT = 'student-uid-2';
const ADMIN = 'admin-uid-1';

const testEnv = await initializeTestEnvironment({
  projectId: 'demo-rules-test',
  firestore: {
    host: '127.0.0.1',
    port: 8899,
    rules: readFileSync('../../firestore.rules', 'utf8'),
  },
});

// Seed data with rules disabled.
await testEnv.withSecurityRulesDisabled(async (context) => {
  const db = context.firestore();
  await setDoc(doc(db, 'users', STUDENT), { role: 'student', email: 's1@test' });
  await setDoc(doc(db, 'users', OTHER_STUDENT), { role: 'student', email: 's2@test' });
  await setDoc(doc(db, 'users', ADMIN), { role: 'admin', email: 'a@test' });
  await setDoc(doc(db, 'categories', 'food-beverages'), {
    categoryName: 'Food & Beverages',
    adminId: ADMIN,
  });
  await setDoc(doc(db, 'expenses', 'expense-1'), {
    studentId: STUDENT,
    categoryId: 'food-beverages',
    itemName: 'Lunch',
    price: 10,
    quantity: 1,
  });
  await setDoc(doc(db, 'budgets', 'budget-1'), { studentId: STUDENT, amount: 300 });
  await setDoc(doc(db, 'shoppingLists', STUDENT), { studentId: STUDENT });
  await setDoc(doc(db, 'shoppingLists', STUDENT, 'items', 'item-1'), {
    listId: STUDENT,
    itemName: 'Shampoo',
    price: 12,
    quantity: 1,
  });
  await setDoc(doc(db, 'notifications', 'note-1'), {
    studentId: STUDENT,
    type: 'warning',
    status: 'unread',
  });
});

const student = testEnv.authenticatedContext(STUDENT).firestore();
const other = testEnv.authenticatedContext(OTHER_STUDENT).firestore();
const admin = testEnv.authenticatedContext(ADMIN).firestore();
const anon = testEnv.unauthenticatedContext().firestore();

const results = [];
async function check(name, expectation, action) {
  try {
    await (expectation === 'allow' ? assertSucceeds(action()) : assertFails(action()));
    results.push(['PASS', name]);
  } catch (error) {
    results.push(['FAIL', `${name} -> ${error.message?.split('\n')[0]}`]);
  }
}

// ---- The UCD014 admin check -------------------------------------------
await check(
  'admin CAN run the category in-use check (categoryId filter, limit 1)',
  'allow',
  () =>
    getDocs(
      query(
        collection(admin, 'expenses'),
        where('categoryId', '==', 'food-beverages'),
        limit(1),
      ),
    ),
);

await check(
  'admin CANNOT list expenses with limit 2',
  'deny',
  () =>
    getDocs(
      query(
        collection(admin, 'expenses'),
        where('categoryId', '==', 'food-beverages'),
        limit(2),
      ),
    ),
);

await check(
  'admin CANNOT list expenses without a limit',
  'deny',
  () => getDocs(query(collection(admin, 'expenses'))),
);

await check(
  'admin CANNOT read a single expense document by id',
  'deny',
  () => getDoc(doc(admin, 'expenses', 'expense-1')),
);

await check(
  'admin CANNOT read a student budget',
  'deny',
  () => getDoc(doc(admin, 'budgets', 'budget-1')),
);

await check(
  'admin CANNOT read a student shopping list',
  'deny',
  () => getDoc(doc(admin, 'shoppingLists', STUDENT)),
);

await check(
  'admin CANNOT read a student profile',
  'deny',
  () => getDoc(doc(admin, 'users', STUDENT)),
);

// ---- Student isolation -------------------------------------------------
await check(
  'student CAN list own expenses',
  'allow',
  () =>
    getDocs(
      query(collection(student, 'expenses'), where('studentId', '==', STUDENT)),
    ),
);

await check(
  'student CANNOT list another student expenses',
  'deny',
  () =>
    getDocs(
      query(
        collection(other, 'expenses'),
        where('studentId', '==', STUDENT),
      ),
    ),
);

await check(
  'student CANNOT list all expenses',
  'deny',
  () => getDocs(query(collection(student, 'expenses'))),
);

await check(
  'student CANNOT use the admin limit-1 loophole',
  'deny',
  () => getDocs(query(collection(other, 'expenses'), limit(1))),
);

await check(
  'student CAN read own budget',
  'allow',
  () => getDoc(doc(student, 'budgets', 'budget-1')),
);

await check(
  'student CANNOT read another student budget',
  'deny',
  () => getDoc(doc(other, 'budgets', 'budget-1')),
);

await check(
  'student CAN read own shopping list item',
  'allow',
  () => getDoc(doc(student, 'shoppingLists', STUDENT, 'items', 'item-1')),
);

await check(
  'student CANNOT read another student shopping list item',
  'deny',
  () => getDoc(doc(other, 'shoppingLists', STUDENT, 'items', 'item-1')),
);

await check(
  'student CAN read own notification',
  'allow',
  () => getDoc(doc(student, 'notifications', 'note-1')),
);

await check(
  'student CANNOT read another student notification',
  'deny',
  () => getDoc(doc(other, 'notifications', 'note-1')),
);

// ---- Role escalation ---------------------------------------------------
await check(
  'student CANNOT promote self to admin',
  'deny',
  () => updateDoc(doc(student, 'users', STUDENT), { role: 'admin' }),
);

await check(
  'student CAN update own display name',
  'allow',
  () => updateDoc(doc(student, 'users', STUDENT), { displayName: 'Aina' }),
);

// ---- Categories --------------------------------------------------------
await check(
  'student CAN read categories',
  'allow',
  () => getDocs(query(collection(student, 'categories'))),
);

await check(
  'student CANNOT write a category',
  'deny',
  () => setDoc(doc(student, 'categories', 'hacked'), { categoryName: 'Hacked' }),
);

await check(
  'admin CAN create a category',
  'allow',
  () =>
    setDoc(doc(admin, 'categories', 'new-cat'), {
      categoryName: 'New',
      adminId: ADMIN,
    }),
);

await check(
  'admin CAN delete a category',
  'allow',
  () => deleteDoc(doc(admin, 'categories', 'new-cat')),
);

// ---- Signed out --------------------------------------------------------
await check(
  'signed out CANNOT read categories',
  'deny',
  () => getDocs(query(collection(anon, 'categories'))),
);

await check(
  'signed out CANNOT read expenses',
  'deny',
  () => getDocs(query(collection(anon, 'expenses'), limit(1))),
);

// ---- Does the rule actually constrain the filter? ----------------------
await check(
  'PROBE: admin limit(1) WITHOUT a categoryId filter',
  'allow',
  () => getDocs(query(collection(admin, 'expenses'), limit(1))),
);

await testEnv.cleanup();

let failed = 0;
for (const [status, name] of results) {
  if (status === 'FAIL') failed += 1;
  console.log(`${status}  ${name}`);
}
console.log(`\n${results.length - failed} passed, ${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
