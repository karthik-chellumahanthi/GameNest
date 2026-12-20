const crypto = require('node:crypto');
const { rewardPrice, summarizePass, matchesRewardDebit, isSubscriptionEntitled } = require('./reward-policy');
const { setGlobalOptions } = require('firebase-functions/v2');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onMessagePublished } = require('firebase-functions/v2/pubsub');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

setGlobalOptions({ region: 'asia-south1' });

admin.initializeApp();
const db = admin.firestore();
const { Timestamp } = admin.firestore;

const PLAY_PACKAGE_NAME = 'com.karthik.gamenest';
const PLAY_RTDN_TOPIC = 'gamenest-play-rtdn';

/**
 * Canonical list of all 36 current GameNest game IDs
 * (7 standalone games + 29 arcade games).
 */
const CURRENT_GAME_IDS = [
  'memory',
  'tictactoe',
  'sudoku',
  'fruit_merge',
  'chess',
  'emoji_pop',
  'ludo',
  'balance_cargo',
  'beat_echo',
  'block_blast',
  'boxes',
  'bricks',
  'bubble_blast',
  'checkers',
  'color_connect',
  'connect_four',
  'gem_crush',
  'jump_garden',
  'lamp_circuit',
  'mines',
  'nonogram',
  'number_merge',
  'orbit_hop',
  'parcel_sprint',
  'pipe_garden',
  'pocket_curling',
  'reversi',
  'shadow_courier',
  'signal_sort',
  'sky_dash',
  'sliding',
  'snake',
  'solitaire',
  'tower',
  'tube_sort',
  'word_search',
];

const PASS_CATALOG = {
  ad_free_monthly: {
    productId: 'ad_free_monthly',
    passType: 'monthly',
    isSubscription: true,
    durationDays: 30,
    priceInr: 15,
    autoRenewing: true,
  },
  ad_free_yearly: {
    productId: 'ad_free_yearly',
    passType: 'yearly',
    isSubscription: true,
    durationDays: 365,
    priceInr: 120,
    autoRenewing: true,
  },
  ad_free_lifetime: {
    productId: 'ad_free_lifetime',
    passType: 'lifetime',
    isSubscription: false,
    durationDays: null,
    priceInr: 230,
    autoRenewing: false,
  },
};

const COIN_CATALOG = {
  coins_100: { productId: 'coins_100', coins: 100, priceInr: 12 },
  coins_230: { productId: 'coins_230', coins: 230, priceInr: 25 },
  coins_450: { productId: 'coins_450', coins: 450, priceInr: 40 },
};

function requireUid(request) {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Please sign in to continue.');
  }
  return uid;
}

function sanitizeShortId(value, fieldName, maxLen = 64) {
  if (typeof value !== 'string') {
    throw new HttpsError('invalid-argument', `${fieldName} must be a string.`);
  }
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > maxLen) {
    throw new HttpsError(
      'invalid-argument',
      `${fieldName} must be between 1 and ${maxLen} characters.`,
    );
  }
  return trimmed;
}

function sanitizeRequestId(value) {
  if (value === undefined || value === null || value === '') return null;
  if (typeof value !== 'string' || !/^[a-zA-Z0-9_-]{8,64}$/.test(value)) {
    throw new HttpsError('invalid-argument', 'Invalid requestId format.');
  }
  return value;
}

function generateTenDigitCode() {
  return crypto.randomInt(1000000000, 10000000000).toString();
}

function resolveAuthProvider(userRecord) {
  const providers = (userRecord.providerData || []).map((p) => p.providerId);
  return providers.includes('google.com') ? 'google' : 'password';
}

async function ensurePassPolicyDoc() {
  const policyRef = db.doc('appConfig/passPolicy');
  const snap = await policyRef.get();
  if (!snap.exists) {
    const defaults = {
      includeCurrentAndFutureByDefault: true,
      excludedGameIds: [],
    };
    await policyRef.set(defaults);
    return defaults;
  }
  const data = snap.data() || {};
  return {
    includeCurrentAndFutureByDefault:
      data.includeCurrentAndFutureByDefault !== false,
    excludedGameIds: Array.isArray(data.excludedGameIds)
      ? data.excludedGameIds.filter((id) => typeof id === 'string')
      : [],
  };
}

async function readLiveAccount(tx, userRef) {
  const user = await tx.get(userRef);
  if (!user.exists || (await tx.get(db.collection('accountDeletionJobs').doc(userRef.id))).exists) {
    throw new HttpsError('not-found', 'Account is unavailable or being deleted.');
  }
  return user.data();
}

