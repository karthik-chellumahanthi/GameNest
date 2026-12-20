const test = require('node:test');
const assert = require('node:assert/strict');
const { isSubscriptionEntitled, summarizePass, rewardPrice, matchesRewardDebit } = require('../reward-policy');

test('overlapping grants preserve lifetime, combine benefits and expire independently', () => {
  const lifetime = { passType: 'lifetime', isActive: true, status: 'active', coveredGameIds: ['snake'] };
  const monthly = { passType: 'monthly', isActive: true, status: 'active', coveredGameIds: ['chess'],
    expiresAt: { toMillis: () => 1000 } };
  const yearly = { ...monthly, passType: 'yearly', expiresAt: { toMillis: () => 3000 } };
  const combined = summarizePass([monthly, yearly, lifetime], lifetime, 900);
  assert.equal(combined.passType, 'lifetime');
  assert.deepEqual(combined.coveredGameIds, ['snake', 'chess']);
  assert.deepEqual(combined.activeGrants, [lifetime, yearly, monthly]);
  assert.deepEqual(summarizePass(combined.activeGrants, combined, 3000).activeGrants, [lifetime]);
  assert.equal(summarizePass([monthly, yearly], yearly, 1000).passType, 'yearly');
  assert.equal(summarizePass([monthly, yearly], yearly, 3000).isActive, false);
});

test('a retry must match the original five-coin ledger entry', () => {
  assert.equal(rewardPrice, 5);
  const entry = { type: 'spend', amount: -5, gameId: 'snake', reason: 'continue' };
  assert.ok(matchesRewardDebit(entry, 'snake', 'continue'));
  assert.equal(matchesRewardDebit(entry, 'snake', 'hint'), false);
});
test('active, Google Play grace_period, and canceled remain entitled until expiry; expired, on_hold, and revoked end access', () => {
  const expiry = Date.UTC(2026, 11, 10);
  const hour = 3600000;
  assert.ok(isSubscriptionEntitled('active', expiry + hour, expiry));
  assert.ok(isSubscriptionEntitled('grace_period', expiry + 3 * 24 * hour, expiry));
  assert.ok(isSubscriptionEntitled('canceled', expiry + hour, expiry));
  assert.equal(isSubscriptionEntitled('grace_period', expiry, expiry), false);
  assert.equal(isSubscriptionEntitled('expired', expiry + hour, expiry), false);
  assert.equal(isSubscriptionEntitled('on_hold', expiry + hour, expiry), false);
  assert.equal(isSubscriptionEntitled('paused', expiry + hour, expiry), false);
  assert.equal(isSubscriptionEntitled('revoked', expiry + hour, expiry), false);
});
