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
  runTransaction,
  writeBatch,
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
  await setDoc(doc(db, 'usernames', 'aina'), { uid: STUDENT, email: 's1@test' });
  await setDoc(doc(db, 'usernames', 'other_user'), {
    uid: OTHER_STUDENT,
    email: 's2@test',
  });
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
  await setDoc(doc(db, 'receipts', 'receipt-1'), {
    studentId: STUDENT,
    imageBase64: 'AAAA',
  });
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

// The sign-in token carries the email, which the username rules compare.
const student = testEnv
  .authenticatedContext(STUDENT, { email: 's1@test' })
  .firestore();
const other = testEnv
  .authenticatedContext(OTHER_STUDENT, { email: 's2@test' })
  .firestore();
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

// ---- There is one administrator, so no one creates an admin profile ----
const newAdminProfile = { role: 'admin', email: 'a2@test' };

await check(
  'admin CANNOT create the profile of another admin',
  'deny',
  () => setDoc(doc(admin, 'users', 'admin-uid-2'), newAdminProfile),
);

await check(
  'student CANNOT create an admin profile for someone else',
  'deny',
  () => setDoc(doc(student, 'users', 'admin-uid-3'), newAdminProfile),
);

await check(
  'a new account CANNOT register itself as admin',
  'deny',
  () =>
    setDoc(
      doc(testEnv.authenticatedContext('self-uid').firestore(), 'users', 'self-uid'),
      newAdminProfile,
    ),
);

await check(
  'admin CANNOT turn an existing student into an admin',
  'deny',
  () => setDoc(doc(admin, 'users', STUDENT), newAdminProfile),
);

