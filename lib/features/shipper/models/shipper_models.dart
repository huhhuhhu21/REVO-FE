import '../../transaction/models/transaction_models.dart';

enum ShipperAction {
  pickup('Xác nhận lấy hàng', 'Mã đơn hàng'),
  pickupFailed('Báo lấy hàng thất bại', 'Mã đơn hàng'),
  deliver('Xác nhận giao thành công', 'Mã đơn hàng'),
  deliveryFailed('Báo giao thất bại', 'Mã đơn hàng'),
  completeReturnShipping('Xác nhận hoàn về shop', 'Mã đơn hàng'),
  returnHandover('Xác nhận nhận hàng trả', 'Mã yêu cầu trả hàng'),
  returnHandoverFailed('Báo bàn giao thất bại', 'Mã yêu cầu trả hàng'),
  returnReceipt('Xác nhận trả về người bán', 'Mã yêu cầu trả hàng');

  final String label;
  final String idLabel;

  const ShipperAction(this.label, this.idLabel);

  bool get requiresReason => switch (this) {
    pickupFailed || deliveryFailed || returnHandoverFailed => true,
    _ => false,
  };

  bool get destructive => switch (this) {
    pickupFailed || deliveryFailed || returnHandoverFailed => true,
    _ => false,
  };

  int get maxLength => requiresReason ? 2000 : 500;

  String get description => switch (this) {
    pickup =>
      'Xác nhận bạn đã tiếp nhận hàng từ người bán. Đơn hàng sẽ được gán cho bạn phụ trách giao.',
    pickupFailed =>
      'Ghi nhận lấy hàng thất bại. Hệ thống sẽ hủy đơn và mở lại bài đăng cho người bán.',
    deliver =>
      'Xác nhận đã giao hàng thành công cho người mua và thu đủ COD (nếu là đơn COD).',
    deliveryFailed =>
      'Ghi nhận giao hàng thất bại và chuyển đơn sang trạng thái chờ chuyển hoàn về người bán.',
    completeReturnShipping =>
      'Xác nhận đã chuyển hoàn hàng bị hủy/giao thất bại về lại cho người bán.',
    returnHandover =>
      'Xác nhận bạn đã nhận hàng trả từ người mua. Yêu cầu trả hàng sẽ được gán cho bạn phụ trách.',
    returnHandoverFailed =>
      'Ghi nhận người mua không bàn giao hàng trả. Yêu cầu trả hàng sẽ kết thúc.',
    returnReceipt =>
      'Xác nhận bạn đã trả lại hàng tận tay cho người bán và hoàn tất luân chuyển hàng trả.',
  };
}

class ShipperOrderItem {
  final int id;
  final int listingId;
  final String listingTitle;
  final int buyerId;
  final String buyerName;
  final int sellerId;
  final String sellerName;
  final String? sellerPhone;
  final String? pickupAddressLine;
  final String? pickupProvince;
  final String? pickupWard;
  final String recipientName;
  final String recipientPhone;
  final String deliveryAddressLine;
  final String deliveryProvince;
  final String deliveryWard;
  final int? shipperId;
  final String status;
  final String codStatus;
  final String paymentMethod;
  final int transactionPrice;
  final int shippingFee;
  final int codAmount;
  final String? pickupDeadline;
  final String? pickedUpAt;
  final String? deliveredAt;
  final bool hasCancellationPending;
  final bool canPickup;
  final bool canMarkPickupFailed;
  final bool canDeliver;
  final bool canMarkDeliveryFailed;
  final bool canCompleteReturnShipping;
  final String? createdAt;

  const ShipperOrderItem({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.buyerId,
    required this.buyerName,
    required this.sellerId,
    required this.sellerName,
    this.sellerPhone,
    this.pickupAddressLine,
    this.pickupProvince,
    this.pickupWard,
    required this.recipientName,
    required this.recipientPhone,
    required this.deliveryAddressLine,
    required this.deliveryProvince,
    required this.deliveryWard,
    this.shipperId,
    required this.status,
    required this.codStatus,
    required this.paymentMethod,
    required this.transactionPrice,
    required this.shippingFee,
    required this.codAmount,
    this.pickupDeadline,
    this.pickedUpAt,
    this.deliveredAt,
    required this.hasCancellationPending,
    required this.canPickup,
    required this.canMarkPickupFailed,
    required this.canDeliver,
    required this.canMarkDeliveryFailed,
    required this.canCompleteReturnShipping,
    this.createdAt,
  });

  bool get isOnline => paymentMethod == 'ONLINE';

  int get cashToCollect => isOnline ? 0 : codAmount;

  String get statusLabel =>
      hasCancellationPending ? 'Chờ chuyển hoàn' : transactionStatusLabel(status);

