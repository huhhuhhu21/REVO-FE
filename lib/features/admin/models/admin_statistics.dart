int _asInt(dynamic value) => (value as num?)?.toInt() ?? 0;

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : const <String, dynamic>{};

class UsersStats {
  final int total;
  final int restricted;

  const UsersStats({required this.total, required this.restricted});

  int get active => total >= restricted ? total - restricted : 0;

  factory UsersStats.fromJson(Map<String, dynamic> json) {
    return UsersStats(
      total: _asInt(json['total']),
      restricted: _asInt(json['restricted']),
    );
  }
}

class ListingByStatusStats {
  final int available;
  final int inTransaction;
  final int hidden;
  final int sold;

  const ListingByStatusStats({
    required this.available,
    required this.inTransaction,
    required this.hidden,
    required this.sold,
  });

  factory ListingByStatusStats.fromJson(Map<String, dynamic> json) {
    return ListingByStatusStats(
      available: _asInt(json['AVAILABLE']),
      inTransaction: _asInt(json['IN_TRANSACTION']),
      hidden: _asInt(json['HIDDEN']),
      sold: _asInt(json['SOLD']),
    );
  }
}

class ListingsStats {
  final int total;
  final ListingByStatusStats byStatus;
  final int deletedCount;

  const ListingsStats({
    required this.total,
    required this.byStatus,
    required this.deletedCount,
  });

  factory ListingsStats.fromJson(Map<String, dynamic> json) {
    return ListingsStats(
      total: _asInt(json['total']),
      byStatus: ListingByStatusStats.fromJson(_asMap(json['byStatus'])),
      deletedCount: _asInt(json['deletedCount']),
    );
  }
}

class OrderByGroupStats {
  final int processing;
  final int completed;
  final int canceled;
  final int returned;

  const OrderByGroupStats({
    required this.processing,
    required this.completed,
    required this.canceled,
    required this.returned,
  });

  factory OrderByGroupStats.fromJson(Map<String, dynamic> json) {
    return OrderByGroupStats(
      processing: _asInt(json['PROCESSING']),
      completed: _asInt(json['COMPLETED']),
      canceled: _asInt(json['CANCELED']),
      returned: _asInt(json['RETURNED']),
    );
  }
}

class OrdersStats {
  final int total;
  final OrderByGroupStats byGroup;

  const OrdersStats({required this.total, required this.byGroup});

  factory OrdersStats.fromJson(Map<String, dynamic> json) {
    return OrdersStats(
      total: _asInt(json['total']),
      byGroup: OrderByGroupStats.fromJson(_asMap(json['byGroup'])),
    );
  }
}

class CodMetric {
  final int orderCount;
  final int amountVnd;

  const CodMetric({required this.orderCount, required this.amountVnd});

  factory CodMetric.fromJson(Map<String, dynamic> json) {
    return CodMetric(
      orderCount: _asInt(json['orderCount']),
      amountVnd: _asInt(json['amountVnd']),
    );
  }
}

class CodStats {
  final CodMetric held;
  final CodMetric settled;
  final CodMetric refunded;

  const CodStats({
    required this.held,
    required this.settled,
    required this.refunded,
  });

  factory CodStats.fromJson(Map<String, dynamic> json) {
    return CodStats(
      held: CodMetric.fromJson(_asMap(json['HELD'])),
      settled: CodMetric.fromJson(_asMap(json['SETTLED'])),
      refunded: CodMetric.fromJson(_asMap(json['REFUNDED'])),
    );
  }
}

class RecognizedRevenue {
  final int orderCount;
  final int gmvVnd;
  final int platformFeeVnd;
  final int shippingFeeVnd;
  final int sellerPayoutVnd;

  const RecognizedRevenue({
    required this.orderCount,
    required this.gmvVnd,
    required this.platformFeeVnd,
    required this.shippingFeeVnd,
    required this.sellerPayoutVnd,
  });

  factory RecognizedRevenue.fromJson(Map<String, dynamic> json) {
    return RecognizedRevenue(
      orderCount: _asInt(json['orderCount']),
      gmvVnd: _asInt(json['gmvVnd']),
      platformFeeVnd: _asInt(json['platformFeeVnd']),
      shippingFeeVnd: _asInt(json['shippingFeeVnd']),
      sellerPayoutVnd: _asInt(json['sellerPayoutVnd']),
    );
  }
}

class PendingSettlementRevenue {
  final int orderCount;
  final int gmvVnd;
  final int estimatedPlatformFeeVnd;
  final int shippingFeeVnd;
  final int estimatedSellerPayoutVnd;

  const PendingSettlementRevenue({
    required this.orderCount,
    required this.gmvVnd,
    required this.estimatedPlatformFeeVnd,
    required this.shippingFeeVnd,
    required this.estimatedSellerPayoutVnd,
  });

  factory PendingSettlementRevenue.fromJson(Map<String, dynamic> json) {
    return PendingSettlementRevenue(
      orderCount: _asInt(json['orderCount']),
      gmvVnd: _asInt(json['gmvVnd']),
      estimatedPlatformFeeVnd: _asInt(json['estimatedPlatformFeeVnd']),
      shippingFeeVnd: _asInt(json['shippingFeeVnd']),
      estimatedSellerPayoutVnd: _asInt(json['estimatedSellerPayoutVnd']),
    );
  }
}

class RefundedRevenue {
  final int orderCount;
  final int refundedAmountVnd;

  const RefundedRevenue({
    required this.orderCount,
    required this.refundedAmountVnd,
  });

  factory RefundedRevenue.fromJson(Map<String, dynamic> json) {
    return RefundedRevenue(
      orderCount: _asInt(json['orderCount']),
      refundedAmountVnd: _asInt(json['refundedAmountVnd']),
    );
  }
}

class RevenueStats {
  final RecognizedRevenue recognized;
  final PendingSettlementRevenue pendingSettlement;
  final RefundedRevenue refunded;

  const RevenueStats({
    required this.recognized,
    required this.pendingSettlement,
    required this.refunded,
  });

  factory RevenueStats.fromJson(Map<String, dynamic> json) {
    return RevenueStats(
      recognized: RecognizedRevenue.fromJson(_asMap(json['recognized'])),
      pendingSettlement: PendingSettlementRevenue.fromJson(
        _asMap(json['pendingSettlement']),
      ),
      refunded: RefundedRevenue.fromJson(_asMap(json['refunded'])),
    );
  }
}

class AdminStatistics {
  final UsersStats users;
  final ListingsStats listings;
  final OrdersStats orders;
  final CodStats cod;
  final RevenueStats revenue;

  const AdminStatistics({
    required this.users,
    required this.listings,
    required this.orders,
    required this.cod,
    required this.revenue,
  });

  factory AdminStatistics.fromJson(Map<String, dynamic> json) {
    return AdminStatistics(
      users: UsersStats.fromJson(_asMap(json['users'])),
      listings: ListingsStats.fromJson(_asMap(json['listings'])),
      orders: OrdersStats.fromJson(_asMap(json['orders'])),
      cod: CodStats.fromJson(_asMap(json['cod'])),
      revenue: RevenueStats.fromJson(_asMap(json['revenue'])),
    );
  }
}