function passGrant(purchase) {
  return {
    activePurchaseId: purchase.purchaseId,
    productId: purchase.productId,
    passType: purchase.passType,
    isActive: true,
    status: purchase.status,
    purchasedAt: purchase.startedAt,
    startsAt: purchase.startedAt,
    expiresAt: purchase.expiresAt || null,
    autoRenewing: purchase.autoRenewing === true,
    includeFutureGames: purchase.includeFutureGames !== false,
    coveredGameIds: purchase.coveredGameIds || [],
    excludedGameIds: purchase.excludedGameIds || [],
  };
}

// Older profiles only held one pass. Recover the current order for each
// token once, without reactivating obsolete orders from purchase history.
async function readPassGrants(tx, userRef, current) {
  if (Array.isArray(current.activeGrants)) return current.activeGrants;
  const grants = new Map();
  if (current.isActive) grants.set(current.activePurchaseId, current);
  const tokens = await tx.get(db.collection('purchaseTokens')
    .where('uid', '==', userRef.id).where('purchaseType', '==', 'pass'));
  for (const doc of tokens.docs) {
    const token = doc.data();
    if (!token.purchaseId) continue;
    if (!token.granted) {
      grants.delete(token.purchaseId);
      continue;
    }
    const saved = await tx.get(userRef.collection('purchases').doc(token.purchaseId));
    if (saved.exists) grants.set(token.purchaseId, passGrant(saved.data()));
  }
  return [...grants.values()];
}

async function deleteCollectionInBatches(colRef) {
  while (true) {
    const snap = await colRef.limit(400).get();
    if (snap.empty) break;
    const batch = db.batch();
    for (const doc of snap.docs) {
      batch.delete(doc.ref);
    }
    await batch.commit();
  }
}

async function purgeSingleUser(uid, accountCode) {
  // Delete Firebase Auth first so concurrent ensureUserAccount calls fail immediately.
  try {
    await admin.auth().deleteUser(uid);
  } catch (err) {
    if (err?.code !== 'auth/user-not-found') {
      throw err;
    }
  }

  const userRef = db.collection('users').doc(uid);
  await deleteCollectionInBatches(userRef.collection('purchases'));
  await deleteCollectionInBatches(userRef.collection('coinTransactions'));
  await db.runTransaction(async (tx) => {
    if (typeof accountCode === 'string' && /^[0-9]{10}$/.test(accountCode)) {
      const codeRef = db.collection('accountCodes').doc(accountCode);
      if ((await tx.get(codeRef)).data()?.uid === uid) tx.delete(codeRef);
    }
    tx.delete(userRef);
    tx.delete(db.collection('accountDeletionJobs').doc(uid));
  });
}

// The request also runs cleanup immediately. Retried deliveries can safely
// finish the same job if the caller disconnects or the function stops.
exports.finishAccountDeletion = onDocumentCreated(
  { document: 'accountDeletionJobs/{uid}', retry: true },
  async (event) => {
    if (!(await event.data.ref.get()).exists) return;
    await purgeSingleUser(event.params.uid, event.data.data().accountCode);
  },
);

/**
 * Ensures the signed-in Firebase Auth user has a Firestore user document with
 * an immutable unique 10-digit accountCode, wallet, and adFreePass.
 */
exports.ensureUserAccount = onCall(async (request) => {
  const uid = requireUid(request);
  const rawVersion = request.data?.appVersion;
  const appVersionCreated =
    typeof rawVersion === 'string' && rawVersion.trim().length > 0
      ? rawVersion.trim().slice(0, 32)
      : '1.0.0+1';

  let userRecord;
  try {
    userRecord = await admin.auth().getUser(uid);
  } catch (err) {
    if (err?.code === 'auth/user-not-found') {
      throw new HttpsError('not-found', 'Account no longer exists.');
    }
    throw err;
  }
  await ensurePassPolicyDoc();

  const authProvider = resolveAuthProvider(userRecord);
  const email = userRecord.email || null;
  const displayName =
    userRecord.displayName && userRecord.displayName.trim().length > 0
      ? userRecord.displayName.trim().slice(0, 100)
      : null;

  const userRef = db.collection('users').doc(uid);

  const result = await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if ((await tx.get(db.collection('accountDeletionJobs').doc(uid))).exists) {
      throw new HttpsError('failed-precondition', 'Account deletion is in progress.');
    }
    const now = Timestamp.now();

    if (userSnap.exists) {
      const existing = userSnap.data();
      const updates = {
        email,
        displayName,
        lastLoginAt: now,
        updatedAt: now,
      };

      const pass = existing.adFreePass;
      if (pass && (!Array.isArray(pass.activeGrants) || pass.activeGrants.length)) {
        const grants = await readPassGrants(tx, userRef, pass);
        updates.adFreePass = summarizePass(grants, pass, now.toMillis());
      }

      tx.update(userRef, updates);
      return {
        uid,
        accountCode: existing.accountCode,
        created: false,
      };
    }

    // The first Auth lookup may predate a concurrent deletion. Reading the
    // job and user in this transaction also makes Firestore retry on conflict.
    await admin.auth().getUser(uid);
    let accountCode = null;
    for (let attempt = 0; attempt < 15; attempt++) {
      const candidate = generateTenDigitCode();
      const codeRef = db.collection('accountCodes').doc(candidate);
      const codeSnap = await tx.get(codeRef);
      if (!codeSnap.exists) {
        accountCode = candidate;
        tx.set(codeRef, { uid, createdAt: now });
        break;
      }
    }

    if (!accountCode) {
      throw new HttpsError(
        'resource-exhausted',
        'Could not allocate a unique 10-digit account ID. Please try again.',
      );
    }

    const userDoc = {
      uid,
      accountCode,
      email,
      displayName,
      authProvider,
      platform: 'android',
      appVersionCreated,
      createdAt: now,
      lastLoginAt: now,
      updatedAt: now,
      wallet: {
        coinBalance: 0,
        totalCoinsPurchased: 0,
        totalCoinsSpent: 0,
        lastCoinChangeAt: null,
      },
      adFreePass: {
        isActive: false,
        passType: null,
        productId: null,
        status: 'none',
        purchasedAt: null,
        startsAt: null,
        expiresAt: null,
        autoRenewing: false,
        includeFutureGames: true,
        coveredGameIds: [],
        excludedGameIds: [],
        activePurchaseId: null,
        activeGrants: [],
      },
    };

    tx.set(userRef, userDoc);
    return {
      uid,
      accountCode,
      created: true,
    };
  });

  return result;
});

