'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const admin = require('firebase-admin');

// Retain immutable Firestore Timestamps and references across simulated reads.
function clone(value) {
  if (value == null || typeof value !== 'object' || typeof value.toMillis === 'function') return value;
  if (Array.isArray(value)) return value.map(clone);
  return Object.fromEntries(Object.entries(value).map(([key, field]) => [key, clone(field)]));
}

function createInMemoryFirestore(initialDocs = {}) {
  const store = new Map();
  const versions = new Map();
  let autoIdCounter = 0;
  let nonTransactionalTokenReads = 0;

  for (const [path, data] of Object.entries(initialDocs)) {
    store.set(path, clone(data));
    versions.set(path, 1);
  }

  function applyDottedFields(target, updates) {
    const next = clone(target);
    for (const [key, value] of Object.entries(updates)) {
      const parts = key.split('.');
      let cursor = next;
      for (let i = 0; i < parts.length - 1; i++) {
        const segment = parts[i];
        if (!cursor[segment] || typeof cursor[segment] !== 'object') {
          cursor[segment] = {};
        }
        cursor = cursor[segment];
      }
      cursor[parts[parts.length - 1]] = clone(value);
    }
    return next;
  }

  function makeDocRef(path) {
    const id = path.split('/').pop();
    return {
      id,
      path,
      collection(name) {
        return makeCollectionRef(`${path}/${name}`);
      },
      async get() {
        if (path.startsWith('purchaseTokens/')) {
          nonTransactionalTokenReads++;
        }
        const value = store.get(path);
        return {
          id,
          exists: value !== undefined,
          data: () => (value === undefined ? undefined : clone(value)),
        };
      },
    };
  }

  function makeCollectionRef(path, filters = []) {
    return {
      where(field, operator, value) {
        assert.equal(operator, '==');
        return makeCollectionRef(path, [...filters, [field, value]]);
      },
      async query() {
        const docs = [];
        for (const [key, data] of store) {
          if (key.slice(0, key.lastIndexOf('/')) !== path) continue;
          if (!filters.every(([field, value]) => value === data[field])) continue;
          docs.push({ ref: makeDocRef(key), data: () => clone(data) });
        }
        return { docs };
      },
      doc(id) {
        const docId = id ?? `auto_tx_${++autoIdCounter}`;
        return makeDocRef(`${path}/${docId}`);
      },
    };
  }

  let onTokenReadHook = null;

  return {
    store,
    setOnTokenReadHook(fn) {
      onTokenReadHook = fn;
    },
    getNonTransactionalTokenReads() {
      return nonTransactionalTokenReads;
    },
    collection(name) {
      return makeCollectionRef(name);
    },
    doc(path) {
      return makeDocRef(path);
    },
    async runTransaction(fn) {
      for (let attempt = 0; attempt < 10; attempt++) {
        const readVersions = new Map();
        const pendingWrites = [];

        const tx = {
          async get(ref) {
            assert.equal(pendingWrites.length, 0, 'Firestore reads must precede writes');
            if (ref.query) return ref.query();
            if (!readVersions.has(ref.path)) {
              readVersions.set(ref.path, versions.get(ref.path) ?? 0);
            }
            const value = store.get(ref.path);
            if (ref.path.startsWith('purchaseTokens/') && onTokenReadHook) {
              await onTokenReadHook({ attempt, path: ref.path, value });
            }
            return {
              id: ref.id,
              exists: value !== undefined,
              data: () =>
                value === undefined ? undefined : clone(value),
            };
          },
          set(ref, data, options = {}) {
            pendingWrites.push({ op: 'set', ref, data, options });
          },
          update(ref, data) {
            pendingWrites.push({ op: 'update', ref, data });
          },
        };

        const result = await fn(tx);

        // Enforce Firestore optimistic concurrency across every doc read by tx.
        let conflict = false;
        for (const [readPath, expectedVersion] of readVersions.entries()) {
          if ((versions.get(readPath) ?? 0) !== expectedVersion) {
            conflict = true;
            break;
          }
        }
        if (conflict) {
          continue;
        }

        for (const write of pendingWrites) {
          const existing = store.get(write.ref.path);
          if (write.op === 'set') {
            if (write.options?.merge && existing) {
              store.set(
                write.ref.path,
                applyDottedFields(existing, write.data),
              );
            } else {
              store.set(write.ref.path, clone(write.data));
            }
          } else if (write.op === 'update') {
            if (!existing) {
              throw new Error(`Document ${write.ref.path} does not exist.`);
            }
            store.set(write.ref.path, applyDottedFields(existing, write.data));
          }
          versions.set(write.ref.path, (versions.get(write.ref.path) ?? 0) + 1);
        }

        return result;
      }
      throw new Error('Transaction exceeded max retry attempts.');
    },
  };
}

