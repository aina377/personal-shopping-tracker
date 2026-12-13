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
      body: String(alert.message ?? ''),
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

module.exports = { CHANNEL_ID, buildMessage, deadTokens };