/**
 * Atomically debits coins for an online signed-in user and writes a structured
 * ledger entry under users/{uid}/coinTransactions.
 */
exports.spendCoins = onCall(async (request) => {
  const uid = requireUid(request);
  const amount = rewardPrice;
  if (request.data?.amount !== undefined && request.data.amount !== amount) {
    throw new HttpsError(
      'invalid-argument',
      'A gameplay reward costs 5 coins.',
    );
  }
  const cleanGameId = sanitizeShortId(request.data?.gameId, 'gameId', 64);
  const cleanReason = sanitizeShortId(request.data?.reason, 'reason', 64);
  const cleanRequestId = sanitizeRequestId(request.data?.requestId);
  if (!cleanRequestId) throw new HttpsError('invalid-argument', 'Missing requestId.');
  const userRef = db.collection('users').doc(uid);

  return db.runTransaction(async (tx) => {
    const userData = await readLiveAccount(tx, userRef);

    const txRef = cleanRequestId
      ? userRef.collection('coinTransactions').doc(cleanRequestId)
      : userRef.collection('coinTransactions').doc();

    if (cleanRequestId) {
      const existingTx = await tx.get(txRef);
      if (existingTx.exists) {
        const prior = existingTx.data();
        if (!matchesRewardDebit(prior, cleanGameId, cleanReason)) {
          throw new HttpsError('invalid-argument', 'Transaction does not match this reward.');
        }
        return {
          txId: existingTx.id,
          balanceAfter: userData.wallet.coinBalance,
          deduplicated: true,
        };
      }
    }

    const wallet = userData.wallet || {};
    const balanceBefore = wallet.coinBalance || 0;
    const balanceAfter = balanceBefore - amount;
    if (balanceAfter < 0) {
      throw new HttpsError(
        'failed-precondition',
        'Insufficient virtual coin balance.',
      );
    }

    const now = Timestamp.now();
    tx.update(userRef, {
      'wallet.coinBalance': balanceAfter,
      'wallet.totalCoinsSpent': (wallet.totalCoinsSpent || 0) + amount,
      'wallet.lastCoinChangeAt': now,
      updatedAt: now,
    });

    tx.set(txRef, {
      txId: txRef.id,
      uid,
      accountCode: userData.accountCode,
      type: 'spend',
      amount: -amount,
      balanceBefore,
      balanceAfter,
      gameId: cleanGameId,
      reason: cleanReason,
      createdAt: now,
    });

    return {
      txId: txRef.id,
      balanceAfter,
      deduplicated: false,
    };
  });
});

/**
 * Permanently deletes the signed-in user's Firestore data, subcollections,
 * 10-digit accountCode lock, and Firebase Auth account immediately after explicit
 * typed confirmation ('delete') and acknowledgement of permanent loss.
 */
exports.requestAccountDeletion = onCall(async (request) => {
  const uid = requireUid(request);
  const phrase = request.data?.confirmationPhrase;
  const acknowledged = request.data?.acknowledgedPermanentLoss;

  if (typeof phrase !== 'string' || phrase.trim().toLowerCase() !== 'delete') {
    throw new HttpsError(
      'invalid-argument',
      'Type DELETE to confirm account deletion.',
    );
  }
  if (acknowledged !== true) {
    throw new HttpsError(
      'invalid-argument',
      'You must acknowledge permanent loss of purchases and subscriptions.',
    );
  }

  const userRef = db.collection('users').doc(uid);
  const accountCode = await db.runTransaction(async (tx) => {
    const user = await tx.get(userRef);
    const code = user.data()?.accountCode ?? null;
    // All account writers read this marker before creating history or grants.
    tx.set(db.collection('accountDeletionJobs').doc(uid), { accountCode: code });
    return code;
  });
  await purgeSingleUser(uid, accountCode);
  return { deleted: true };
});

function hashPurchaseToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

// A single Play token may be renewed repeatedly. Keep a per-order marker
// even if the refund arrives before the renewal is recorded in Firestore.
function voidedOrderRef(tokenRef, orderId) {
  return tokenRef.collection('voidedOrders').doc(hashPurchaseToken(orderId));
}

function getAndroidPublisherClient() {
  const rawCredentials = process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON;
  if (rawCredentials && rawCredentials.trim().length > 0) {
    let credentials;
    try {
      credentials = JSON.parse(rawCredentials);
    } catch (err) {
      throw new HttpsError(
        'failed-precondition',
        `Invalid GOOGLE_PLAY_SERVICE_ACCOUNT_JSON format: ${err.message}`,
      );
    }
    const { google } = require('googleapis');
    const auth = new google.auth.GoogleAuth({
      credentials,
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    });
    return google.androidpublisher({ version: 'v3', auth });
  }

  if (process.env.GOOGLE_PLAY_USE_ADC?.trim().toLowerCase() !== 'false') {
    const { google } = require('googleapis');
    const auth = new google.auth.GoogleAuth({
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    });
    return google.androidpublisher({ version: 'v3', auth });
  }

  return null;
}

function mapPlaySubscriptionState(state) {
  switch (state) {
    case 'SUBSCRIPTION_STATE_ACTIVE':
      return 'active';
    case 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD':
      return 'grace_period';
    case 'SUBSCRIPTION_STATE_CANCELED':
      return 'canceled';
    case 'SUBSCRIPTION_STATE_ON_HOLD':
      return 'on_hold';
    case 'SUBSCRIPTION_STATE_PAUSED':
      return 'paused';
    case 'SUBSCRIPTION_STATE_PENDING':
      return 'pending';
    case 'SUBSCRIPTION_STATE_EXPIRED':
    default:
      return 'expired';
  }
}

function parseIsoTimestamp(isoString) {
  if (typeof isoString !== 'string' || !isoString) return null;
  const ms = Date.parse(isoString);
  if (!Number.isFinite(ms)) return null;
  return Timestamp.fromMillis(ms);
}

async function fetchVerifiedSubscription(
  publisher,
  productId,
  purchaseToken,
  expectedUid,
) {
  let sub;
  try {
    const res = await publisher.purchases.subscriptionsv2.get({
      packageName: PLAY_PACKAGE_NAME,
      token: purchaseToken,
    });
    sub = res.data;
  } catch (err) {
    const code = err?.code || err?.status;
    if (code === 404 || code === 410) {
      throw new HttpsError(
        'not-found',
        'Subscription purchase token was not found in Google Play.',
      );
    }
    if (code === 400) {
      throw new HttpsError('invalid-argument', 'Google Play rejected the subscription details.');
    }
    if (code === 401 || code === 403) {
      throw new HttpsError('permission-denied', 'Google Play verification is not authorized.');
    }
    throw new HttpsError(
      'internal',
      `Failed to verify subscription with Google Play: ${err?.message || err}`,
    );
  }

  const lineItems = Array.isArray(sub?.lineItems) ? sub.lineItems : [];
  const lineItem =
    lineItems.find((item) => item?.productId === productId) || lineItems[0];
  if (!lineItem || (productId && lineItem.productId !== productId)) {
    throw new HttpsError(
      'invalid-argument',
      'Subscription productId does not match Google Play lineItems.',
    );
  }

  const obfuscatedAccountId =
    sub?.externalAccountIdentifiers?.obfuscatedExternalAccountId || null;
  if (
    expectedUid &&
    obfuscatedAccountId &&
    obfuscatedAccountId !== expectedUid
  ) {
    throw new HttpsError(
      'permission-denied',
      'This subscription is linked to a different GameNest account.',
    );
  }

  const status = mapPlaySubscriptionState(sub?.subscriptionState);
  const startsAt = parseIsoTimestamp(sub?.startTime);
  const expiresAt = parseIsoTimestamp(lineItem.expiryTime);
  const expiresAtMs = expiresAt ? expiresAt.toMillis() : null;
  const entitled = isSubscriptionEntitled(status, expiresAtMs);
  const autoRenewing = Boolean(lineItem?.autoRenewingPlan?.autoRenewEnabled);
  const orderId = lineItem?.latestSuccessfulOrderId || null;
  const acknowledged =
    sub?.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED';

  return {
    productId: lineItem.productId,
    status,
    entitled,
    startsAt,
    expiresAt,
    autoRenewing,
    orderId,
    acknowledged,
    linkedPurchaseToken: sub?.linkedPurchaseToken || null,
  };
}

