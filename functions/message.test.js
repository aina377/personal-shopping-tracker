'use strict';

const assert = require('node:assert/strict');
const { test } = require('node:test');

const { CHANNEL_ID, buildMessage, deadTokens } = require('./message');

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
  assert.equal(message.notification.body, alert.message);
  assert.deepEqual(message.data, { notificationId: 'abc123', type: 'exceeded' });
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