// Load the actual handlers once, with test-local Firestore and Play clients.
let handlers;
let publisher;
let currentDb;
const db = {
  collection: (name) => currentDb.collection(name),
  doc: (path) => currentDb.doc(path),
  runTransaction: (fn) => currentDb.runTransaction(fn),
};

function loadTestHandlers() {
  const googlePath = require.resolve('googleapis');
  const originalGoogle = require.cache[googlePath];
  const originalAdmin = Object.getOwnPropertyDescriptor(admin, 'firestore');
  const originalInit = admin.initializeApp;
  const oldCredentials = process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON;
  const oldUseAdc = process.env.GOOGLE_PLAY_USE_ADC;
  delete process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON;
  delete process.env.GOOGLE_PLAY_USE_ADC;
  require.cache[googlePath] = { exports: { google: {
    auth: { GoogleAuth: class {} }, androidpublisher: () => publisher,
  } } };
  Object.defineProperty(admin, 'firestore', {
    configurable: true, value: Object.assign(() => db, { Timestamp: admin.firestore.Timestamp }),
  });
  admin.initializeApp = () => {};
  const indexPath = require.resolve('../index');
  delete require.cache[indexPath];
  test.after(() => {
    delete require.cache[indexPath];
    if (originalGoogle) require.cache[googlePath] = originalGoogle;
    else delete require.cache[googlePath];
    if (originalAdmin) Object.defineProperty(admin, 'firestore', originalAdmin);
    else delete admin.firestore;
    admin.initializeApp = originalInit;
    if (oldCredentials !== undefined) process.env.GOOGLE_PLAY_SERVICE_ACCOUNT_JSON = oldCredentials;
    if (oldUseAdc !== undefined) process.env.GOOGLE_PLAY_USE_ADC = oldUseAdc;
    else delete process.env.GOOGLE_PLAY_USE_ADC;
  });
  return require('../index');
}

handlers = loadTestHandlers();

test('overlapping refund notifications for the same coin purchase deduct coins only once', async () => {
  const token = 'play_coin_token_overlap_123';
  const tokenHash = crypto.createHash('sha256').update(token).digest('hex');
  const uid = 'uid_refund_1';
  const purchaseId = 'purchase_coins_100';

  const fakeDb = createInMemoryFirestore({
    [`purchaseTokens/${tokenHash}`]: {
      uid,
      productId: 'coins_100',
      purchaseType: 'coins',
      purchaseId,
      coinsGranted: 100,
      granted: true,
      status: 'completed',
    },
    [`users/${uid}`]: {
      uid,
      accountCode: '4920184732',
      wallet: {
        coinBalance: 250,
        totalCoinsPurchased: 100,
        totalCoinsSpent: 0,
        lastCoinChangeAt: null,
      },
    },
    [`users/${uid}/purchases/${purchaseId}`]: {
      purchaseId,
      uid,
      productId: 'coins_100',
      purchaseType: 'coins',
      coinsGranted: 100,
      status: 'completed',
    },
  });

  // Coordinate the first two initial reads so both refund deliveries read
  // the unrevoked purchase state concurrently before either transaction commits.
  let initialReads = 0;
  let releaseBarrier;
  const bothReadInitial = new Promise((resolve) => {
    releaseBarrier = resolve;
  });

  fakeDb.setOnTokenReadHook(async ({ attempt }) => {
    if (attempt === 0 && initialReads < 2) {
      initialReads++;
      if (initialReads === 2) {
        releaseBarrier();
      } else {
        await bothReadInitial;
      }
    }
  });

  currentDb = fakeDb;
  const { handlePlayRtdn } = handlers;
  const rtdnEvent = {
    data: {
      message: {
        json: {
          voidedPurchaseNotification: {
            purchaseToken: token,
            orderId: 'GPA.1111-2222-3333',
          },
        },
      },
    },
  };

  await Promise.all([
    handlePlayRtdn.run(rtdnEvent),
    handlePlayRtdn.run(rtdnEvent),
  ]);

  // A third sequential duplicate notification should also remain a no-op.
  await handlePlayRtdn.run(rtdnEvent);
  const earlyToken = 'void_before_grant';
  const earlyHash = crypto.createHash('sha256').update(earlyToken).digest('hex');
  const earlyEvent = { data: { message: { json: {
    voidedPurchaseNotification: { purchaseToken: earlyToken },
  } } } };
  await handlePlayRtdn.run(earlyEvent);
  await handlePlayRtdn.run(earlyEvent);
  assert.equal(fakeDb.store.get(`purchaseTokens/${earlyHash}`).status, 'revoked');
  assert.equal(fakeDb.store.get(`purchaseTokens/${earlyHash}`).granted, false);

  assert.equal(initialReads, 2);
  assert.equal(fakeDb.getNonTransactionalTokenReads(), 0);
  assert.equal(fakeDb.store.get(`users/${uid}`).wallet.coinBalance, 150);
  assert.equal(fakeDb.store.get(`purchaseTokens/${tokenHash}`).status, 'revoked');
  assert.equal(fakeDb.store.get(`purchaseTokens/${tokenHash}`).granted, false);
  assert.equal(
    fakeDb.store.get(`users/${uid}/purchases/${purchaseId}`).status,
    'revoked',
  );

  const clawbacks = [...fakeDb.store.entries()].filter(([path]) =>
    path.startsWith(`users/${uid}/coinTransactions/`),
  );
  assert.equal(clawbacks.length, 1);
  assert.equal(clawbacks[0][1].type, 'void_clawback');
  assert.equal(clawbacks[0][1].amount, -100);
  assert.equal(clawbacks[0][1].balanceBefore, 250);
  assert.equal(clawbacks[0][1].balanceAfter, 150);
});