async function fetchVerifiedOneTimeProduct(
  publisher,
  productId,
  purchaseToken,
  expectedUid,
) {
  let prod;
  try {
    const res = await publisher.purchases.products.get({
      packageName: PLAY_PACKAGE_NAME,
      productId,
      token: purchaseToken,
    });
    prod = res.data;
  } catch (err) {
    const code = err?.code || err?.status;
    if (code === 404 || code === 410) {
      throw new HttpsError(
        'not-found',
        'Purchase token was not found in Google Play.',
      );
    }
    throw new HttpsError(
      'internal',
      `Failed to verify purchase with Google Play: ${err?.message || err}`,
    );
  }

  // purchaseState: 0 = Purchased, 1 = Canceled, 2 = Pending
  if (prod?.purchaseState === 2) {
    throw new HttpsError(
      'failed-precondition',
      'Payment is still pending confirmation in Google Play.',
    );
  }
  if (prod?.purchaseState !== 0) {
    throw new HttpsError(
      'failed-precondition',
      'This Google Play purchase is canceled or invalid.',
    );
  }

  const obfuscatedAccountId = prod?.obfuscatedExternalAccountId || null;
  if (
    expectedUid &&
    obfuscatedAccountId &&
    obfuscatedAccountId !== expectedUid
  ) {
    throw new HttpsError(
      'permission-denied',
      'This purchase is linked to a different GameNest account.',
    );
  }

  const purchaseTimeMs = Number(prod?.purchaseTimeMillis || Date.now());
  return {
    productId: prod?.productId || productId,
    orderId: prod?.orderId || null,
    purchaseTimeMs: Number.isFinite(purchaseTimeMs)
      ? purchaseTimeMs
      : Date.now(),
    acknowledged: prod?.acknowledgementState === 1,
    consumed: prod?.consumptionState === 1,
  };
}

async function syncPassToUser({
  uid, passProduct, tokenHash, policy, info, revision, revoked = false,
}) {
  const userRef = db.collection('users').doc(uid);
  const tokenRef = db.collection('purchaseTokens').doc(tokenHash);
  return db.runTransaction(async (tx) => {
    const userData = await readLiveAccount(tx, userRef);
    const prior = (await tx.get(tokenRef)).data();
    if (prior?.uid && prior.uid !== uid) {
      throw new HttpsError('already-exists', 'This Google Play purchase is already claimed by another account.');
    }
    // Only Play-confirmed order IDs can establish a new billing cycle.
    const orderId = info.orderId || prior?.lastOrderId || null;
    const newCycle = Boolean(passProduct.isSubscription && orderId &&
      prior?.lastOrderId && prior.lastOrderId !== orderId);
    if (prior?.status === 'revoked' && !newCycle) {
      return { purchaseId: prior.purchaseId || null, productId: passProduct.productId,
        granted: false, status: 'revoked' };
    }
    if (passProduct.isSubscription && orderId && prior?.lastOrderId !== orderId &&
        (await tx.get(voidedOrderRef(tokenRef, orderId))).exists) {
      return { purchaseId: null, productId: passProduct.productId, granted: false, status: 'revoked' };
    }
    if (revision !== undefined && (prior?.revision || 0) !== revision) {
      // A concurrent verification committed while Play was being queried.
      // Fetch fresh Play state instead of retrying a stale snapshot.
      throw new HttpsError('aborted', 'The purchase changed during verification.');
    }

    const purchases = userRef.collection('purchases');
    const previous = prior?.purchaseId ? (await tx.get(purchases.doc(prior.purchaseId))).data() : null;
    const purchaseRef = previous && !newCycle ? purchases.doc(prior.purchaseId) : purchases.doc();
    const current = userData.adFreePass || {};
    const grants = await readPassGrants(tx, userRef, current);
    const now = Timestamp.now();
    const status = revoked ? 'revoked' : info.status;
    const purchase = {
      purchaseId: purchaseRef.id,
      uid,
      accountCode: userData.accountCode,
      purchaseType: 'pass',
      productId: passProduct.productId,
      passType: passProduct.passType,
      status,
      orderId,
      priceInr: passProduct.priceInr,
      startedAt: previous?.startedAt || info.startsAt || now,
      expiresAt: info.expiresAt || null,
      autoRenewing: !revoked && info.autoRenewing,
      includeFutureGames: previous?.includeFutureGames ?? policy.includeCurrentAndFutureByDefault,
      coveredGameIds: previous?.coveredGameIds ?? CURRENT_GAME_IDS,
      excludedGameIds: previous?.excludedGameIds ?? policy.excludedGameIds.filter((id) => !CURRENT_GAME_IDS.includes(id)),
      createdAt: (!newCycle && previous?.createdAt) || now,
      updatedAt: now,
    };
    const grant = passGrant(purchase);
    grant.isActive = passProduct.isSubscription
      ? isSubscriptionEntitled(status, info.expiresAt?.toMillis(), now.toMillis())
      : status === 'active';
    const others = grants.filter((item) => item.activePurchaseId !== prior?.purchaseId);
    const adFreePass = summarizePass([...others, grant], grant, now.toMillis());

    tx.set(purchaseRef, purchase, { merge: true });
    tx.set(tokenRef, {
      uid,
      productId: passProduct.productId,
      purchaseType: 'pass',
      passType: passProduct.passType,
      purchaseId: purchase.purchaseId,
      lastOrderId: orderId,
      granted: grant.isActive,
      status,
      revision: (prior?.revision || 0) + 1,
      createdAt: prior?.createdAt || now,
      updatedAt: now,
    }, { merge: true });
    tx.update(userRef, { adFreePass, updatedAt: now });
    return {
      purchaseId: purchase.purchaseId,
      productId: passProduct.productId,
      granted: grant.isActive,
      restored: Boolean(previous && !newCycle),
      status,
    };
  });
}

