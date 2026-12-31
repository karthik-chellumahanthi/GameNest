'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const admin = require('firebase-admin');

test('an interrupted deletion remains queued and a retry finishes after Auth deletion', async (t) => {
  const uid = 'deletion_test';
  const job = 'accountDeletionJobs/' + uid;
  const user = 'users/' + uid;
  const code = 'accountCodes/1234567890';
  const docs = new Map([[user, { uid, accountCode: '1234567890' }], [code, { uid }]]);
  let authExists = true;
  let interrupt = true;
  function ref(path) {
    return {
      path,
      get: async () => ({ exists: docs.has(path), data: () => docs.get(path) }),
      collection: () => ({ limit: () => ({ get: async () => {
        if (interrupt) throw new Error('temporary Firestore failure');
        return { empty: true };
      } }) }),
    };
  }
  const db = {
    collection: (name) => ({ doc: (id) => ref(name + '/' + id) }),
    runTransaction: async (fn) => {
      const deletes = [];
      const result = await fn({
        get: (doc) => doc.get(),
        set: (doc, value) => docs.set(doc.path, value),
        delete: (doc) => deletes.push(doc.path),
      });
      deletes.forEach((path) => docs.delete(path));
      return result;
    },
  };
  for (const [name, value] of Object.entries({
    firestore: Object.assign(() => db, { Timestamp: admin.firestore.Timestamp }),
    auth: () => ({ deleteUser: async () => {
      if (!authExists) throw Object.assign(new Error('Already deleted'), { code: 'auth/user-not-found' });
      authExists = false;
    } }),
  })) {
    const original = Object.getOwnPropertyDescriptor(admin, name);
    Object.defineProperty(admin, name, { configurable: true, value });
    t.after(() => original ? Object.defineProperty(admin, name, original) : delete admin[name]);
  }
  const { finishAccountDeletion, requestAccountDeletion } = require('../index.js');
  const now = Math.floor(Date.now() / 1000);
  const submit = (authTime, expectedUid = uid) => requestAccountDeletion.run({
    auth: { uid, token: { auth_time: authTime, iat: now } },
    data: { expectedUid, confirmationPhrase: 'delete', acknowledgedPermanentLoss: true, auth_time: now },
  });
  for (const time of [undefined, now - 301, now + 120, String(now)]) {
    await assert.rejects(submit(time), { code: 'unauthenticated' });
  }
  await assert.rejects(submit(now, 'other_user'), { code: 'permission-denied' });
  assert.equal(authExists, true);
  assert.equal(docs.has(job), false);
  assert.equal(docs.has(user), true);
  await assert.rejects(submit(now), /temporary Firestore failure/);
  const event = { params: { uid }, data: { ref: ref(job), data: () => docs.get(job) } };
  assert.equal(authExists, false);
  assert.ok(docs.has(job));
  interrupt = false;
  await finishAccountDeletion.run(event);
  await finishAccountDeletion.run(event);
  assert.equal(docs.size, 0);
});