function billingFixture() {
  delete process.env.GOOGLE_PLAY_USE_ADC;
  const uid = 'test_account';
  const userPath = 'users/' + uid;
  const db = createInMemoryFirestore({
    [userPath]: {
      uid, accountCode: '1234567890', wallet: { coinBalance: 100 },
      adFreePass: { isActive: false, activeGrants: [] },
    },
    'appConfig/passPolicy': { includeCurrentAndFutureByDefault: true, excludedGameIds: [] },
  });
  const play = new Map();
  publisher = { purchases: {
    subscriptionsv2: {
      get: async ({ token }) => {
        const state = play.get(token);
        if (state instanceof Error) throw state;
        assert.ok(state);
        return { data: state };
      },
    },
    products: { get: async () => ({ data: {
      purchaseState: 0, acknowledgementState: 1, orderId: 'lifetime',
      obfuscatedExternalAccountId: uid, purchaseTimeMillis: Date.now(),
    } }) },
  } };
  currentDb = db;
  assert.equal(require('googleapis').google.androidpublisher(), publisher);
  const send = (json) => handlers.handlePlayRtdn.run({ data: { message: { json } } });
  return {
    db, play, uid, userPath, handlers,
    pass: () => db.store.get(userPath).adFreePass,
    order: (id) => db.store.get(userPath + '/purchases/' + id),
    verify: (purchaseToken, productId = 'ad_free_monthly') =>
      handlers.verifyPlayPurchase.run({ auth: { uid }, data: { productId, purchaseToken } }),
    renew: (purchaseToken, notificationType = 2) =>
      send({ subscriptionNotification: { purchaseToken, notificationType } }),
    refund: (purchaseToken, orderId) =>
      send({ voidedPurchaseNotification: { purchaseToken, orderId } }),
    subscription(token, order, days = 30, productId = 'ad_free_monthly') {
      play.set(token, {
        acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
        externalAccountIdentifiers: { obfuscatedExternalAccountId: uid },
        subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE',
        startTime: new Date().toISOString(),
        lineItems: [{
          productId, latestSuccessfulOrderId: order,
          expiryTime: new Date(Date.now() + days * 86400000).toISOString(),
          autoRenewingPlan: { autoRenewEnabled: true },
        }],
      });
    },
  };
}

test('a late refund only revokes its own order, and later renewals remain restorable', async () => {
  const f = billingFixture();
  f.subscription('monthly', 'order-A');
  const first = await f.verify('monthly');
  f.subscription('monthly', 'order-B', 60);
  await f.renew('monthly');
  const second = f.pass().activePurchaseId;
  assert.notEqual(second, first.purchaseId);
  await f.refund('monthly', 'order-A');
  await f.refund('monthly', 'order-A');
  assert.equal(f.order(first.purchaseId).status, 'revoked');
  assert.equal(f.order(second).status, 'active');
  assert.equal(f.pass().isActive, true);
  assert.equal((await f.verify('monthly')).purchaseId, second);
  await f.refund('monthly', 'order-B');
  assert.equal(f.pass().isActive, false);
  assert.equal((await f.verify('monthly')).granted, false);
  f.subscription('monthly', 'order-C', 90);
  await f.renew('monthly');
  assert.equal(f.pass().isActive, true);
  assert.equal(f.order(f.pass().activePurchaseId).orderId, 'order-C');
});

