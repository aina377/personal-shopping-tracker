// Pure checks for the data in Firestore. No Firebase code here, so the rules
// can be tested with plain objects (see audit_rules.test.mjs).
//
// `analyse(data)` returns a list of problems. A problem with a `patch` is safe
// to apply automatically (it only fills in a missing or legacy field). A problem
// without one needs a person to decide, so it is only reported.

/** Replaced by a server timestamp when a patch is applied. */
export const SERVER_TIMESTAMP = '__serverTimestamp__';

const USERNAME = /^[a-z0-9_.]{3,20}$/;
const ROLES = ['student', 'admin'];
const PERIODS = ['weekly', 'monthly'];
const SOURCES = ['manual', 'receipt'];
const NOTIFICATION_TYPES = ['warning', 'exceeded'];
const NOTIFICATION_STATUSES = ['unread', 'read'];

/** Icon names the app can draw (`CategoryIcons.available`). */
export const CATEGORY_ICONS = [
  'category', 'restaurant', 'directions_bus', 'school', 'sim_card',
  'local_grocery_store', 'spa', 'checkroom', 'shopping_cart', 'movie',
  'local_hospital', 'sports_soccer', 'flight', 'home_work', 'pets',
  'card_giftcard', 'savings', 'build',
];

const isText = (value) => typeof value === 'string' && value.trim() !== '';
const isNumber = (value) => typeof value === 'number' && Number.isFinite(value);
const has = (data, key) => data[key] !== undefined && data[key] !== null;

/**
 * @param {{
 *   users: {id: string, data: object, settings?: {id: string, data: object}[]}[],
 *   usernames: {id: string, data: object}[],
 *   categories: {id: string, data: object}[],
 *   expenses: {id: string, data: object}[],
 *   budgets: {id: string, data: object}[],
 *   notifications: {id: string, data: object}[],
 *   receipts: {id: string, data: object}[],
 *   shoppingLists: {id: string, data: object, items?: {id: string, data: object}[]}[],
 * }} data
 */