async function refreshSubscription({ publisher, uid, passProduct, purchaseToken, tokenHash, policy, revoked = false }) {
  const tokenRef = db.collection('purchaseTokens').doc(tokenHash);
  for (let attempt = 0; ; attempt++) {
    const revision = (await tokenRef.get()).data()?.revision || 0;
    const info = await fetchVerifiedSubscription(publisher, passProduct.productId, purchaseToken, uid);
    try {
      const result = await syncPassToUser({
        uid, passProduct, tokenHash, policy, info, revision,
        revoked: revoked && !info.entitled,
      });
      if (result.granted && !info.acknowledged) {
        await publisher.purchases.subscriptions.acknowledge({
          packageName: PLAY_PACKAGE_NAME,
          subscriptionId: passProduct.productId,
          token: purchaseToken,
          requestBody: { developerPayload: uid },
        });
      }
      return result;
    } catch (error) {
      if (error.code !== 'aborted' || attempt >= 2) throw error;
    }
  }
}

/**
 * Verifies a Google Play Billing purchase via the Google Play Developer API v3
 * (`subscriptionsv2.get` / `products.get`), updates Firestore atomically,
 * acknowledges/consumes on Google Play, and prevents cross-account replay.
 */
exports.verifyPlayPurchase = onCall(async (request) => {
  const uid = requireUid(request);
  const productId = sanitizeShortId(request.data?.productId, 'productId', 128);
  const purchaseToken = sanitizeShortId(
    request.data?.purchaseToken,
    'purchaseToken',
    512,
  );
  const clientOrderId =
    typeof request.data?.orderId === 'string' &&
    request.data.orderId.trim().length > 0
      ? request.data.orderId.trim().slice(0, 128)
      : null;

  const passProduct = PASS_CATALOG[productId] || null;
  const coinProduct = COIN_CATALOG[productId] || null;
  if (!passProduct && !coinProduct) {
    throw new HttpsError('invalid-argument', 'Unknown Play Billing productId.');
  }

  const userRef = db.collection('users').doc(uid);
  const userSnap = await userRef.get();
  if (!userSnap.exists) {
    throw new HttpsError('not-found', 'Account record not found.');
  }

  const publisher = getAndroidPublisherClient();
  if (!publisher) {
    throw new HttpsError(
      'failed-precondition',
      'Google Play Billing server verification is not yet configured for this release.',
    );
  }

  const tokenHash = hashPurchaseToken(purchaseToken);
  const tokenRef = db.collection('purchaseTokens').doc(tokenHash);
  const existingTokenSnap = await tokenRef.get();
  if (existingTokenSnap.data()?.status === 'revoked' && !passProduct?.isSubscription) {
    throw new HttpsError('failed-precondition', 'This purchase has been revoked.');
  }
  if (existingTokenSnap.data()?.uid && existingTokenSnap.data().uid !== uid) {
    throw new HttpsError(
      'already-exists',
      'This Google Play purchase token has already been claimed by another account.',
    );
  }

  const policy = await ensurePassPolicyDoc();

  if (passProduct?.isSubscription) {
    return refreshSubscription({ publisher, uid, passProduct, purchaseToken, tokenHash, policy });
  }

  const productInfo = await fetchVerifiedOneTimeProduct(
    publisher,
    productId,
    purchaseToken,
    uid,
  );
  const effectiveOrderId = productInfo.orderId || clientOrderId;
  const now = Timestamp.now();

  if (passProduct) {
    const result = await syncPassToUser({
      uid, passProduct, tokenHash, policy,
      info: {
        status: 'active',
        startsAt: Timestamp.fromMillis(productInfo.purchaseTimeMs),
        autoRenewing: false,
        orderId: effectiveOrderId,
      },
    });

    if (!productInfo.acknowledged) {
      await publisher.purchases.products.acknowledge({
        packageName: PLAY_PACKAGE_NAME,
        productId,
        token: purchaseToken,
        requestBody: { developerPayload: uid },
      });
    }

    return result;
  }

  // Consumable coin pack purchase
  const result = await db.runTransaction(async (tx) => {
    const userData = await readLiveAccount(tx, userRef);

    const tokenSnap = await tx.get(tokenRef);
    const existingToken = tokenSnap.exists ? tokenSnap.data() : null;
    if (existingToken?.status === 'revoked') {
      throw new HttpsError('failed-precondition', 'This purchase has been revoked.');
    }
    if (existingToken && existingToken.uid !== uid) {
      throw new HttpsError(
        'already-exists',
        'This Google Play purchase token has already been claimed.',
      );
    }
    if (existingToken?.granted) {
      return {
        purchaseId: existingToken.purchaseId,
        productId,
        granted: true,
        alreadyGranted: true,
      };
    }

    const wallet = userData.wallet || {};
    const balanceBefore = wallet.coinBalance || 0;
    const balanceAfter = balanceBefore + coinProduct.coins;
    const purchaseRef = userRef.collection('purchases').doc();
    const txRef = userRef.collection('coinTransactions').doc();

    tx.set(tokenRef, {
      uid,
      productId: coinProduct.productId,
      purchaseType: 'coins',
      purchaseId: purchaseRef.id,
      lastOrderId: effectiveOrderId,
      coinsGranted: coinProduct.coins,
      granted: true,
      status: 'completed',
      createdAt: now,
      updatedAt: now,
    });

    tx.set(purchaseRef, {
      purchaseId: purchaseRef.id,
      uid,
      accountCode: userData.accountCode,
      purchaseType: 'coins',
      productId: coinProduct.productId,
      status: 'completed',
      orderId: effectiveOrderId,
      priceInr: coinProduct.priceInr,
      coinsGranted: coinProduct.coins,
      createdAt: now,
      updatedAt: now,
    });

    tx.set(txRef, {
      txId: txRef.id,
      uid,
      accountCode: userData.accountCode,
      type: 'credit_purchase',
      amount: coinProduct.coins,
      balanceBefore,
      balanceAfter,
      gameId: 'store',
      reason: coinProduct.productId,
      purchaseId: purchaseRef.id,
      createdAt: now,
    });

    tx.update(userRef, {
      'wallet.coinBalance': balanceAfter,
      'wallet.totalCoinsPurchased':
        (wallet.totalCoinsPurchased || 0) + coinProduct.coins,
      'wallet.lastCoinChangeAt': now,
      updatedAt: now,
    });

    return {
      purchaseId: purchaseRef.id,
      productId,
      balanceAfter,
      granted: true,
      alreadyGranted: false,
    };
  });

  if (!productInfo.consumed) {
    await publisher.purchases.products.consume({
      packageName: PLAY_PACKAGE_NAME,
      productId,
      token: purchaseToken,
    });
  }

  return result;
});

