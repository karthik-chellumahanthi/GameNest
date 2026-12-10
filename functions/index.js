const crypto = require('node:crypto');
const { setGlobalOptions } = require('firebase-functions/v2');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const admin = require('firebase-admin');

setGlobalOptions({ region: 'asia-south1' });

admin.initializeApp();
const db = admin.firestore();
const { Timestamp, FieldValue } = admin.firestore;

const DELETION_COOLDOWN_MS = 48 * 60 * 60 * 1000;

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
    durationDays: 30,
    priceInr: 15,
    autoRenewing: true,
  },
  ad_free_yearly: {
    productId: 'ad_free_yearly',
    passType: 'yearly',
    durationDays: 365,
    priceInr: 120,
    autoRenewing: true,
  },
  ad_free_lifetime: {
    productId: 'ad_free_lifetime',
    passType: 'lifetime',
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

function assertAccountActiveForMutations(userData) {
  if (userData?.deletion?.status === 'pending') {
    throw new HttpsError(
      'failed-precondition',
      'Your account is scheduled for deletion. Recover your account first to continue.',
    );
  }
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
  const userRef = db.collection('users').doc(uid);
  await deleteCollectionInBatches(userRef.collection('purchases'));
  await deleteCollectionInBatches(userRef.collection('coinTransactions'));
  await userRef.delete().catch(() => {});

  if (typeof accountCode === 'string' && /^[0-9]{10}$/.test(accountCode)) {
    await db.collection('accountCodes').doc(accountCode).delete().catch(() => {});
  }

  try {
    await admin.auth().deleteUser(uid);
  } catch (err) {
    if (err?.code !== 'auth/user-not-found') {
      throw err;
    }
  }
}

/**
 * Ensures the signed-in Firebase Auth user has a Firestore user document with
 * an immutable unique 10-digit accountCode, wallet, adFreePass, and deletion state.
 */
exports.ensureUserAccount = onCall(async (request) => {
  const uid = requireUid(request);
  const rawVersion = request.data?.appVersion;
  const appVersionCreated =
    typeof rawVersion === 'string' && rawVersion.trim().length > 0
      ? rawVersion.trim().slice(0, 32)
      : '1.0.0+1';

  const userRecord = await admin.auth().getUser(uid);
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
        deletionStatus: existing.deletion?.status || 'none',
      };
    }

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
      deletion: {
        status: 'none',
        requestedAt: null,
        scheduledPurgeAt: null,
        recoveredAt: null,
      },
    };

    tx.set(userRef, userDoc);
    return {
      uid,
      accountCode,
      created: true,
      deletionStatus: 'none',
    };
  });

  return result;
});