test('a void delivered before its renewal prevents granting that order, without affecting other cycles', async () => {
  const f = billingFixture();
  f.subscription('monthly', 'order-A');
  const first = await f.verify('monthly');
  await f.refund('monthly', 'order-B');
  f.subscription('monthly', 'order-B', 60);
  await f.renew('monthly');
  assert.equal((await f.verify('monthly')).granted, false);
  assert.equal(f.pass().activePurchaseId, first.purchaseId);
  f.subscription('monthly', 'order-C', 90);
  await f.renew('monthly');
  const third = f.pass().activePurchaseId;
  assert.equal(f.order(third).orderId, 'order-C');
  await f.refund('monthly', 'order-B');
  assert.equal(f.pass().activePurchaseId, third);
  assert.equal(f.pass().isActive, true);
});

test('retrying an interrupted debit charges exactly five coins once and checks the reward', async () => {
  const f = billingFixture();
  const spend = (overrides) => handlers.spendCoins.run({
    auth: { uid: f.uid },
    data: { requestId: 'retry_id_1', gameId: 'tube_sort', reason: 'extra_tube', ...overrides },
  });
  await assert.rejects(spend({ amount: 1 }), { code: 'invalid-argument' });
  const results = await Promise.all([spend(), spend({ amount: 5 })]);
  assert.equal(results.filter((entry) => entry.deduplicated).length, 1);
  await assert.rejects(spend({ reason: 'undo' }), { code: 'invalid-argument' });
  assert.equal(f.db.store.get(f.userPath).wallet.coinBalance, 95);
  assert.equal(f.db.store.get(f.userPath + '/coinTransactions/retry_id_1').amount, -5);
});

test('legacy overlapping grants survive changes to another plan and preserve coverage', async () => {
  const f = billingFixture();
  f.subscription('yearly', 'year', 365, 'ad_free_yearly');
  const year = await f.verify('yearly', 'ad_free_yearly');
  f.subscription('monthly', 'month');
  const month = await f.verify('monthly');
  assert.equal(f.pass().activePurchaseId, year.purchaseId);
  assert.equal(f.pass().activeGrants.length, 2);

  // A pre-upgrade profile only held the last changed subscription.
  f.db.store.get(f.userPath).adFreePass = f.pass().activeGrants[1];
  f.db.store.get('appConfig/passPolicy').excludedGameIds = ['snake'];
  await f.refund('monthly', 'month');
  assert.equal(f.order(month.purchaseId).status, 'revoked');
  assert.equal(f.pass().activePurchaseId, year.purchaseId);
  const lifetime = await f.verify('lifetime', 'ad_free_lifetime');
  f.order(lifetime.purchaseId).coveredGameIds = ['snake'];
  await f.verify('lifetime', 'ad_free_lifetime');
  f.subscription('yearly', 'renew-year', 730, 'ad_free_yearly');
  await f.renew('yearly');
  assert.equal(f.pass().passType, 'lifetime');
  assert.deepEqual(f.pass().activeGrants[0].coveredGameIds, ['snake']);
  assert.ok(f.pass().activeGrants[1].coveredGameIds.includes('snake'));
  await f.refund('lifetime', 'lifetime');
  assert.equal(f.pass().passType, 'yearly');
  assert.equal(f.pass().isActive, true);
});

test('transient Play errors surface for retry, permanent failures finish, and ADC can be disabled', async () => {
  const f = billingFixture();
  f.subscription('monthly', 'first');
  await f.verify('monthly');
  f.play.set('monthly', Object.assign(new Error('temporary'), { code: 503 }));
  await assert.rejects(f.renew('monthly'), { code: 'internal' });
  f.play.set('monthly', Object.assign(new Error('unknown'), { code: 404 }));
  await f.renew('monthly');
  process.env.GOOGLE_PLAY_USE_ADC = 'false';
  await assert.rejects(f.verify('monthly'), { code: 'failed-precondition' });
});

test('a queued deletion prevents concurrent debits, renewals and refunds from recreating history', async () => {
  const f = billingFixture();
  f.subscription('monthly', 'first');
  await f.verify('monthly');
  f.db.store.set('accountDeletionJobs/' + f.uid, { accountCode: '1234567890' });
  f.db.store.delete(f.userPath + '/purchases/' + f.pass().activePurchaseId);
  await assert.rejects(f.handlers.spendCoins.run({
    auth: { uid: f.uid }, data: { requestId: 'spend_12345', gameId: 'snake', reason: 'continue' },
  }), { code: 'not-found' });
  await assert.rejects(f.verify('lifetime', 'ad_free_lifetime'), { code: 'not-found' });
  await f.renew('monthly');
  await f.refund('monthly', 'first');
  assert.equal([...f.db.store.keys()].some((key) => key.startsWith(f.userPath + '/')), false);
  assert.equal(f.db.store.get(f.userPath).wallet.coinBalance, 100);
});
