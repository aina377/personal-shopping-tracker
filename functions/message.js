'use strict';

// Must match LocalPushNotificationService.channelId in the Flutter app. The
// channel is created by the app on start-up, so the push lands on the same
// high-importance channel as the on-device alert.
const CHANNEL_ID = 'budget_alerts';

// Tokens FCM reports as permanently unusable. They are deleted so the next
// alert does not try them again.
const DEAD_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

/** dd/mm/yyyy from a Firestore Timestamp, a Date or nothing. */
function formatDate(value) {
  const date = typeof value?.toDate === 'function' ? value.toDate() : value;
  if (!(date instanceof Date) || Number.isNaN(date.getTime())) return '';
  const pad = (n) => String(n).padStart(2, '0');
  return `${pad(date.getDate())}/${pad(date.getMonth() + 1)}/${date.getFullYear()}`;
}

/**
 * The text shown on the phone. It reads like the on-device alert in the app:
 *
 *   You have used 98% of your monthly budget (RM1769.93 of RM1800.00).
 *   Monthly budget, 01/12/2026 - 31/12/2026. After: AIK CHEONG (Groceries),
 *   30/12/2026. Top: Groceries RM 780.40.
 *
 * The status sentence is first because the lock screen shows only that line.
 *
 * Older alerts, stored before these fields existed, keep just the message.
 */
function buildBody(alert) {
  const message = String(alert.message ?? '');
  const period = String(alert.budgetPeriod ?? '');
  const start = formatDate(alert.budgetPeriodStart);
  const end = formatDate(alert.budgetPeriodEnd);
  const head =
    period && start && end
      ? `\n${period.charAt(0).toUpperCase()}${period.slice(1)} budget, ${start} - ${end}.`
      : '';

  let after = '';
  const cause = String(alert.causeText ?? '');
  if (cause) {
    after = ` ${cause.replace(/^This alert came after /, 'After ')}`;
  } else if (alert.itemName) {
    const category = alert.categoryName ? ` (${alert.categoryName})` : '';
    const date = formatDate(alert.expenseDate);
    after = ` After: ${alert.itemName}${category}${date ? `, ${date}` : ''}.`;
  }

  const top = alert.topCategoryName
    ? ` Top: ${alert.topCategoryName} RM ${Number(alert.topCategoryTotal ?? 0).toFixed(2)}.`
    : '';
  return `${message}${head}${after}${top}`;
}

/**
 * Builds the multicast message for one stored budget alert.
 *
 * `tag` is the alert's document id. The app shows its own on-device alert with
 * the same tag, so when both arrive on the phone that raised the alert the
 * second one replaces the first instead of appearing twice.
 */
function buildMessage({ notificationId, alert, tokens }) {
  return {
    tokens,
    notification: {
      title: String(alert.title ?? 'Budget alert'),
      body: buildBody(alert),
    },
    data: {
      notificationId,
      type: String(alert.type ?? ''),
    },
    android: {
      priority: 'high',
      // Stop trying to deliver an alert that is more than six hours old.
      ttl: 6 * 60 * 60 * 1000,
      notification: {
        channelId: CHANNEL_ID,
        tag: notificationId,
        // Lets the alert show in full on the lock screen.
        visibility: 'public',
      },
    },
  };
}

/** Tokens whose send failed because the token is no longer valid. */
function deadTokens(tokens, responses) {
  return tokens.filter((_, index) => {
    const error = responses[index]?.error;
    return error !== undefined && DEAD_TOKEN_CODES.has(error.code);
  });
}

module.exports = { CHANNEL_ID, buildBody, buildMessage, deadTokens };