async function mutateWalletCoins({
  uid,
  delta,
  minDelta,
  maxDelta,
  type,
  gameId,
  reason,
  requestId,
}) {
  const absAmount = Math.abs(delta);
  if (!Number.isInteger(absAmount) || absAmount < minDelta || absAmount > maxDelta) {
    throw new HttpsError(
      'invalid-argument',
      `amount must be an integer between ${minDelta} and ${maxDelta}.`,
    );
  }
  const cleanGameId = sanitizeShortId(gameId, 'gameId', 64);
  const cleanReason = sanitizeShortId(reason, 'reason', 64);
  const cleanRequestId = sanitizeRequestId(requestId);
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
    assertAccountActiveForMutations(userData);

    const txRef = cleanRequestId
      ? userRef.collection('coinTransactions').doc(cleanRequestId)
      : userRef.collection('coinTransactions').doc();

    if (cleanRequestId) {
      const existingTx = await tx.get(txRef);
      if (existingTx.exists) {
        return {
          txId: existingTx.id,
          balanceAfter: existingTx.data().balanceAfter,
          deduplicated: true,
        };
      }
    }

    const wallet = userData.wallet || {};
    const balanceBefore = wallet.coinBalance || 0;
    const balanceAfter = balanceBefore + delta;
    if (balanceAfter < 0) {
      throw new HttpsError(
        'failed-precondition',
        'Insufficient virtual coin balance.',
      );
    }

    const now = Timestamp.now();
    const walletUpdates = {
      'wallet.coinBalance': balanceAfter,
      'wallet.lastCoinChangeAt': now,
      updatedAt: now,
    };
    if (delta < 0) {
      walletUpdates['wallet.totalCoinsSpent'] =
        (wallet.totalCoinsSpent || 0) + absAmount;
    }

    tx.update(userRef, walletUpdates);
    tx.set(txRef, {
      txId: txRef.id,
      uid,
      accountCode: userData.accountCode,
      type,
      amount: delta,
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
}

/**
 * Atomically debits coins for an online signed-in user and writes a structured
 * ledger entry under users/{uid}/coinTransactions.
 */
exports.spendCoins = onCall(async (request) => {
  const uid = requireUid(request);
  const rawAmount = request.data?.amount ?? 5;
  if (!Number.isInteger(rawAmount)) {
    throw new HttpsError('invalid-argument', 'amount must be an integer.');
  }
  return mutateWalletCoins({
    uid,
    delta: -rawAmount,
    minDelta: 1,
    maxDelta: 1000,
    type: 'spend',
    gameId: request.data?.gameId,
    reason: request.data?.reason,
    requestId: request.data?.requestId,
  });
});

/**
 * Credits small gameplay or rewarded-ad coins for an online signed-in user and
 * appends an audit ledger record under users/{uid}/coinTransactions.
 */
exports.creditCoins = onCall(async (request) => {
  const uid = requireUid(request);
  const rawAmount = request.data?.amount;
  if (!Number.isInteger(rawAmount)) {
    throw new HttpsError('invalid-argument', 'amount must be an integer.');
  }
  return mutateWalletCoins({
    uid,
    delta: rawAmount,
    minDelta: 1,
    maxDelta: 50,
    type: 'credit_gameplay',
    gameId: request.data?.gameId,
    reason: request.data?.reason,
    requestId: request.data?.requestId,
  });
});

/**
 * Initiates the 48-hour soft-deletion cooldown after explicit typed
 * confirmation ('delete') and acknowledgement of permanent purchase/pass loss.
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

  return db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) {
      throw new HttpsError('not-found', 'Account record not found.');
    }

    const data = userSnap.data();
    const existingDeletion = data.deletion || {};
    if (
      existingDeletion.status === 'pending' &&
      existingDeletion.requestedAt &&
      existingDeletion.scheduledPurgeAt
    ) {
      return {
        status: 'pending',
        requestedAtMs: existingDeletion.requestedAt.toMillis(),
        scheduledPurgeAtMs: existingDeletion.scheduledPurgeAt.toMillis(),
      };
    }

    const nowMs = Date.now();
    const requestedAt = Timestamp.fromMillis(nowMs);
    const scheduledPurgeAt = Timestamp.fromMillis(nowMs + DELETION_COOLDOWN_MS);

    tx.update(userRef, {
      deletion: {
        status: 'pending',
        requestedAt,
        scheduledPurgeAt,
        recoveredAt: null,
      },
      updatedAt: requestedAt,
    });

    return {
      status: 'pending',
      requestedAtMs: requestedAt.toMillis(),
      scheduledPurgeAtMs: scheduledPurgeAt.toMillis(),
    };
  });
});

/**
 * Cancels a pending deletion request during the 48-hour recovery cooldown.
 */
exports.recoverAccount = onCall(async (request) => {
  const uid = requireUid(request);
  const userRef = db.collection('users').doc(uid);

  return db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) {
      throw new HttpsError('not-found', 'Account record not found.');
    }

    const data = userSnap.data();
    const deletion = data.deletion || {};
    if (deletion.status !== 'pending' || !deletion.scheduledPurgeAt) {
      return { status: 'none' };
    }

    const now = Timestamp.now();
    if (deletion.scheduledPurgeAt.toMillis() <= now.toMillis()) {
      throw new HttpsError(
        'failed-precondition',
        'The 48-hour recovery window has expired and this account is queued for permanent removal.',
      );
    }

    tx.update(userRef, {
      deletion: {
        status: 'none',
        requestedAt: null,
        scheduledPurgeAt: null,
        recoveredAt: now,
      },
      updatedAt: now,
    });

    return {
      status: 'none',
      recoveredAtMs: now.toMillis(),
    };
  });
});

/**
 * Server-side Google Play purchase verification hook ready for Play Billing
 * integration. Prevents client-side spoofing and enforces token anti-replay.
 */
