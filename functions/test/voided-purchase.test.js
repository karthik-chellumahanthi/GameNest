'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const admin = require('firebase-admin');

function createInMemoryFirestore(initialDocs = {}) {
  const store = new Map();
  const versions = new Map();
  let autoIdCounter = 0;
  let nonTransactionalTokenReads = 0;

  for (const [path, data] of Object.entries(initialDocs)) {
    store.set(path, structuredClone(data));
    versions.set(path, 1);
  }

  function applyDottedFields(target, updates) {
    const next = structuredClone(target);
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
      cursor[parts[parts.length - 1]] = structuredClone(value);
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
          data: () => (value === undefined ? undefined : structuredClone(value)),
        };
      },
    };
  }

  function makeCollectionRef(path) {
    return {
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
                value === undefined ? undefined : structuredClone(value),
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
              store.set(write.ref.path, structuredClone(write.data));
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

  const originalFirestore = admin.firestore;
  const originalInitializeApp = admin.initializeApp;
  const fakeFirestoreFn = () => fakeDb;
  fakeFirestoreFn.Timestamp = originalFirestore.Timestamp;
  Object.defineProperty(admin, 'firestore', {
    value: fakeFirestoreFn,
    configurable: true,
    writable: true,
  });
  admin.initializeApp = () =>
    admin.apps.length > 0 ? admin.app() : originalInitializeApp.call(admin);

  const indexPath = require.resolve('../index.js');
  delete require.cache[indexPath];
  const { handlePlayRtdn } = require('../index.js');

  try {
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
  } finally {
    delete require.cache[indexPath];
    delete admin.firestore;
    admin.initializeApp = originalInitializeApp;
  }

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
