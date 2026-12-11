const test = require('node:test');
const assert = require('node:assert/strict');
const { isSubscriptionEntitled } = require('../reward-policy');
const { shouldApplySubscription, rewardPrice, matchesRewardDebit } = require('../reward-policy');

test('monthly renewal and revocation after a lifetime purchase preserve lifetime coverage', () => {
  const lifetime = { passType: 'lifetime', isActive: true, activePurchaseId: 'lifetime' };
  assert.equal(shouldApplySubscription(lifetime, 'renewal', 'monthly', true), false);
  assert.equal(shouldApplySubscription(lifetime, 'monthly', 'monthly', false), false);
  assert.equal(shouldApplySubscription({activePurchaseId: 'monthly'}, 'monthly', 'monthly', false), true);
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
