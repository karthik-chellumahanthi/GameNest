const crypto = require('node:crypto');
const { rewardPrice, shouldApplySubscription, matchesRewardDebit, isSubscriptionEntitled } = require('./reward-policy');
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

function computeCoveredGameIds(excludedGameIds) {
  const excluded = new Set(excludedGameIds);
  return CURRENT_GAME_IDS.filter((id) => !excluded.has(id));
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
      if (
        pass?.isActive &&
        pass.expiresAt &&
        pass.expiresAt.toMillis() <= now.toMillis()
      ) {
        updates.adFreePass = {
          ...pass,
          isActive: false,
          status: 'expired',
        };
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
    if ((await tx.get(db.collection('accountDeletionJobs').doc(uid))).exists) {
      throw new HttpsError('failed-precondition', 'Account deletion is in progress.');
    }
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
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) {
      throw new HttpsError(
        'not-found',
        'Account profile not initialized. Please sign in again.',
      );
    }

    const userData = userSnap.data();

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
  const userSnap = await userRef.get();
  const accountCode = userSnap.exists ? userSnap.data()?.accountCode : null;

  await db.collection('accountDeletionJobs').doc(uid).set({ accountCode: accountCode ?? null }, { merge: true });
  await purgeSingleUser(uid, accountCode);
  return { deleted: true };
});

function hashPurchaseToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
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

  if (process.env.GOOGLE_PLAY_USE_ADC === 'true') {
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

async function syncSubscriptionToUser({
  uid,
  passProduct,
  subInfo,
  tokenHash,
  policy,
  fallbackOrderId = null,
  forcedStatus = null,
}) {
  const userRef = db.collection('users').doc(uid);
  const tokenRef = db.collection('purchaseTokens').doc(tokenHash);
  const coveredGameIds = computeCoveredGameIds(policy.excludedGameIds);
  const effectiveStatus = forcedStatus || subInfo.status;
  const entitled =
    forcedStatus === 'revoked'
      ? false
      : isSubscriptionEntitled(
          effectiveStatus,
          subInfo.expiresAt ? subInfo.expiresAt.toMillis() : null,
        );
  const effectiveOrderId = subInfo.orderId || fallbackOrderId || null;
  const now = Timestamp.now();

  return db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) {
      throw new HttpsError('not-found', 'Account record not found.');
    }
    const userData = userSnap.data();

    const tokenSnap = await tx.get(tokenRef);
    const existingToken = tokenSnap.exists ? tokenSnap.data() : null;
    if (existingToken && existingToken.uid !== uid) {
      throw new HttpsError(
        'already-exists',
        'This Google Play purchase token is already claimed by another account.',
      );
    }

    let purchaseId = existingToken?.purchaseId || null;
    // A later restore of the same revoked token must not re-grant grace.
    if (existingToken?.status === 'revoked' && !forcedStatus) {
      return { purchaseId, productId: passProduct.productId, granted: false, status: 'revoked' };
    }
    const isNewCycleOrder =
      Boolean(effectiveOrderId) &&
      existingToken?.lastOrderId &&
      existingToken.lastOrderId !== effectiveOrderId;

    if (!purchaseId || isNewCycleOrder) {
      purchaseId = userRef.collection('purchases').doc().id;
    }
    const purchaseRef = userRef.collection('purchases').doc(purchaseId);

    const startsAt = subInfo.startsAt || now;
    const expiresAt = subInfo.expiresAt || null;

    if (!existingToken || isNewCycleOrder) {
      tx.set(purchaseRef, {
        purchaseId,
        uid,
        accountCode: userData.accountCode,
        purchaseType: 'pass',
        productId: passProduct.productId,
        passType: passProduct.passType,
        status: effectiveStatus,
        orderId: effectiveOrderId,
        priceInr: passProduct.priceInr,
        startedAt: startsAt,
        expiresAt,
        autoRenewing: subInfo.autoRenewing,
        includeFutureGames: policy.includeCurrentAndFutureByDefault,
        coveredGameIds,
        excludedGameIds: policy.excludedGameIds,
        createdAt: now,
        updatedAt: now,
      });
    } else {
      tx.set(
        purchaseRef,
        {
          status: effectiveStatus,
          expiresAt,
          autoRenewing: subInfo.autoRenewing,
          orderId: effectiveOrderId,
          updatedAt: now,
        },
        { merge: true },
      );
    }

    tx.set(
      tokenRef,
      {
        uid,
        productId: passProduct.productId,
        purchaseType: 'pass',
        passType: passProduct.passType,
        purchaseId,
        lastOrderId: effectiveOrderId,
        granted: entitled,
        status: effectiveStatus,
        createdAt: existingToken?.createdAt || now,
        updatedAt: now,
      },
      { merge: true },
    );

    const currentPass = userData.adFreePass || {};
    if (shouldApplySubscription(currentPass, purchaseId, existingToken?.purchaseId, entitled)) {
      tx.update(userRef, {
        adFreePass: {
          isActive: entitled,
          passType: passProduct.passType,
          productId: passProduct.productId,
          status: effectiveStatus,
          purchasedAt: currentPass.purchasedAt || startsAt,
          startsAt,
          expiresAt,
          autoRenewing: subInfo.autoRenewing,
          includeFutureGames: policy.includeCurrentAndFutureByDefault,
          coveredGameIds,
          excludedGameIds: policy.excludedGameIds,
          activePurchaseId: purchaseId,
        },
        updatedAt: now,
      });
    }

    return {
      purchaseId,
      productId: passProduct.productId,
      granted: entitled,
      status: effectiveStatus,
    };
  });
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
  if (existingTokenSnap.data()?.status === 'revoked') {
    throw new HttpsError('failed-precondition', 'This purchase has been revoked.');
  }
  if (existingTokenSnap.exists && existingTokenSnap.data()?.uid !== uid) {
    throw new HttpsError(
      'already-exists',
      'This Google Play purchase token has already been claimed by another account.',
    );
  }

  const policy = await ensurePassPolicyDoc();

  if (passProduct?.isSubscription) {
    const subInfo = await fetchVerifiedSubscription(
      publisher,
      passProduct.productId,
      purchaseToken,
      uid,
    );

    const result = await syncSubscriptionToUser({
      uid,
      passProduct,
      subInfo,
      tokenHash,
      policy,
      fallbackOrderId: clientOrderId,
    });

    if (result.granted && !subInfo.acknowledged) {
      await publisher.purchases.subscriptions.acknowledge({
        packageName: PLAY_PACKAGE_NAME,
        subscriptionId: passProduct.productId,
        token: purchaseToken,
        requestBody: {
          developerPayload: uid,
        },
      });
    }

    return result;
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
    const coveredGameIds = computeCoveredGameIds(policy.excludedGameIds);
    const result = await db.runTransaction(async (tx) => {
      const freshUser = await tx.get(userRef);
      const userData = freshUser.data();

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

      const purchaseId =
        existingToken?.purchaseId || userRef.collection('purchases').doc().id;
      const purchaseRef = userRef.collection('purchases').doc(purchaseId);
      const startedAt = Timestamp.fromMillis(productInfo.purchaseTimeMs);

      if (!existingToken) {
        tx.set(purchaseRef, {
          purchaseId,
          uid,
          accountCode: userData.accountCode,
          purchaseType: 'pass',
          productId: passProduct.productId,
          passType: passProduct.passType,
          status: 'active',
          orderId: effectiveOrderId,
          priceInr: passProduct.priceInr,
          startedAt,
          expiresAt: null,
          autoRenewing: false,
          includeFutureGames: policy.includeCurrentAndFutureByDefault,
          coveredGameIds,
          excludedGameIds: policy.excludedGameIds,
          createdAt: now,
          updatedAt: now,
        });
      }

      tx.set(
        tokenRef,
        {
          uid,
          productId: passProduct.productId,
          purchaseType: 'pass',
          passType: passProduct.passType,
          purchaseId,
          lastOrderId: effectiveOrderId,
          granted: true,
          status: 'active',
          createdAt: existingToken?.createdAt || now,
          updatedAt: now,
        },
        { merge: true },
      );

      tx.update(userRef, {
        adFreePass: {
          isActive: true,
          passType: passProduct.passType,
          productId: passProduct.productId,
          status: 'active',
          purchasedAt: startedAt,
          startsAt: startedAt,
          expiresAt: null,
          autoRenewing: false,
          includeFutureGames: policy.includeCurrentAndFutureByDefault,
          coveredGameIds,
          excludedGameIds: policy.excludedGameIds,
          activePurchaseId: purchaseId,
        },
        updatedAt: now,
      });

      return {
        purchaseId,
        productId: passProduct.productId,
        granted: true,
        restored: Boolean(existingToken),
      };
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
    const freshUser = await tx.get(userRef);
    const userData = freshUser.data();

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

  await db.runTransaction(async (tx) => {
    const tokenSnap = await tx.get(tokenRef);
    if (!tokenSnap.exists) {
      tx.set(tokenRef, { granted: false, status: 'revoked', updatedAt: Timestamp.now() });
      return;
    }

    const tokenData = tokenSnap.data();
    if (tokenData?.status === 'revoked') return;

    const uid = tokenData?.uid;
    if (!uid) return;

    const userRef = db.collection('users').doc(uid);
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) return;
    const userData = userSnap.data();
    const now = Timestamp.now();

    const purchaseId = tokenData.purchaseId;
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
      updatedAt: now,
    });

    if (tokenData.purchaseType === 'pass') {
      const currentPass = userData.adFreePass || {};
      if (
        !currentPass.activePurchaseId ||
        currentPass.activePurchaseId === purchaseId
      ) {
        tx.update(userRef, {
          'adFreePass.isActive': false,
          'adFreePass.status': 'revoked',
          'adFreePass.autoRenewing': false,
          updatedAt: now,
        });
      }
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
exports.handlePlayRtdn = onMessagePublished(
  { topic: PLAY_RTDN_TOPIC },
  async (event) => {
    const payload = parsePubSubPayload(event.data?.message);
    if (!payload) return;

    if (payload.testNotification) {
      console.info('Received Google Play RTDN testNotification', {
        version: payload.testNotification.version,
      });
      return;
    }

    if (payload.voidedPurchaseNotification) {
      await handleVoidedPurchaseRtdn(payload.voidedPurchaseNotification);
      return;
    }

    if (payload.subscriptionNotification) {
      const notif = payload.subscriptionNotification;
      const purchaseToken = notif.purchaseToken;
      if (typeof purchaseToken !== 'string' || !purchaseToken) return;

      const tokenHash = hashPurchaseToken(purchaseToken);
      const tokenSnap = await db.collection('purchaseTokens').doc(tokenHash).get();
      if (!tokenSnap.exists) return;

      const tokenData = tokenSnap.data();
      const uid = tokenData?.uid;
      const productId = notif.subscriptionId || tokenData?.productId;
      const passProduct = PASS_CATALOG[productId] || null;
      if (!uid || !passProduct) return;

      const publisher = getAndroidPublisherClient();
      if (!publisher) {
        console.warn('Skipping RTDN subscription sync: Play API credentials not configured.');
        return;
      }

      const subInfo = await fetchVerifiedSubscription(
        publisher,
        passProduct.productId,
        purchaseToken,
        uid,
      );
      const policy = await ensurePassPolicyDoc();
      // Play sends 12 for revocation and 13 for normal expiration.
      const forcedStatus = notif.notificationType === 12 ? 'revoked' : null;

      await syncSubscriptionToUser({
        uid,
        passProduct,
        subInfo,
        tokenHash,
        policy,
        forcedStatus,
      });
      return;
    }

    if (payload.oneTimeProductNotification?.notificationType === 2) {
      // ONE_TIME_PRODUCT_CANCELED -> treat identically to void if not consumed
      await handleVoidedPurchaseRtdn(payload.oneTimeProductNotification);
    }
  },
);
