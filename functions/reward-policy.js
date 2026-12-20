'use strict';

const rewardPrice = 5;

function matchesRewardDebit(previous, gameId, reason) {
  return previous.type === 'spend' && previous.gameId === gameId &&
    previous.reason === reason && previous.amount === -rewardPrice;
}

function isSubscriptionEntitled(status, expiresAtMs, now = Date.now()) {
  if (!expiresAtMs) return false;
  const activeState =
    status === 'active' || status === 'grace_period' || status === 'canceled';
  if (!activeState) return false;
  return expiresAtMs > now;
}

// A summary is retained for clients predating support for simultaneous passes.
// Each grant keeps its own expiry and the games guaranteed at purchase time.
function summarizePass(grants, fallback, now = Date.now()) {
  const activeGrants = grants.filter((grant) => {
    if (!grant.isActive) return false;
    if (grant.passType === 'lifetime') return grant.status === 'active';
    return isSubscriptionEntitled(grant.status, grant.expiresAt?.toMillis(), now);
  });
  if (!activeGrants.length) {
    return {
      ...fallback,
      isActive: false,
      status: fallback.isActive ? 'expired' : fallback.status,
      activeGrants: [],
    };
  }
  const endTime = (pass) => pass.passType === 'lifetime' ? Infinity : pass.expiresAt.toMillis();
  activeGrants.sort((a, b) => endTime(b) - endTime(a));
  const covered = new Set(activeGrants.flatMap((pass) => pass.coveredGameIds || []));
  const future = activeGrants.filter((pass) => pass.includeFutureGames);
  const excluded = (future[0]?.excludedGameIds || []).filter(
    (id) => !covered.has(id) && future.every((pass) => pass.excludedGameIds?.includes(id)),
  );
  return {
    ...activeGrants[0],
    activeGrants,
    coveredGameIds: [...covered],
    excludedGameIds: excluded,
    includeFutureGames: future.length > 0,
  };
}

module.exports = { isSubscriptionEntitled, rewardPrice, summarizePass, matchesRewardDebit };