await check(
  'admin CANNOT create a student profile for someone else',
  'deny',
  () => setDoc(doc(admin, 'users', 'someone-uid'), { role: 'student' }),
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

// ---- Usernames ---------------------------------------------------------
await check(
  'signed out CAN read one username (to log in by username)',
  'allow',
  () => getDoc(doc(anon, 'usernames', 'aina')),
);

await check(
  'signed out CANNOT list usernames (no enumeration)',
  'deny',
  () => getDocs(query(collection(anon, 'usernames'))),
);

await check(
  'student CANNOT list usernames',
  'deny',
  () => getDocs(query(collection(student, 'usernames'))),
);

await check(
  'student CAN claim a free username with their own uid and email',
  'allow',
  () => setDoc(doc(student, 'usernames', 'aina.new'), { uid: STUDENT, email: 's1@test' }),
);

await check(
  'student CANNOT claim a username for another uid',
  'deny',
  () => setDoc(doc(student, 'usernames', 'stolen_1'), { uid: OTHER_STUDENT, email: 's1@test' }),
);

await check(
  'student CANNOT map a username to someone else email',
  'deny',
  () => setDoc(doc(student, 'usernames', 'stolen_2'), { uid: STUDENT, email: 's2@test' }),
);

await check(
  'student CANNOT claim an upper-case username',
  'deny',
  () => setDoc(doc(student, 'usernames', 'Upper'), { uid: STUDENT, email: 's1@test' }),
);

await check(
  'student CANNOT claim a 2-character username',
  'deny',
  () => setDoc(doc(student, 'usernames', 'ab'), { uid: STUDENT, email: 's1@test' }),
);

await check(
  'student CANNOT add extra fields to a username',
  'deny',
  () => setDoc(doc(student, 'usernames', 'extra_1'), { uid: STUDENT, email: 's1@test', role: 'admin' }),
);

await check(
  'student CANNOT take over a username someone else holds',
  'deny',
  () => setDoc(doc(student, 'usernames', 'other_user'), { uid: STUDENT, email: 's1@test' }),
);

await check(
  'student CANNOT change the email of their own username',
  'deny',
  () => updateDoc(doc(student, 'usernames', 'aina'), { email: 'x@test' }),
);

await check(
  'student CANNOT delete someone else username',
  'deny',
  () => deleteDoc(doc(student, 'usernames', 'other_user')),
);

await check(
  'student CAN delete their own username',
  'allow',
  () => deleteDoc(doc(student, 'usernames', 'aina')),
);

await check(
  'signed out CANNOT claim a username',
  'deny',
  () => setDoc(doc(anon, 'usernames', 'anon_one'), { uid: 'x', email: 'x@test' }),
);

// ---- The exact sign-up sequence the app performs ------------------------
// A brand-new account (no profile yet, email in its token) registers.
const fresh = testEnv
  .authenticatedContext('fresh-uid', { email: 'fresh@test' })
  .firestore();
const freshProfile = {
  email: 'fresh@test',
  displayName: '',
  role: 'student',
  username: 'fresh_user',
  profileImageUrl: null,
  emailVerificationRequired: true,
  createdAt: new Date(),
  updatedAt: new Date(),
};

await check(
  'sign-up step 1: a signed-out visitor can check that a username is free',
  'allow',
  () => getDoc(doc(anon, 'usernames', 'fresh_user')),
);

await check(
  'sign-up step 2: profile and username are created together in a transaction',
  'allow',
  () =>
    runTransaction(fresh, async (transaction) => {
      const profile = await transaction.get(doc(fresh, 'users', 'fresh-uid'));
      const claimed = await transaction.get(doc(fresh, 'usernames', 'fresh_user'));
      if (profile.exists() || claimed.exists()) throw new Error('not fresh');
      transaction.set(doc(fresh, 'usernames', 'fresh_user'), {
        uid: 'fresh-uid',
        email: 'fresh@test',
      });
      transaction.set(doc(fresh, 'users', 'fresh-uid'), freshProfile);
    }),
);

await check(
  'after sign-up: the new user reads their own profile',
  'allow',
  () => getDoc(doc(fresh, 'users', 'fresh-uid')),
);

await check(
  'after sign-up: the login lookup finds the new username while signed out',
  'allow',
  () => getDoc(doc(anon, 'usernames', 'fresh_user')),
);

await check(
  '"Wrong email address? Start again": profile and username are removed together',
  'allow',
  () => {
    const batch = writeBatch(fresh);
    batch.delete(doc(fresh, 'usernames', 'fresh_user'));
    batch.delete(doc(fresh, 'users', 'fresh-uid'));
    return batch.commit();
  },
);

await check(
  'sign-up with a username that is already taken is refused',
  'deny',
  () =>
    runTransaction(fresh, async (transaction) => {
      transaction.set(doc(fresh, 'usernames', 'aina.new'), {
        uid: 'fresh-uid',
        email: 'fresh@test',
      });
    }),
);

// ---- Scanned receipt photos --------------------------------------------
await check(
  'student CAN read the photo of their own receipt',
  'allow',
  () => getDoc(doc(student, 'receipts', 'receipt-1')),
);

await check(
  'student CANNOT read another student receipt photo',
  'deny',
  () => getDoc(doc(other, 'receipts', 'receipt-1')),
);

await check(
  'admin CANNOT read a student receipt photo',
  'deny',
  () => getDoc(doc(admin, 'receipts', 'receipt-1')),
);

await check(
  'student CAN list their own receipt photos (account deletion)',
  'allow',
  () =>
    getDocs(
      query(collection(student, 'receipts'), where('studentId', '==', STUDENT)),
    ),
);

await check(
  'student CANNOT list all receipt photos',
  'deny',
  () => getDocs(query(collection(student, 'receipts'))),
);

await check(
  'student CAN store a receipt photo of normal size',
  'allow',
  () =>
    setDoc(doc(student, 'receipts', 'new-receipt'), {
      studentId: STUDENT,
      imageBase64: 'A'.repeat(800000),
      createdAt: new Date(),
    }),
);

await check(
  'student CANNOT store a receipt photo over the size cap',
  'deny',
  () =>
    setDoc(doc(student, 'receipts', 'huge'), {
      studentId: STUDENT,
      imageBase64: 'A'.repeat(900000),
      createdAt: new Date(),
    }),
);

await check(
  'student CANNOT store a receipt for another student',
  'deny',
  () =>
    setDoc(doc(student, 'receipts', 'forged'), {
      studentId: OTHER_STUDENT,
      imageBase64: 'AAAA',
      createdAt: new Date(),
    }),
);

await check(
  'student CANNOT add extra fields to a receipt',
  'deny',
  () =>
    setDoc(doc(student, 'receipts', 'extra'), {
      studentId: STUDENT,
      imageBase64: 'AAAA',
      createdAt: new Date(),
      role: 'admin',
    }),
);

await check(
  'student CANNOT edit a stored receipt photo',
  'deny',
  () => updateDoc(doc(student, 'receipts', 'receipt-1'), { imageBase64: 'BBBB' }),
);

await check(
  'student CANNOT delete another student receipt photo',
  'deny',
  () => deleteDoc(doc(other, 'receipts', 'receipt-1')),
);

await check(
  'student CAN delete their own receipt photo',
  'allow',
  () => deleteDoc(doc(student, 'receipts', 'receipt-1')),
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