export function analyse(data) {
  const problems = [];
  const report = (where, message) =>
    problems.push({ where, message, patch: null });
  const fix = (where, message, path, patch) =>
    problems.push({ where, message, patch: { path, data: patch } });

  const usersById = new Map(data.users.map((u) => [u.id, u.data]));
  const usernameDocs = new Map(data.usernames.map((u) => [u.id, u.data]));
  const categoriesById = new Map(data.categories.map((c) => [c.id, c.data]));
  const budgetIds = new Set(data.budgets.map((b) => b.id));
  const receiptsById = new Map((data.receipts ?? []).map((r) => [r.id, r.data]));
  const usedReceiptIds = new Set(
    data.expenses.map((e) => e.data.receiptId).filter((id) => isText(id)),
  );
  const categoryIdByName = new Map();
  for (const category of data.categories) {
    const name = String(category.data.categoryName ?? '').trim().toLowerCase();
    // A name used twice is ambiguous, so it is never used to guess an id.
    categoryIdByName.set(name, categoryIdByName.has(name) ? null : category.id);
  }

  // ---- users -------------------------------------------------------------
  for (const { id, data: user, settings = [] } of data.users) {
    const where = `users/${id}`;

    if (!has(user, 'role')) {
      fix(where, 'has no role (the rules need one); set to "student"', where, {
        role: 'student',
      });
    } else if (!ROLES.includes(user.role)) {
      report(where, `role "${user.role}" is neither student nor admin`);
    }
    if (!isText(user.email)) report(where, 'has no email address');

    if (typeof user.emailVerificationRequired !== 'boolean') {
      // Missing means "not required", which is what the app already assumes, so
      // writing false changes nothing for the account and only completes it.
      fix(where, 'has no emailVerificationRequired field; set to false', where, {
        emailVerificationRequired: false,
      });
    }

    const username = user.username;
    if (username === undefined) {
      fix(where, 'has no username field; set to "" (none yet)', where, {
        username: '',
      });
    } else if (username !== '') {
      if (!USERNAME.test(String(username))) {
        report(where, `username "${username}" is not a valid username`);
      } else {
        const mapping = usernameDocs.get(username);
        if (!mapping) {
          fix(
            where,
            `username "${username}" has no usernames/${username} document, so ` +
              'it cannot be used to log in; create it',
            `usernames/${username}`,
            { uid: id, email: user.email ?? '' },
          );
        } else if (mapping.uid !== id) {
          report(
            where,
            `username "${username}" belongs to another account ` +
              `(usernames/${username}.uid is ${mapping.uid})`,
          );
        }
      }
    }

    for (const setting of settings) {
      const path = `${where}/settings/${setting.id}`;
      if (setting.id !== 'budget') {
        report(path, 'unexpected settings document (the app only uses "budget")');
      } else if (
        isText(setting.data.activeBudgetId) &&
        !budgetIds.has(setting.data.activeBudgetId)
      ) {
        report(path, `activeBudgetId ${setting.data.activeBudgetId} does not exist`);
      }
    }
  }

  // ---- usernames ---------------------------------------------------------
  for (const { id, data: mapping } of data.usernames) {
    const where = `usernames/${id}`;
    if (!USERNAME.test(id)) {
      report(where, 'is not a valid username (3 to 20 of a-z 0-9 _ .)');
    }
    const owner = usersById.get(mapping.uid);
    if (!owner) {
      report(where, `points at ${mapping.uid}, which has no users document`);
      continue;
    }
    if (owner.username !== id) {
      report(
        where,
        `belongs to ${mapping.uid}, whose username is "${owner.username ?? ''}"`,
      );
    }
    if (isText(owner.email) && mapping.email !== owner.email) {
      fix(
        where,
        `email "${mapping.email ?? ''}" differs from the account email`,
        where,
        { email: owner.email },
      );
    }
  }

  // ---- categories --------------------------------------------------------
  for (const { id, data: category } of data.categories) {
    const where = `categories/${id}`;
    if (!isText(category.categoryName)) report(where, 'has no categoryName');
    if (!CATEGORY_ICONS.includes(category.icon)) {
      fix(
        where,
        `icon "${category.icon ?? ''}" is not one the app can draw; use "category"`,
        where,
        { icon: 'category' },
      );
    }
    if (!Array.isArray(category.keywords)) {
      fix(where, 'has no keywords list; set to []', where, { keywords: [] });
    }
  }

  // ---- expenses ----------------------------------------------------------
  for (const { id, data: expense } of data.expenses) {
    const where = `expenses/${id}`;
    const patch = {};
    const notes = [];

    if (!isText(expense.studentId)) {
      if (isText(expense.userId)) {
        patch.studentId = expense.userId;
        notes.push('studentId is missing (legacy userId); copy it');
      } else {
        report(where, 'has no studentId, so no one can read it');
      }
    } else if (!usersById.has(expense.studentId)) {
      report(where, `belongs to ${expense.studentId}, who has no users document`);
    }

    const storedName =
      expense.categoryNameSnapshot ?? expense.categoryName ?? expense.category;
    if (!isText(expense.categoryNameSnapshot) && isText(storedName)) {
      patch.categoryNameSnapshot = storedName;
      notes.push('categoryNameSnapshot is missing (legacy name); copy it');
    }

    if (!isText(expense.categoryId)) {
      const guess = categoryIdByName.get(String(storedName ?? '').trim().toLowerCase());
      if (guess) {
        patch.categoryId = guess;
        notes.push(`categoryId is missing; matched "${storedName}" to ${guess}`);
      } else {
        report(where, 'has no categoryId and its name matches no single category');
      }
    } else if (!categoriesById.has(expense.categoryId)) {
      report(
        where,
        `categoryId "${expense.categoryId}" is not in the catalogue ` +
          '(shown as Uncategorized)',
      );
    }

    if (!has(expense, 'dateTime') && has(expense, 'date')) {
      patch.dateTime = expense.date;
      notes.push('dateTime is missing (legacy date); copy it');
    } else if (!has(expense, 'dateTime')) {
      report(where, 'has no dateTime');
    }
    if (!isNumber(expense.price) || expense.price <= 0) {
      report(where, `price ${JSON.stringify(expense.price)} is not a positive number`);
    }
    if (!Number.isInteger(expense.quantity) || expense.quantity < 1) {
      if (expense.quantity === undefined) {
        patch.quantity = 1;
        notes.push('quantity is missing; set to 1');
      } else {
        report(where, `quantity ${JSON.stringify(expense.quantity)} is not a whole number from 1`);
      }
    }
    if (expense.source !== undefined && !SOURCES.includes(expense.source)) {
      report(where, `source "${expense.source}" is neither manual nor receipt`);
    }
    if (isText(expense.receiptId) && !receiptsById.has(expense.receiptId)) {
      // The photo is gone (deleted by hand or never stored). Pointing at
      // nothing only makes the app look for it, so the link is cleared.
      patch.receiptId = null;
      notes.push(`receiptId ${expense.receiptId} has no receipts document; clear it`);
    }
    if (expense.receiptId === undefined) {
      patch.receiptId = null;
      notes.push('receiptId is missing; set to null (no photo)');
    }
    if (typeof expense.hasTime !== 'boolean') {
      patch.hasTime = true;
      notes.push('hasTime is missing; set to true (older expenses had a time)');
    }

    if (Object.keys(patch).length > 0) {
      fix(where, notes.join('; '), where, patch);
    }
  }

  // ---- receipts ----------------------------------------------------------
  for (const { id, data: receipt } of data.receipts ?? []) {
    const where = `receipts/${id}`;
    if (!isText(receipt.studentId)) {
      report(where, 'has no studentId, so no one can read it');
    } else if (!usersById.has(receipt.studentId)) {
      report(where, `belongs to ${receipt.studentId}, who has no users document`);
    }
    if (!isText(receipt.imageBase64)) report(where, 'has no photo');
    if (!usedReceiptIds.has(id)) {
      report(where, 'no expense points at this photo (it can be deleted)');
    }
  }

  // ---- budgets -----------------------------------------------------------------
  for (const { id, data: budget } of data.budgets) {
    const where = `budgets/${id}`;
    if (!isText(budget.studentId)) {
      report(where, 'has no studentId, so no one can read it');
    } else if (!usersById.has(budget.studentId)) {
      report(where, `belongs to ${budget.studentId}, who has no users document`);
    }
    if (!isNumber(budget.amount) || budget.amount <= 0) {
      report(where, `amount ${JSON.stringify(budget.amount)} is not a positive number`);
    }
    if (!PERIODS.includes(budget.period)) {
      report(where, `period "${budget.period ?? ''}" is neither weekly nor monthly`);
    }
    if (!has(budget, 'startDate') || !has(budget, 'endDate')) {
      report(where, 'has no startDate or endDate');
    }
  }

  // ---- notifications -----------------------------------------------------
  for (const { id, data: note } of data.notifications) {
    const where = `notifications/${id}`;
    if (!isText(note.studentId)) {
      report(where, 'has no studentId, so no one can read it');
      continue;
    }
    const patch = {};
    if (!NOTIFICATION_STATUSES.includes(note.status)) patch.status = 'unread';
    if (!NOTIFICATION_TYPES.includes(note.type)) patch.type = 'warning';
    if (Object.keys(patch).length > 0) {
      fix(where, 'has a missing or unknown status/type; use the defaults', where, patch);
    }
  }

  // ---- shopping lists ----------------------------------------------------
  for (const { id, data: list, items = [] } of data.shoppingLists) {
    const where = `shoppingLists/${id}`;
    const patch = {};
    if (list.studentId !== id) patch.studentId = id;
    if (!has(list, 'createdAt')) patch.createdAt = SERVER_TIMESTAMP;
    if (!usersById.has(id)) {
      report(where, 'belongs to a student who has no users document');
    }
    if (Object.keys(patch).length > 0) {
      fix(where, 'is missing studentId or createdAt; fill them in', where, patch);
    }

    for (const item of items) {
      const itemWhere = `${where}/items/${item.id}`;
      const itemPatch = {};
      if (item.data.listId !== id) itemPatch.listId = id;
      if (!['manual', 'image'].includes(item.data.inputMethod)) {
        itemPatch.inputMethod = 'manual';
      }
      if (Object.keys(itemPatch).length > 0) {
        fix(itemWhere, 'is missing listId or inputMethod; fill them in', itemWhere, itemPatch);
      }
      if (!isNumber(item.data.price) || item.data.price < 0) {
        report(itemWhere, `price ${JSON.stringify(item.data.price)} is not a number`);
      }
    }
  }

  return problems;
}