function parsePubSubPayload(message) {
  if (message?.json && typeof message.json === 'object') {
    return message.json;
  }
  if (typeof message?.data === 'string' && message.data.length > 0) {
    const raw = Buffer.from(message.data, 'base64').toString('utf8');
    return JSON.parse(raw);
  }
  return null;
}

async function handleVoidedPurchaseRtdn(voided) {
  const token = voided?.purchaseToken;
  if (typeof token !== 'string' || !token) return;

  const tokenHash = hashPurchaseToken(token);
  const tokenRef = db.collection('purchaseTokens').doc(tokenHash);
  const orderId = typeof voided.orderId === 'string' ? voided.orderId.trim() : '';
  const recordVoidedOrder = (tx) => {
    if (orderId) tx.set(voidedOrderRef(tokenRef, orderId), { revoked: true });
  };

  await db.runTransaction(async (tx) => {
    const tokenSnap = await tx.get(tokenRef);
    if (!tokenSnap.exists) {
      recordVoidedOrder(tx);
      tx.set(tokenRef, {
        granted: false, status: 'revoked', lastOrderId: orderId || null,
        revision: 1, updatedAt: Timestamp.now(),
      });
      return;
    }

    const tokenData = tokenSnap.data();
    const uid = tokenData?.uid;
    if (!uid) return recordVoidedOrder(tx);

    const userRef = db.collection('users').doc(uid);
    const userData = await readLiveAccount(tx, userRef);
    const now = Timestamp.now();

    const purchaseId = tokenData.purchaseId;
    // One subscription token can span multiple billed orders. A void for an
    // older cycle changes that receipt only, even when delivered repeatedly.
    const subscription = PASS_CATALOG[tokenData.productId]?.isSubscription;
    if (subscription && orderId && tokenData.lastOrderId !== orderId) {
      const history = await tx.get(userRef.collection('purchases').where('orderId', '==', orderId));
      recordVoidedOrder(tx);
      for (const order of history.docs) {
        if (order.data().productId === tokenData.productId && order.data().status !== 'revoked') {
          tx.update(order.ref, { status: 'revoked', updatedAt: now });
        }
      }
      return;
    }
    if (tokenData.status === 'revoked') return;
    const current = userData.adFreePass || {};
    const grants = tokenData.purchaseType === 'pass' ? await readPassGrants(tx, userRef, current) : [];
    if (subscription) recordVoidedOrder(tx);
    if (purchaseId) {
      tx.set(
        userRef.collection('purchases').doc(purchaseId),
        { status: 'revoked', updatedAt: now },
        { merge: true },
      );
    }

    tx.update(tokenRef, {
      granted: false,
      status: 'revoked',
      revision: (tokenData.revision || 0) + 1,
      updatedAt: now,
    });

    if (tokenData.purchaseType === 'pass') {
      const remaining = grants.filter((grant) => grant.activePurchaseId !== purchaseId);
      const revoked = { ...current, status: 'revoked', isActive: false, autoRenewing: false };
      tx.update(userRef, {
        adFreePass: summarizePass(remaining, revoked, now.toMillis()),
        updatedAt: now,
      });
      return;
    }

    if (
      tokenData.purchaseType === 'coins' &&
      Number.isInteger(tokenData.coinsGranted) &&
      tokenData.coinsGranted > 0
    ) {
      const wallet = userData.wallet || {};
      const balanceBefore = wallet.coinBalance || 0;
      const clawback = Math.min(balanceBefore, tokenData.coinsGranted);
      const balanceAfter = balanceBefore - clawback;
      const txRef = userRef.collection('coinTransactions').doc();

      tx.update(userRef, {
        'wallet.coinBalance': balanceAfter,
        'wallet.lastCoinChangeAt': now,
        updatedAt: now,
      });

      tx.set(txRef, {
        txId: txRef.id,
        uid,
        accountCode: userData.accountCode,
        type: 'void_clawback',
        amount: -clawback,
        balanceBefore,
        balanceAfter,
        gameId: 'store',
        reason: `refund_${tokenData.productId || 'coins'}`,
        purchaseId: purchaseId || null,
        createdAt: now,
      });
    }
  });
}

