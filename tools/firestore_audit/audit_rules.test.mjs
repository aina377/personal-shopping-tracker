import test from 'node:test';
import assert from 'node:assert/strict';
import { analyse, SERVER_TIMESTAMP } from './audit_rules.mjs';

const empty = () => ({
  users: [],
  usernames: [],
  categories: [],
  expenses: [],
  budgets: [],
  notifications: [],
  receipts: [],
  shoppingLists: [],
});

/** A small database that is fully correct. */
function healthy() {
  const data = empty();
  data.users = [
    { id: 'u1', data: { role: 'student', email: 'a@x.com', username: 'aina', emailVerificationRequired: false }, settings: [] },
    { id: 'ad', data: { role: 'admin', email: 'ad@x.com', username: '', emailVerificationRequired: false }, settings: [] },
  ];
  data.usernames = [{ id: 'aina', data: { uid: 'u1', email: 'a@x.com' } }];
  data.categories = [
    { id: 'food', data: { categoryName: 'Food', icon: 'restaurant', keywords: [] } },
  ];
  data.expenses = [
    {
      id: 'e1',
      data: {
        studentId: 'u1', categoryId: 'food', categoryNameSnapshot: 'Food',
        itemName: 'Rice', price: 5, quantity: 1, dateTime: new Date(),
        hasTime: true, source: 'manual', receiptId: null,
      },
    },
  ];
  data.budgets = [
    {
      id: 'b1',
      data: { studentId: 'u1', amount: 100, period: 'monthly', startDate: 1, endDate: 2 },
    },
  ];
  data.notifications = [
    { id: 'n1', data: { studentId: 'u1', status: 'unread', type: 'warning' } },
  ];
  data.shoppingLists = [
    {
      id: 'u1',
      data: { studentId: 'u1', createdAt: 1 },
      items: [{ id: 'i1', data: { listId: 'u1', inputMethod: 'manual', price: 3 } }],
    },
  ];
  return data;
}

const messages = (problems) => problems.map((p) => `${p.where}: ${p.message}`);

test('a correct database has no problems', () => {
  assert.deepEqual(analyse(healthy()), []);
});

test('a legacy expense gets studentId, snapshot, dateTime and hasTime', () => {
  const data = healthy();
  data.expenses = [
    {
      id: 'old',
      data: {
        userId: 'u1', categoryId: 'food', category: 'Food', itemName: 'Tea',
        price: 2, quantity: 1, date: 'D',
      },
    },
  ];
  const [problem] = analyse(data);

  assert.equal(problem.patch.path, 'expenses/old');
  assert.deepEqual(problem.patch.data, {
    studentId: 'u1',
    categoryNameSnapshot: 'Food',
    dateTime: 'D',
    receiptId: null,
    hasTime: true,
  });
});

test('an expense without categoryId is matched by name when that is unique', () => {
  const data = healthy();
  data.expenses[0].data.categoryId = '';
  const [problem] = analyse(data);

  assert.equal(problem.patch.data.categoryId, 'food');
});

test('an ambiguous category name is never guessed', () => {
  const data = healthy();
  data.categories.push({
    id: 'food2',
    data: { categoryName: 'food', icon: 'restaurant', keywords: [] },
  });
  data.expenses[0].data.categoryId = '';
  const problems = analyse(data);

  assert.equal(problems.length, 1);
  assert.equal(problems[0].patch, null);
});

test('an expense in a deleted category is reported, not changed', () => {
  const data = healthy();
  data.expenses[0].data.categoryId = 'gone';
  const [problem] = analyse(data);

  assert.equal(problem.patch, null);
  assert.match(problem.message, /not in the catalogue/);
});

test('an expense with no owner is reported', () => {
  const data = healthy();
  delete data.expenses[0].data.studentId;
  const [problem] = analyse(data);

  assert.equal(problem.patch, null);
  assert.match(problem.message, /no studentId/);
});

test('a profile without role or username is repaired to the safe defaults', () => {
  const data = healthy();
  data.users[0] = { id: 'u1', data: { email: 'a@x.com' }, settings: [] };
  data.usernames = [];
  const patches = analyse(data).map((p) => p.patch.data);

  assert.deepEqual(patches, [
    { role: 'student' },
    { emailVerificationRequired: false },
    { username: '' },
  ]);
});