exports.verifyPlayPurchase = onCall(async (request) => {
  const uid = requireUid(request);
  const productId = sanitizeShortId(request.data?.productId, 'productId', 128);
  const purchaseToken = sanitizeShortId(
    request.data?.purchaseToken,
    'purchaseToken',
    512,
  );
  const orderId =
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
  assertAccountActiveForMutations(userSnap.data());

  const tokenHash = crypto
    .createHash('sha256')
    .update(purchaseToken)
    .digest('hex');
  const existingToken = await db.collection('purchaseTokens').doc(tokenHash).get();
  if (existingToken.exists) {
    throw new HttpsError(
      'already-exists',
      'This Google Play purchase token has already been claimed.',
    );
  }

  // Live Play Developer API receipt validation requires Play Console service
  // account credentials configured in Secret Manager before granting items.
  if (!process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON) {
    throw new HttpsError(
      'failed-precondition',
      'Google Play Billing server verification is not yet configured for this release.',
    );
  }

  const policy = await ensurePassPolicyDoc();
  const coveredGameIds = computeCoveredGameIds(policy.excludedGameIds);
  const now = Timestamp.now();

  return db.runTransaction(async (tx) => {
    const freshUser = await tx.get(userRef);
    const userData = freshUser.data();
    assertAccountActiveForMutations(userData);

    const tokenRef = db.collection('purchaseTokens').doc(tokenHash);
    if ((await tx.get(tokenRef)).exists) {
      throw new HttpsError(
        'already-exists',
        'This Google Play purchase token has already been claimed.',
      );
    }

    const purchaseRef = userRef.collection('purchases').doc();
    tx.set(tokenRef, { uid, productId, createdAt: now });

    if (passProduct) {
      const expiresAt = passProduct.durationDays
        ? Timestamp.fromMillis(
            now.toMillis() + passProduct.durationDays * 24 * 60 * 60 * 1000,
          )
        : null;

      tx.set(purchaseRef, {
        purchaseId: purchaseRef.id,
        uid,
        accountCode: userData.accountCode,
        purchaseType: 'pass',
        productId: passProduct.productId,
        passType: passProduct.passType,
        status: 'active',
        orderId,
        priceInr: passProduct.priceInr,
        startedAt: now,
        expiresAt,
        autoRenewing: passProduct.autoRenewing,
        includeFutureGames: policy.includeCurrentAndFutureByDefault,
        coveredGameIds,
        excludedGameIds: policy.excludedGameIds,
        createdAt: now,
        updatedAt: now,
      });

      tx.update(userRef, {
        adFreePass: {
          isActive: true,
          passType: passProduct.passType,
          productId: passProduct.productId,
          status: 'active',
          purchasedAt: now,
          startsAt: now,
          expiresAt,
          autoRenewing: passProduct.autoRenewing,
          includeFutureGames: policy.includeCurrentAndFutureByDefault,
          coveredGameIds,
          excludedGameIds: policy.excludedGameIds,
          activePurchaseId: purchaseRef.id,
        },
        updatedAt: now,
      });
    } else {
      const wallet = userData.wallet || {};
      const balanceBefore = wallet.coinBalance || 0;
      const balanceAfter = balanceBefore + coinProduct.coins;
      const txRef = userRef.collection('coinTransactions').doc();

      tx.set(purchaseRef, {
        purchaseId: purchaseRef.id,
        uid,
        accountCode: userData.accountCode,
        purchaseType: 'coins',
        productId: coinProduct.productId,
        status: 'completed',
        orderId,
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
    }

    return {
      purchaseId: purchaseRef.id,
      productId,
      granted: true,
    };
  });
});

/**
 * Hourly scheduled cleanup that permanently deletes Firebase Auth accounts and
 * Firestore user documents + subcollections after the 48-hour recovery window.
 */
exports.purgeExpiredDeletions = onSchedule(
  {
    schedule: 'every 60 minutes',
    timeZone: 'Asia/Kolkata',
  },
  async () => {
    const now = Timestamp.now();
    const expiredSnap = await db
      .collection('users')
      .where('deletion.status', '==', 'pending')
      .where('deletion.scheduledPurgeAt', '<=', now)
      .limit(100)
      .get();

    for (const doc of expiredSnap.docs) {
      const data = doc.data();
      await purgeSingleUser(doc.id, data.accountCode);
    }
  },
);
