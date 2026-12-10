/// Immutable models representing Firebase Auth + Firestore account state,
/// Ad-Free Pass coverage, coin wallet transactions, and deletion cooldown.
enum DeletionStatus { none, pending }

class PassPolicy {
  const PassPolicy({
    required this.includeCurrentAndFutureByDefault,
    required this.excludedGameIds,
  });

  static const allowAll = PassPolicy(
    includeCurrentAndFutureByDefault: true,
    excludedGameIds: <String>[],
  );

  final bool includeCurrentAndFutureByDefault;
  final List<String> excludedGameIds;

  factory PassPolicy.fromMap(Map<String, dynamic>? data) {
    if (data == null) return allowAll;
    final rawExcluded = data['excludedGameIds'];
    final excluded = rawExcluded is List
        ? rawExcluded.whereType<String>().toList(growable: false)
        : const <String>[];
    return PassPolicy(
      includeCurrentAndFutureByDefault:
          data['includeCurrentAndFutureByDefault'] != false,
      excludedGameIds: excluded,
    );
  }

  Map<String, dynamic> toJson() => {
        'includeCurrentAndFutureByDefault': includeCurrentAndFutureByDefault,
        'excludedGameIds': excludedGameIds,
      };
}

class AccountDeletionState {
  const AccountDeletionState({
    required this.status,
    this.requestedAt,
    this.scheduledPurgeAt,
    this.recoveredAt,
  });

  static const none = AccountDeletionState(status: DeletionStatus.none);

  final DeletionStatus status;
  final DateTime? requestedAt;
  final DateTime? scheduledPurgeAt;
  final DateTime? recoveredAt;

  bool get isPending => status == DeletionStatus.pending;