test('a role is never promoted to admin', () => {
  const data = healthy();
  data.users[0].data.role = 'superuser';
  const [problem] = analyse(data);

  assert.equal(problem.patch, null);
});

test('a username with no mapping gets one, so it can log in', () => {
  const data = healthy();
  data.usernames = [];
  const [problem] = analyse(data);

  assert.equal(problem.patch.path, 'usernames/aina');
  assert.deepEqual(problem.patch.data, { uid: 'u1', email: 'a@x.com' });
});

test('a username held by someone else is reported', () => {
  const data = healthy();
  data.usernames[0].data.uid = 'ad';
  const messagesFound = messages(analyse(data));

  assert.ok(messagesFound.some((m) => m.includes('belongs to another account')));
});

test('a username mapping with the wrong email is corrected', () => {
  const data = healthy();
  data.usernames[0].data.email = 'old@x.com';
  const [problem] = analyse(data);

  assert.deepEqual(problem.patch.data, { email: 'a@x.com' });
});

test('a username mapping for a missing account is reported', () => {
  const data = healthy();
  data.usernames.push({ id: 'ghost', data: { uid: 'nobody', email: 'g@x.com' } });
  const [problem] = analyse(data);

  assert.equal(problem.patch, null);
  assert.match(problem.message, /no users document/);
});

test('a category with an unknown icon or no keywords is repaired', () => {
  const data = healthy();
  data.categories[0].data = { categoryName: 'Food', icon: 'rocket' };
  const patches = analyse(data).map((p) => p.patch.data);

  assert.deepEqual(patches, [{ icon: 'category' }, { keywords: [] }]);
});

test('a notification with no status or type gets the defaults', () => {
  const data = healthy();
  data.notifications[0].data = { studentId: 'u1' };
  const [problem] = analyse(data);

  assert.deepEqual(problem.patch.data, { status: 'unread', type: 'warning' });
});

test('a shopping list without createdAt gets a server timestamp', () => {
  const data = healthy();
  data.shoppingLists[0].data = { studentId: 'u1' };
  data.shoppingLists[0].items[0].data = { price: 3 };
  const patches = analyse(data).map((p) => p.patch.data);

  assert.deepEqual(patches, [
    { createdAt: SERVER_TIMESTAMP },
    { listId: 'u1', inputMethod: 'manual' },
  ]);
});

test('budget problems are reported, never guessed', () => {
  const data = healthy();
  data.budgets[0].data = { studentId: 'u1', amount: -5, period: 'daily' };
  const problems = analyse(data);

  assert.ok(problems.length >= 3);
  assert.ok(problems.every((p) => p.patch === null));
});

test('an active budget that no longer exists is reported', () => {
  const data = healthy();
  data.users[0].settings = [{ id: 'budget', data: { activeBudgetId: 'zzz' } }];
  const [problem] = analyse(data);

  assert.match(problem.message, /does not exist/);
});

test('a profile without the verification flag gets false, not true', () => {
  const data = healthy();
  delete data.users[0].data.emailVerificationRequired;
  const [problem] = analyse(data);

  assert.deepEqual(problem.patch.data, { emailVerificationRequired: false });
});

test('an expense pointing at a missing receipt photo has the link cleared', () => {
  const data = healthy();
  data.expenses[0].data.receiptId = 'gone';
  const [problem] = analyse(data);

  assert.deepEqual(problem.patch.data, { receiptId: null });
});

test('a receipt photo that an expense uses is fine', () => {
  const data = healthy();
  data.receipts = [{ id: 'r1', data: { studentId: 'u1', imageBase64: 'AAAA' } }];
  data.expenses[0].data.receiptId = 'r1';

  assert.deepEqual(analyse(data), []);
});

test('a receipt photo nobody uses is reported, not deleted', () => {
  const data = healthy();
  data.receipts = [{ id: 'r1', data: { studentId: 'u1', imageBase64: 'AAAA' } }];
  const [problem] = analyse(data);

  assert.equal(problem.patch, null);
  assert.match(problem.message, /no expense points at this photo/);
});

test('a receipt with no owner or no photo is reported', () => {
  const data = healthy();
  data.receipts = [{ id: 'r1', data: {} }];
  data.expenses[0].data.receiptId = 'r1';
  const found = analyse(data);

  assert.equal(found.length, 2);
  assert.ok(found.every((p) => p.patch === null));
});
