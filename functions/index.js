// functions/index.js
const functions = require('firebase-functions');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();
const fcm = admin.messaging();

/** ------------------------------------------------------------------ */
/** Utilities                                                          */
/** ------------------------------------------------------------------ */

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

/** Normalize roles field (can be string/array/undefined) to an array */
function normalizeRoles(u) {
  const r = (u && u.roles) ? u.roles : undefined;
  if (Array.isArray(r)) return r.slice();
  if (typeof r === 'string' && r) return [r];
  return [];
}

/**
 * Promote a user to organizer if not already, and clear the request flag.
 * Returns true if the promotion happened in this call.
 */
async function promoteOrganizerIfNeeded(uid) {
  let promoted = false;
  await db.runTransaction(async (tx) => {
    const userRef = db.collection('users').doc(uid);
    const snap = await tx.get(userRef);
    const u = snap.data() || {};
    const roles = normalizeRoles(u);

    if (!roles.includes('organizer')) {
      roles.push('organizer');
      promoted = true;
    }

    tx.set(
      userRef,
      {
        roles,
        organizerRequested: false,
        organizerApprovedAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  });
  return promoted;
}

/** Send the "You're now an organizer" inbox + FCM notification */
async function notifyCongratsOrganizer(uid) {
  const title = 'You are now an organizer 🎉';
  const body = 'Congratulations! You are a Market organizer now.';

  await addInbox(uid, { type: 'system', title, body });

  const tokens = await tokensForUsers([uid]);
  if (tokens.length > 0) {
    await fcm.sendMulticast({
      tokens,
      notification: { title, body },
      data: { type: 'system', role: 'organizer' },
    });
  }
}

/** ------------------------------------------------------------------ */
/** Triggers                                                            */
/** ------------------------------------------------------------------ */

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

    // Find admins – support roles as array or string
    const [byArray, byString] = await Promise.all([
      db.collection('users').where('roles', 'array-contains', 'admin').get(),
      db.collection('users').where('roles', '==', 'admin').get(),
    ]);
    const adminUids = [
      ...new Set([
        ...byArray.docs.map((doc) => doc.id),
        ...byString.docs.map((doc) => doc.id),
      ]),
    ];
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
 *    Also promotes the owner to organizer on approval and sends a "Congrats" notification.
 */
exports.notifyOwnerOnDecision = functions.firestore
  .document('markets/{marketId}')
  .onUpdate(async (change, context) => {
    const before = change.before.data() || {};
    const theAfter = change.after.data() || {};

    const wasPending = (before.status || 'pending') === 'pending';
    const nowStatus = theAfter.status;
    const decisionHappened =
      wasPending && (nowStatus === 'approved' || nowStatus === 'rejected');
    if (!decisionHappened) return;

    const ownerUid = theAfter.ownerUid;
    if (!ownerUid) return;

    // 2a) Notify owner about the market decision (inbox + push)
    const tokens = await tokensForUsers([ownerUid]);
    const approved = nowStatus === 'approved';
    const title = approved
      ? 'Your market was approved 🎉'
      : 'Your market was rejected';
    const body = `${theAfter.name || 'Your market'} has been ${nowStatus}.`;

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

    // 2b) If approved, promote user to organizer (if needed) and send "Congrats" notification
    if (approved) {
      const promoted = await promoteOrganizerIfNeeded(ownerUid);
      if (promoted) {
        await notifyCongratsOrganizer(ownerUid);
      }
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
    // For scale, migrate to geohash-based geoqueries.
    const usersSnap = await db
      .collection('users')
      .where('lastLocation', '!=', null)
      .limit(2000)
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