/**
 * Handles Google Play Real-Time Developer Notifications (RTDN) published to
 * Cloud Pub/Sub for subscription renewals, pauses, holds, expirations, and voids.
 */
async function processPlayNotification(payload) {
  if (!payload || (payload.packageName && payload.packageName !== PLAY_PACKAGE_NAME)) return;
  if (payload.testNotification) {
    console.info('Received Google Play RTDN testNotification');
    return;
  }
  if (payload.voidedPurchaseNotification) {
    return handleVoidedPurchaseRtdn(payload.voidedPurchaseNotification);
  }
  if (payload.oneTimeProductNotification?.notificationType === 2) {
    return handleVoidedPurchaseRtdn(payload.oneTimeProductNotification);
  }
  const notif = payload.subscriptionNotification;
  if (typeof notif?.purchaseToken !== 'string' || !notif.purchaseToken) return;
  const purchaseToken = notif.purchaseToken;
  const tokenHash = hashPurchaseToken(purchaseToken);
  const token = (await db.collection('purchaseTokens').doc(tokenHash).get()).data();
  if (!token?.uid) return; // First verification will fetch the current state.
  const passProduct = PASS_CATALOG[token.productId];
  if (!passProduct?.isSubscription) return;

  const publisher = getAndroidPublisherClient();
  if (!publisher) {
    console.warn('RTDN subscription sync disabled in this environment.');
    return;
  }
  const policy = await ensurePassPolicyDoc();
  await refreshSubscription({
    publisher, uid: token.uid, passProduct, purchaseToken, tokenHash, policy,
    revoked: notif.notificationType === 12,
  });
}

exports.handlePlayRtdn = onMessagePublished(
  { topic: PLAY_RTDN_TOPIC, retry: true },
  async (event) => {
    try {
      await processPlayNotification(parsePubSubPayload(event.data?.message));
    } catch (error) {
      const permanent = ['not-found', 'already-exists', 'invalid-argument', 'permission-denied', 'failed-precondition'];
      if (error instanceof SyntaxError || permanent.includes(error.code) ||
          [400, 401, 403, 404, 410].includes(error.response?.status)) {
        console.warn('Cannot apply Play notification', { eventId: event.id, code: error.code });
        return;
      }
      throw error; // Firestore conflicts, Play outages, rate limits and network failures.
    }
  },
);
