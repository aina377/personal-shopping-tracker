'use strict';

const assert = require('node:assert/strict');
const { test } = require('node:test');

const { CHANNEL_ID, buildBody, buildMessage, deadTokens } = require('./message');

const alert = {
  studentId: 'student-1',
  title: 'Budget Exceeded',
  message: 'You have exceeded your weekly budget by RM 12.00.',
  type: 'exceeded',
};

test('the push carries the stored title and message', () => {
  const message = buildMessage({
    notificationId: 'abc123',
    alert,
    tokens: ['t1', 't2'],
  });

  assert.deepEqual(message.tokens, ['t1', 't2']);
  assert.equal(message.notification.title, 'Budget Exceeded');
  assert.equal(message.notification.body, alert.message); // no extra fields stored
  assert.deepEqual(message.data, { notificationId: 'abc123', type: 'exceeded' });
});

test('a new alert reads like the on-device one', () => {
  const body = buildBody({
    message: 'You have used 98% of your monthly budget (RM1769.93 of RM1800.00).',
    budgetPeriod: 'monthly',
    budgetPeriodStart: new Date(2026, 11, 1),
    budgetPeriodEnd: new Date(2026, 11, 31),
    itemName: 'AIK CHEONG',
    categoryName: 'Groceries',
    expenseDate: new Date(2026, 11, 30),
    topCategoryName: 'Groceries',
    topCategoryTotal: 780.4,
  });

  assert.equal(
    body,
    'You have used 98% of your monthly budget (RM1769.93 of RM1800.00).\n' +
      'Monthly budget, 01/12/2026 - 31/12/2026.' +
      ' After: AIK CHEONG (Groceries), 30/12/2026. Top: Groceries RM 780.40.',
  );
});

test('an alert raised by a budget change names the change', () => {
  const body = buildBody({
    message: 'You have exceeded your monthly budget by RM 10.00.',
    budgetPeriod: 'monthly',
    budgetPeriodStart: new Date(2026, 11, 1),
    budgetPeriodEnd: new Date(2026, 11, 31),
    causeText: 'This alert came after you changed your monthly budget to RM 1800.00.',
  });

  assert.match(body, / After you changed your monthly budget to RM 1800\.00\.$/);
});

test('an older alert keeps its stored message', () => {
  assert.equal(buildBody({ message: 'Old text' }), 'Old text');
});

test('the push uses the app channel, the alert tag and a public lock screen', () => {
  const { android } = buildMessage({
    notificationId: 'abc123',
    alert,
    tokens: ['t1'],
  });

  assert.equal(android.priority, 'high');
  assert.equal(android.notification.channelId, CHANNEL_ID);
  assert.equal(android.notification.tag, 'abc123');
  assert.equal(android.notification.visibility, 'public');
});

test('a missing title or message still produces a valid push', () => {
  const message = buildMessage({
    notificationId: 'abc123',
    alert: { studentId: 'student-1' },
    tokens: ['t1'],
  });

  assert.equal(message.notification.title, 'Budget alert');
  assert.equal(message.notification.body, '');
  assert.equal(message.data.type, '');
});

test('only tokens FCM says are gone are reported as dead', () => {
  const tokens = ['ok', 'gone', 'invalid', 'busy'];
  const responses = [
    { success: true },
    { success: false, error: { code: 'messaging/registration-token-not-registered' } },
    { success: false, error: { code: 'messaging/invalid-registration-token' } },
    { success: false, error: { code: 'messaging/internal-error' } },
  ];

  assert.deepEqual(deadTokens(tokens, responses), ['gone', 'invalid']);
});
