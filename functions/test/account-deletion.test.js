'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const admin = require('firebase-admin');

test('an interrupted deletion remains queued and a retry finishes after Auth deletion', async (t) => {
  const uid = 'deletion_test';
  const job = 'accountDeletionJobs/' + uid;
  const user = 'users/' + uid;
  const code = 'accountCodes/1234567890';
  const docs = new Map([[job, { accountCode: '1234567890' }], [user, { uid }], [code, { uid }]]);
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
      await fn({ get: (doc) => doc.get(), delete: (doc) => deletes.push(doc.path) });
      deletes.forEach((path) => docs.delete(path));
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
  const { finishAccountDeletion } = require('../index.js');
  const event = { params: { uid }, data: { ref: ref(job), data: () => docs.get(job) } };
  await assert.rejects(finishAccountDeletion.run(event), /temporary Firestore/);
  assert.equal(authExists, false);
  assert.ok(docs.has(job));
  interrupt = false;
  await finishAccountDeletion.run(event);
  await finishAccountDeletion.run(event);
  assert.equal(docs.size, 0);
});
