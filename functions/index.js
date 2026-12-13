'use strict';

const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { logger } = require('firebase-functions');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');

const { buildMessage, deadTokens } = require('./message');

initializeApp();

/**
 * Sends a push to every phone the student is signed in on whenever a budget
 * alert is stored in `notifications`.
 *
 * The app stores each phone's FCM token at `users/{uid}/devices/{token}`. The
 * region matches the Firestore database (asia-southeast1) so the trigger and
 * the data stay in the same place.
 */
exports.sendBudgetAlertPush = onDocumentCreated(
  { document: 'notifications/{notificationId}', region: 'asia-southeast1' },
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;

    const alert = snapshot.data();
    const studentId = alert.studentId;
    if (typeof studentId !== 'string' || studentId.length === 0) return;

    const firestore = getFirestore();
    const devices = firestore
      .collection('users')
      .doc(studentId)
      .collection('devices');

    const tokens = (await devices.get()).docs
      .map((document) => document.get('token'))
      .filter((token) => typeof token === 'string' && token.length > 0);

    if (tokens.length === 0) {
      logger.info('No registered device for the student; push skipped.', {
        notificationId: event.params.notificationId,
      });
      return;
    }

    const response = await getMessaging().sendEachForMulticast(
      buildMessage({
        notificationId: event.params.notificationId,
        alert,
        tokens,
      }),
    );

    logger.info('Budget alert push sent.', {
      notificationId: event.params.notificationId,
      sent: response.successCount,
      failed: response.failureCount,
    });

    const stale = deadTokens(tokens, response.responses);
    await Promise.all(stale.map((token) => devices.doc(token).delete()));
  },
);
