// functions/index.js
const functions = require('firebase-functions');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();
const fcm = admin.messaging();

/**
 * Add an in-app inbox notification for a user.
 * Collection: users/{uid}/notifications
 */
async function addInbox(uid, data) {
  await db
    .collection('users')
    .doc(uid)
    .collection('notifications')
    .add({
      ...data,
      read: false,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
}

/**
 * Collect all FCM tokens for the provided user IDs.
 * Tokens stored at: users/{uid}/fcmTokens/{tokenDocId} { token, platform, updatedAt }
 */
async function tokensForUsers(uids) {
  const tokens = new Set();
  for (const uid of uids) {
    const snap = await db
      .collection('users')
      .doc(uid)
      .collection('fcmTokens')
      .get();
    snap.forEach((doc) => {
      const t = doc.get('token');
      if (t) tokens.add(t);
    });
  }
  return Array.from(tokens);
}

/** Great-circle distance (km) via haversine */
function distanceKm(aLat, aLng, bLat, bLng) {
  const R = 6371; // km
  const dLat = ((bLat - aLat) * Math.PI) / 180;
  const dLng = ((bLng - aLng) * Math.PI) / 180;
  const s1 =
    Math.sin(dLat / 2) ** 2 +
    Math.cos((aLat * Math.PI) / 180) *
      Math.cos((bLat * Math.PI) / 180) *
      Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(s1));
}

/**
 * 1) Notify ADMINS when a new market is created with status === 'pending'
 *    Triggers on markets/{marketId} creation.
 */
exports.notifyAdminsOnPending = functions.firestore
  .document('markets/{marketId}')
  .onCreate(async (snap, context) => {
    const d = snap.data() || {};
    const status = d.status || 'pending';
    if (status !== 'pending') return;

    // Find admins (users where roles array contains 'admin')
    const adminsSnap = await db
      .collection('users')
      .where('roles', 'array-contains', 'admin')
      .get();
    const adminUids = adminsSnap.docs.map((doc) => doc.id);
    if (adminUids.length === 0) return;

    const tokens = await tokensForUsers(adminUids);
    const title = 'New market needs review';
    const body = `${d.name || 'A market'} was submitted for approval`;

    // Inbox for each admin
    await Promise.all(
      adminUids.map((uid) =>
        addInbox(uid, {
          type: 'admin',
          title,
          body,
          marketId: context.params.marketId,
        })
      )
    );

    if (tokens.length > 0) {
      await fcm.sendMulticast({
        tokens,
        notification: { title, body },
        data: {
          type: 'admin',
          marketId: context.params.marketId,
          status: 'pending',
        },
      });
    }
  });

/**
 * 2) Notify the ORGANIZER when a market moves from pending -> approved/rejected
 *    Triggers on markets/{marketId} update.
 */
exports.notifyOwnerOnDecision = functions.firestore
  .document('markets/{marketId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data() || {};
    const after = change.after.data() || {};

    const wasPending = (before.status || 'pending') === 'pending';
    const nowStatus = after.status;
    const decisionHappened =
      wasPending && (nowStatus === 'approved' || nowStatus === 'rejected');
    if (!decisionHappened) return;

    const ownerUid = after.ownerUid;
    if (!ownerUid) return;

    const tokens = await tokensForUsers([ownerUid]);
    const approved = nowStatus === 'approved';
    const title = approved
      ? 'Your market was approved 🎉'
      : 'Your market was rejected';
    const body = `${after.name || 'Your market'} has been ${nowStatus}.`;

    await addInbox(ownerUid, {
      type: 'organizer',
      title,
      body,
      marketId: context.params.marketId,
      decision: nowStatus,
    });

    if (tokens.length > 0) {
      await fcm.sendMulticast({
        tokens,
        notification: { title, body },
        data: {
          type: 'organizer',
          marketId: context.params.marketId,
          status: nowStatus,
        },
      });
    }
  });

/**
 * 3) Notify CUSTOMERS within 25 km when a market becomes approved
 *    Triggers on markets/{marketId} update (only on first approval).
 *
 *    Assumes users/{uid} has:
 *      lastLocation: { lat: number, lng: number }
 *    and that each device has registered an FCM token under:
 *      users/{uid}/fcmTokens/{tokenDoc}
 */
exports.notifyNearbyOnApproved = functions.firestore
  .document('markets/{marketId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data() || {};
    const after = change.after.data() || {};

    const becameApproved =
      before.status !== 'approved' && after.status === 'approved';
    if (!becameApproved) return;

    const loc = after.latLng || {};
    const marketLat = typeof loc.lat === 'number' ? loc.lat : null;
    const marketLng = typeof loc.lng === 'number' ? loc.lng : null;
    if (marketLat == null || marketLng == null) return;

    // Pull a capped set of users who have a lastLocation to filter in memory.
    // For large scale, migrate to geohash-based geoqueries (e.g., geofirestore).
    const usersSnap = await db
      .collection('users')
      .where('lastLocation', '!=', null)
      .limit(2000) // safety cap to avoid huge scans
      .get();

    const nearbyUids = [];
    usersSnap.forEach((doc) => {
      const u = doc.data() || {};
      const ll = u.lastLocation || {};
      if (typeof ll.lat !== 'number' || typeof ll.lng !== 'number') return;
      const dKm = distanceKm(marketLat, marketLng, ll.lat, ll.lng);
      if (dKm <= 25) nearbyUids.push(doc.id);
    });

    if (nearbyUids.length === 0) return;

    const tokens = await tokensForUsers(nearbyUids);
    const title = 'New market near you';
    const body = `${after.name || 'A market'} is now open nearby`;

    await Promise.all(
      nearbyUids.map((uid) =>
        addInbox(uid, {
          type: 'customer',
          title,
          body,
          marketId: context.params.marketId,
          radiusKm: 25,
        })
      )
    );

    if (tokens.length > 0) {
      await fcm.sendMulticast({
        tokens,
        notification: { title, body },
        data: {
          type: 'customer',
          marketId: context.params.marketId,
          radiusKm: '25',
        },
      });
    }
  });