  String get pickupAddress {
    return [
      pickupAddressLine,
      pickupWard,
      pickupProvince,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(', ');
  }

  String get deliveryAddress {
    return [
      deliveryAddressLine,
      deliveryWard,
      deliveryProvince,
    ].where((s) => s.trim().isNotEmpty).join(', ');
  }

  factory ShipperOrderItem.fromJson(Map<String, dynamic> json) {
    return ShipperOrderItem(
      id: (json['id'] as num).toInt(),
      listingId: (json['listingId'] as num?)?.toInt() ?? 0,
      listingTitle: json['listingTitle'] as String? ?? 'Sản phẩm',
      buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
      buyerName: json['buyerName'] as String? ?? '',
      sellerId: (json['sellerId'] as num?)?.toInt() ?? 0,
      sellerName: json['sellerName'] as String? ?? '',
      sellerPhone: json['sellerPhone'] as String?,
      pickupAddressLine: json['pickupAddressLine'] as String?,
      pickupProvince: json['pickupProvince'] as String?,
      pickupWard: json['pickupWard'] as String?,
      recipientName: json['recipientName'] as String? ?? '',
      recipientPhone: json['recipientPhone'] as String? ?? '',
      deliveryAddressLine: json['deliveryAddressLine'] as String? ?? '',
      deliveryProvince: json['deliveryProvince'] as String? ?? '',
      deliveryWard: json['deliveryWard'] as String? ?? '',
      shipperId: (json['shipperId'] as num?)?.toInt(),
      status: json['status'] as String? ?? '',
      codStatus: json['codStatus'] as String? ?? '',
      paymentMethod: json['paymentMethod'] as String? ?? 'COD',
      transactionPrice: (json['transactionPrice'] as num?)?.toInt() ?? 0,
      shippingFee: (json['shippingFee'] as num?)?.toInt() ?? 0,
      codAmount: (json['codAmount'] as num?)?.toInt() ?? 0,
      pickupDeadline: json['pickupDeadline'] as String?,
      pickedUpAt: json['pickedUpAt'] as String?,
      deliveredAt: json['deliveredAt'] as String?,
      hasCancellationPending: json['hasCancellationPending'] == true,
      canPickup: json['canPickup'] == true,
      canMarkPickupFailed: json['canMarkPickupFailed'] == true,
      canDeliver: json['canDeliver'] == true,
      canMarkDeliveryFailed: json['canMarkDeliveryFailed'] == true,
      canCompleteReturnShipping: json['canCompleteReturnShipping'] == true,
      createdAt: json['createdAt'] as String?,
    );
  }
}

class ShipperOrderPage {
  final List<ShipperOrderItem> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const ShipperOrderPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory ShipperOrderPage.fromJson(Map<String, dynamic> json) {
    return ShipperOrderPage(
      items: (json['items'] as List? ?? [])
          .map(
            (item) => ShipperOrderItem.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

class ShipperReturnItem {
  final int id;
  final int orderId;
  final int listingId;
  final String listingTitle;
  final int buyerId;
  final String buyerName;
  final String? buyerPickupPhone;
  final String? buyerPickupAddressLine;
  final String? buyerPickupProvince;
  final String? buyerPickupWard;
  final int sellerId;
  final String sellerName;
  final String? sellerPhone;
  final String? sellerReturnAddressLine;
  final String? sellerReturnProvince;
  final String? sellerReturnWard;
  final int? returnShipperId;
  final String status;
  final String reason;
  final String? returnDeadline;
  final String? handedOverAt;
  final String? returnedAt;
  final bool canRecordHandover;
  final bool canRecordHandoverFailed;
  final bool canRecordReceipt;
  final String? createdAt;

  const ShipperReturnItem({
    required this.id,
    required this.orderId,
    required this.listingId,
    required this.listingTitle,
    required this.buyerId,
    required this.buyerName,
    this.buyerPickupPhone,
    this.buyerPickupAddressLine,
    this.buyerPickupProvince,
    this.buyerPickupWard,
    required this.sellerId,
    required this.sellerName,
    this.sellerPhone,
    this.sellerReturnAddressLine,
    this.sellerReturnProvince,
    this.sellerReturnWard,
    this.returnShipperId,
    required this.status,
    required this.reason,
    this.returnDeadline,
    this.handedOverAt,
    this.returnedAt,
    required this.canRecordHandover,
    required this.canRecordHandoverFailed,
    required this.canRecordReceipt,
    this.createdAt,
  });

  String get buyerPickupAddress {
    return [
      buyerPickupAddressLine,
      buyerPickupWard,
      buyerPickupProvince,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(', ');
  }

  String get sellerReturnAddress {
    return [
      sellerReturnAddressLine,
      sellerReturnWard,
      sellerReturnProvince,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(', ');
  }

  factory ShipperReturnItem.fromJson(Map<String, dynamic> json) {
    return ShipperReturnItem(
      id: (json['id'] as num).toInt(),
      orderId: (json['orderId'] as num?)?.toInt() ?? 0,
      listingId: (json['listingId'] as num?)?.toInt() ?? 0,
      listingTitle: json['listingTitle'] as String? ?? 'Sản phẩm',
      buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
      buyerName: json['buyerName'] as String? ?? '',
      buyerPickupPhone: json['buyerPickupPhone'] as String?,
      buyerPickupAddressLine: json['buyerPickupAddressLine'] as String?,
      buyerPickupProvince: json['buyerPickupProvince'] as String?,
      buyerPickupWard: json['buyerPickupWard'] as String?,
      sellerId: (json['sellerId'] as num?)?.toInt() ?? 0,
      sellerName: json['sellerName'] as String? ?? '',
      sellerPhone: json['sellerPhone'] as String?,
      sellerReturnAddressLine: json['sellerReturnAddressLine'] as String?,
      sellerReturnProvince: json['sellerReturnProvince'] as String?,
      sellerReturnWard: json['sellerReturnWard'] as String?,
      returnShipperId: (json['returnShipperId'] as num?)?.toInt(),
      status: json['status'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
      returnDeadline: json['returnDeadline'] as String?,
      handedOverAt: json['handedOverAt'] as String?,
      returnedAt: json['returnedAt'] as String?,
      canRecordHandover: json['canRecordHandover'] == true,
      canRecordHandoverFailed: json['canRecordHandoverFailed'] == true,
      canRecordReceipt: json['canRecordReceipt'] == true,
      createdAt: json['createdAt'] as String?,
    );
  }
}

class ShipperReturnPage {
  final List<ShipperReturnItem> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const ShipperReturnPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory ShipperReturnPage.fromJson(Map<String, dynamic> json) {
    return ShipperReturnPage(
      items: (json['items'] as List? ?? [])
          .map(
            (item) => ShipperReturnItem.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}
