int _asInt(dynamic value) => (value as num?)?.toInt() ?? 0;

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : const <String, dynamic>{};

class UserListingSnapshotStats {
  final int total;
  final int available;
  final int inTransaction;
  final int hidden;
  final int sold;

  const UserListingSnapshotStats({
    required this.total,
    required this.available,
    required this.inTransaction,
    required this.hidden,
    required this.sold,
  });

  factory UserListingSnapshotStats.fromJson(Map<String, dynamic> json) {
    return UserListingSnapshotStats(
      total: _asInt(json['total']),
      available: _asInt(json['available']),
      inTransaction: _asInt(json['inTransaction']),
      hidden: _asInt(json['hidden']),
      sold: _asInt(json['sold']),
    );
  }
}

class UserOrderPeriodStats {
  final int total;
  final int processing;
  final int completed;
  final int canceled;
  final int returned;

  const UserOrderPeriodStats({
    required this.total,
    required this.processing,
    required this.completed,
    required this.canceled,
    required this.returned,
  });

  factory UserOrderPeriodStats.fromJson(Map<String, dynamic> json) {
    return UserOrderPeriodStats(
      total: _asInt(json['total']),
      processing: _asInt(json['processing']),
      completed: _asInt(json['completed']),
      canceled: _asInt(json['canceled']),
      returned: _asInt(json['returned']),
    );
  }
}

class SellingFinanceStats {
  final int settledPayoutVnd;
  final int pendingPayoutVnd;
  final int totalPlatformFeeVnd;
  final int completedGmvVnd;

  const SellingFinanceStats({
    required this.settledPayoutVnd,
    required this.pendingPayoutVnd,
    required this.totalPlatformFeeVnd,
    required this.completedGmvVnd,
  });

  factory SellingFinanceStats.fromJson(Map<String, dynamic> json) {
    return SellingFinanceStats(
      settledPayoutVnd: _asInt(json['settledPayoutVnd']),
      pendingPayoutVnd: _asInt(json['pendingPayoutVnd']),
      totalPlatformFeeVnd: _asInt(json['totalPlatformFeeVnd']),
      completedGmvVnd: _asInt(json['completedGmvVnd']),
    );
  }
}

class BuyingFinanceStats {
  final int completedSpentVnd;
  final int heldAmountVnd;
  final int refundedAmountVnd;

  const BuyingFinanceStats({
    required this.completedSpentVnd,
    required this.heldAmountVnd,
    required this.refundedAmountVnd,
  });

  factory BuyingFinanceStats.fromJson(Map<String, dynamic> json) {
    return BuyingFinanceStats(
      completedSpentVnd: _asInt(json['completedSpentVnd']),
      heldAmountVnd: _asInt(json['heldAmountVnd']),
      refundedAmountVnd: _asInt(json['refundedAmountVnd']),
    );
  }
}

class SellingStatistics {
  final UserListingSnapshotStats listings;
  final int pendingReceivedRequests;
  final UserOrderPeriodStats orders;
  final SellingFinanceStats finance;

  const SellingStatistics({
    required this.listings,
    required this.pendingReceivedRequests,
    required this.orders,
    required this.finance,
  });

  factory SellingStatistics.fromJson(Map<String, dynamic> json) {
    return SellingStatistics(
      listings: UserListingSnapshotStats.fromJson(_asMap(json['listings'])),
      pendingReceivedRequests: _asInt(json['pendingReceivedRequests']),
      orders: UserOrderPeriodStats.fromJson(_asMap(json['orders'])),
      finance: SellingFinanceStats.fromJson(_asMap(json['finance'])),
    );
  }
}

class BuyingStatistics {
  final int pendingSentRequests;
  final UserOrderPeriodStats orders;
  final BuyingFinanceStats finance;

  const BuyingStatistics({
    required this.pendingSentRequests,
    required this.orders,
    required this.finance,
  });

  factory BuyingStatistics.fromJson(Map<String, dynamic> json) {
    return BuyingStatistics(
      pendingSentRequests: _asInt(json['pendingSentRequests']),
      orders: UserOrderPeriodStats.fromJson(_asMap(json['orders'])),
      finance: BuyingFinanceStats.fromJson(_asMap(json['finance'])),
    );
  }
}

/// DTO `U01 GET /users/me/statistics` theo `API_SPEC_V1.2.md`.
class UserStatistics {
  final String period;
  final String? fromAt;
  final String? toAt;
  final SellingStatistics selling;
  final BuyingStatistics buying;

  const UserStatistics({
    required this.period,
    this.fromAt,
    this.toAt,
    required this.selling,
    required this.buying,
  });

  factory UserStatistics.fromJson(Map<String, dynamic> json) {
    return UserStatistics(
      period: json['period'] as String? ?? 'ALL',
      fromAt: json['fromAt'] as String?,
      toAt: json['toAt'] as String?,
      selling: SellingStatistics.fromJson(_asMap(json['selling'])),
      buying: BuyingStatistics.fromJson(_asMap(json['buying'])),
    );
  }
}

/// DTO phản hồi `A12 POST /users/me/phone/send-otp`.
class PhoneOtpChallenge {
  final String channel;
  final String maskedTarget;
  final int expiresInSeconds;
  final int resendAfterSeconds;
  final DateTime expiresAt;
  final DateTime resendAt;

  const PhoneOtpChallenge({
    required this.channel,
    required this.maskedTarget,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
    required this.expiresAt,
    required this.resendAt,
  });

  factory PhoneOtpChallenge.fromJson(Map<String, dynamic> json) {
    final verification =
        json['verification'] as Map<String, dynamic>? ?? json;
    final expiresIn = (verification['expiresInSeconds'] as num?)?.toInt() ?? 300;
    final resendAfter =
        (verification['resendAfterSeconds'] as num?)?.toInt() ?? 60;
    final now = DateTime.now();

    return PhoneOtpChallenge(
      channel: verification['channel'] as String? ?? 'SMS',
      maskedTarget: verification['maskedTarget'] as String? ?? '',
      expiresInSeconds: expiresIn,
      resendAfterSeconds: resendAfter,
      expiresAt: now.add(Duration(seconds: expiresIn)),
      resendAt: now.add(Duration(seconds: resendAfter)),
    );
  }
}
