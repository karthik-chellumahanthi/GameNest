'use strict';

const rewardPrice = 5;

function shouldApplySubscription(current, purchaseId, previousPurchaseId, entitled) {
  if (current.passType === 'lifetime' && current.isActive) return false;
  return !current.activePurchaseId || current.activePurchaseId === purchaseId ||
    current.activePurchaseId === previousPurchaseId || entitled;
}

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

module.exports = { isSubscriptionEntitled, rewardPrice, shouldApplySubscription, matchesRewardDebit };