  Duration remainingCooldown([DateTime? now]) {
    if (!isPending || scheduledPurgeAt == null) return Duration.zero;
    final diff = scheduledPurgeAt!.difference(now ?? DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  factory AccountDeletionState.fromMap(Map<String, dynamic>? data) {
    if (data == null) return none;
    final statusRaw = data['status'];
    final status =
        statusRaw == 'pending' ? DeletionStatus.pending : DeletionStatus.none;
    return AccountDeletionState(
      status: status,
      requestedAt: _parseTimestamp(data['requestedAt']),
      scheduledPurgeAt: _parseTimestamp(data['scheduledPurgeAt']),
      recoveredAt: _parseTimestamp(data['recoveredAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'status': isPending ? 'pending' : 'none',
        'requestedAt': requestedAt?.millisecondsSinceEpoch,
        'scheduledPurgeAt': scheduledPurgeAt?.millisecondsSinceEpoch,
        'recoveredAt': recoveredAt?.millisecondsSinceEpoch,
      };
}

class AdFreePassState {
  const AdFreePassState({
    required this.isActive,
    this.passType,
    this.productId,
    required this.status,
    this.purchasedAt,
    this.startsAt,
    this.expiresAt,
    required this.autoRenewing,
    required this.includeFutureGames,
    required this.coveredGameIds,
    required this.excludedGameIds,
    this.activePurchaseId,
  });

  static const empty = AdFreePassState(
    isActive: false,
    status: 'none',
    autoRenewing: false,
    includeFutureGames: true,
    coveredGameIds: <String>[],
    excludedGameIds: <String>[],
  );

  final bool isActive;
  final String? passType;
  final String? productId;
  final String status;
  final DateTime? purchasedAt;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final bool autoRenewing;
  final bool includeFutureGames;
  final List<String> coveredGameIds;
  final List<String> excludedGameIds;
  final String? activePurchaseId;

  bool isActiveNow([DateTime? now]) {
    if (!isActive) return false;
    if (expiresAt == null) return true;
    return expiresAt!.isAfter(now ?? DateTime.now());
  }

  bool coversGame(String? gameId, {PassPolicy? policy, DateTime? now}) {
    if (!isActiveNow(now)) return false;
    if (gameId == null || gameId.isEmpty) return true;
    if (excludedGameIds.contains(gameId)) return false;
    if (policy != null && policy.excludedGameIds.contains(gameId)) {
      return false;
    }
    if (coveredGameIds.contains(gameId)) return true;
    return includeFutureGames &&
        (policy?.includeCurrentAndFutureByDefault ?? true);
  }

  factory AdFreePassState.fromMap(Map<String, dynamic>? data) {
    if (data == null) return empty;
    return AdFreePassState(
      isActive: data['isActive'] == true,
      passType: data['passType'] as String?,
      productId: data['productId'] as String?,
      status: (data['status'] as String?) ?? 'none',
      purchasedAt: _parseTimestamp(data['purchasedAt']),
      startsAt: _parseTimestamp(data['startsAt']),
      expiresAt: _parseTimestamp(data['expiresAt']),
      autoRenewing: data['autoRenewing'] == true,
      includeFutureGames: data['includeFutureGames'] != false,
      coveredGameIds: _parseStringList(data['coveredGameIds']),
      excludedGameIds: _parseStringList(data['excludedGameIds']),
      activePurchaseId: data['activePurchaseId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'isActive': isActive,
        'passType': passType,
        'productId': productId,
        'status': status,
        'purchasedAt': purchasedAt?.millisecondsSinceEpoch,
        'startsAt': startsAt?.millisecondsSinceEpoch,
        'expiresAt': expiresAt?.millisecondsSinceEpoch,
        'autoRenewing': autoRenewing,
        'includeFutureGames': includeFutureGames,
        'coveredGameIds': coveredGameIds,
        'excludedGameIds': excludedGameIds,
        'activePurchaseId': activePurchaseId,
      };
}

class UserAccountProfile {
  const UserAccountProfile({
    required this.uid,
    required this.accountCode,
    this.email,
    this.displayName,
    required this.authProvider,
    this.createdAt,
    this.lastLoginAt,
    required this.coinBalance,
    required this.totalCoinsPurchased,
    required this.totalCoinsSpent,
    required this.adFreePass,
    required this.deletion,
  });

  final String uid;
  final String accountCode;
  final String? email;
  final String? displayName;
  final String authProvider;
  final DateTime? createdAt;
  final DateTime? lastLoginAt;
  final int coinBalance;
  final int totalCoinsPurchased;
  final int totalCoinsSpent;
  final AdFreePassState adFreePass;
  final AccountDeletionState deletion;

  factory UserAccountProfile.fromMap(Map<String, dynamic> data, String uid) {
    final wallet = _asMap(data['wallet']);
    return UserAccountProfile(
      uid: (data['uid'] as String?) ?? uid,
      accountCode: (data['accountCode'] as String?) ?? '',
      email: data['email'] as String?,
      displayName: data['displayName'] as String?,
      authProvider: (data['authProvider'] as String?) ?? 'password',
      createdAt: _parseTimestamp(data['createdAt']),
      lastLoginAt: _parseTimestamp(data['lastLoginAt']),
      coinBalance: _asInt(wallet?['coinBalance']),
      totalCoinsPurchased: _asInt(wallet?['totalCoinsPurchased']),
      totalCoinsSpent: _asInt(wallet?['totalCoinsSpent']),
      adFreePass: AdFreePassState.fromMap(_asMap(data['adFreePass'])),
      deletion: AccountDeletionState.fromMap(_asMap(data['deletion'])),
    );
  }
}

class PurchaseRecord {
  const PurchaseRecord({
    required this.purchaseId,
    required this.productId,
    required this.purchaseType,
    this.passType,
    required this.status,
    this.coinsGranted,
    this.priceInr,
    this.startsAt,
    this.expiresAt,
    required this.coveredGameIds,
    this.createdAt,
  });

  final String purchaseId;
  final String productId;
  final String purchaseType;
  final String? passType;
  final String status;
  final int? coinsGranted;
  final int? priceInr;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final List<String> coveredGameIds;
  final DateTime? createdAt;

  factory PurchaseRecord.fromMap(Map<String, dynamic> data, String id) {
    return PurchaseRecord(
      purchaseId: (data['purchaseId'] as String?) ?? id,
      productId: (data['productId'] as String?) ?? '',
      purchaseType: (data['purchaseType'] as String?) ?? 'coins',
      passType: data['passType'] as String?,
      status: (data['status'] as String?) ?? 'completed',
      coinsGranted: data['coinsGranted'] is num
          ? (data['coinsGranted'] as num).toInt()
          : null,
      priceInr: data['priceInr'] is num ? (data['priceInr'] as num).toInt() : null,
      startsAt: _parseTimestamp(data['startsAt']),
      expiresAt: _parseTimestamp(data['expiresAt']),
      coveredGameIds: _parseStringList(data['coveredGameIds']),
      createdAt: _parseTimestamp(data['createdAt']),
    );
  }
}

class CoinTransactionRecord {
  const CoinTransactionRecord({
    required this.txId,
    required this.type,
    required this.amount,
    required this.balanceBefore,
    required this.balanceAfter,
    required this.gameId,
    required this.reason,
    this.createdAt,
  });

  final String txId;
  final String type;
  final int amount;
  final int balanceBefore;
  final int balanceAfter;
  final String gameId;
  final String reason;
  final DateTime? createdAt;

  factory CoinTransactionRecord.fromMap(Map<String, dynamic> data, String id) {
    return CoinTransactionRecord(
      txId: (data['txId'] as String?) ?? id,
      type: (data['type'] as String?) ?? 'spend',
      amount: _asInt(data['amount']),
      balanceBefore: _asInt(data['balanceBefore']),
      balanceAfter: _asInt(data['balanceAfter']),
      gameId: (data['gameId'] as String?) ?? '',
      reason: (data['reason'] as String?) ?? '',
      createdAt: _parseTimestamp(data['createdAt']),
    );
  }
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, val) => MapEntry(key.toString(), val));
  }
  return null;
}

int _asInt(Object? value) => value is num ? value.toInt() : 0;

List<String> _parseStringList(Object? value) {
  if (value is List) {
    return value.whereType<String>().toList(growable: false);
  }
  return const <String>[];
}

DateTime? _parseTimestamp(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  // Support cloud_firestore Timestamp via dynamic toDate() without importing
  // cloud_firestore into pure domain models.
  try {
    final dynamic dyn = value;
    final dt = dyn.toDate();
    if (dt is DateTime) return dt;
  } catch (_) {}
  return null;
}

