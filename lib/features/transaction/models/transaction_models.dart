class TransactionRecord {
  final Map<String, dynamic> _data;

  const TransactionRecord(this._data);

  int get id => (_data['id'] as num).toInt();

  String get status => text('status') ?? '';

  String? text(String key) {
    return _data[key] as String?;
  }

  int? number(String key) {
    return (_data[key] as num?)?.toInt();
  }

  double? decimal(String key) {
    final value = _data[key];
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  bool flag(String key) {
    return _data[key] == true;
  }

  Map<String, dynamic> object(String key) {
    final value = _data[key];

    return value is Map<String, dynamic> ? value : <String, dynamic>{};
  }

  List<Map<String, dynamic>> objects(String key) {
    return (_data[key] as List? ?? []).cast<Map<String, dynamic>>();
  }

  List<String> strings(String key) {
    return List<String>.from(_data[key] as List? ?? []);
  }

  int? get listingId => (object('listing')['id'] as num?)?.toInt();

  String get listingTitle {
    return object('listing')['currentTitle'] as String? ??
        'Sản phẩm không còn tồn tại';
  }

  bool get listingAccessible => object('listing')['detailAccessible'] == true;

  int? get orderId => number('orderId');

  String get buyerName => object('buyer')['fullName'] as String? ?? '';

  String get sellerName => object('seller')['fullName'] as String? ?? '';

  Map<String, dynamic> get deliveryContact => object('deliveryContact');

  String get statusLabel => transactionStatusLabel(status);

  String get codLabel => codStatusLabel(text('codStatus') ?? '');

  String get paymentMethod => text('paymentMethod') ?? 'COD';

  String get paymentLabel => paymentMethodLabel(paymentMethod);
}

class TransactionPage {
  final List<TransactionRecord> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const TransactionPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory TransactionPage.fromJson(Map<String, dynamic> json) {
    return TransactionPage(
      items: (json['items'] as List? ?? [])
          .map((item) => TransactionRecord(item as Map<String, dynamic>))
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

class VnpayPaymentSession {
  final int orderId;
  final String txnRef;
  final String provider;
  final int amount;
  final String paymentUrl;
  final String? expiresAt;

  const VnpayPaymentSession({
    required this.orderId,
    required this.txnRef,
    required this.provider,
    required this.amount,
    required this.paymentUrl,
    this.expiresAt,
  });

  factory VnpayPaymentSession.fromJson(Map<String, dynamic> json) {
    return VnpayPaymentSession(
      orderId: (json['orderId'] as num).toInt(),
      txnRef: json['txnRef'] as String,
      provider: json['provider'] as String? ?? 'VNPAY',
      amount: (json['amount'] as num).toInt(),
      paymentUrl: json['paymentUrl'] as String,
      expiresAt: json['expiresAt'] as String?,
    );
  }
}

String transactionStatusLabel(String status) {
  return switch (status) {
    'ALL' => 'Tất cả',
    'PROCESSING' => 'Đang xử lý',
    'PENDING' => 'Chờ xác nhận',
    'ACCEPTED' => 'Đã chấp nhận',
    'REJECTED' => 'Đã từ chối',
    'EXPIRED' => 'Hết hạn',
    'ENDED' => 'Đã kết thúc',

    'PENDING_PAYMENT' => 'Chờ thanh toán',
    'PENDING_PICKUP' => 'Chờ lấy hàng',
    'IN_TRANSIT' => 'Đang vận chuyển',
    'DELIVERED' => 'Giao hàng thành công',
    'COMPLETED' => 'Hoàn thành',
    'CANCEL_PENDING' => 'Chờ chuyển hoàn',
    'CANCELED' => 'Đã hủy',
    'RETURNED' => 'Đã trả hàng',

    _ => status,
  };
}

String paymentMethodLabel(String? method) {
  return switch (method) {
    'COD' => 'Thanh toán khi nhận hàng (COD)',
    'ONLINE' => 'Thanh toán qua VNPay',
    null || '' => 'Không xác định',
    _ => method,
  };
}

String paymentMethodShortLabel(String? method) {
  return switch (method) {
    'COD' => 'COD',
    'ONLINE' => 'VNPay',
    null || '' => 'COD',
    _ => method,
  };
}

String cancelCodeLabel(String? code, {String? roleInOrder}) {
  final role = roleInOrder?.trim().toUpperCase();
  return switch (code) {
    'PAYMENT_EXPIRED' => switch (role) {
      'BUYER' => 'Bạn đã quá hạn thanh toán',
      'SELLER' => 'Người mua quá hạn thanh toán',
      _ => 'Quá hạn thanh toán',
    },
    'BUYER_CANCEL_BEFORE_PICKUP' =>
      role == 'BUYER'
          ? 'Bạn đã hủy trước khi lấy hàng'
          : 'Người mua hủy trước khi lấy hàng',
    'SELLER_CANCEL_BEFORE_PICKUP' =>
      role == 'SELLER'
          ? 'Bạn đã hủy trước khi lấy hàng'
          : 'Người bán hủy trước khi lấy hàng',
    'BUYER_CANCEL_IN_TRANSIT' =>
      role == 'BUYER'
          ? 'Bạn đã hủy khi đang giao hàng'
          : 'Người mua hủy khi đang giao hàng',
    'PICKUP_EXPIRED' => switch (role) {
      'SELLER' => 'Bạn quá hạn bàn giao vận chuyển',
      'BUYER' => 'Người bán quá hạn bàn giao vận chuyển',
      _ => 'Quá hạn bàn giao vận chuyển',
    },
    'PICKUP_FAILED' => 'Lấy hàng thất bại',
    'DELIVERY_FAILED' => 'Giao hàng thất bại',
    'ADMIN_HIDE' => 'Bài đăng bị quản trị viên ẩn',
    'USER_RESTRICTED' => 'Tài khoản bị hạn chế',
    null || '' => '',
    _ => code,
  };
}

String shippingEventLabel(
  String event, {
  String? actorType,
  String? roleInOrder,
}) {
  if (event == 'CANCEL_REQUESTED') {
    final actor = actorType?.trim().toUpperCase();
    final role = roleInOrder?.trim().toUpperCase();
    return switch (actor) {
      'SHIPPER' => 'Đơn vị vận chuyển chuyển đơn sang chờ hoàn',
      'ADMIN' => 'Chuyển đơn sang chờ chuyển hoàn',
      'SYSTEM' => 'Hệ thống chuyển đơn sang chờ chuyển hoàn',
      'BUYER' =>
        role == 'BUYER'
            ? 'Bạn đã yêu cầu hủy đơn'
            : 'Người mua đã yêu cầu hủy đơn',
      _ => 'Đã yêu cầu hủy đơn',
    };
  }
  return switch (event) {
    'PAYMENT_SUCCEEDED' || 'PAYMENT_CONFIRMED' => 'Thanh toán VNPay thành công',
    'LATE_PAYMENT_RECEIVED' =>
      'Nhận thanh toán muộn (cần đối soát hoàn tiền)',
    'PICKED_UP' || 'PICKUP_CONFIRMED' => 'Đã lấy hàng từ người bán',
    'PICKUP_FAILED' => 'Lấy hàng thất bại',
    'DELIVERED' || 'DELIVERY_CONFIRMED' => 'Đã giao hàng thành công',
    'DELIVERY_FAILED' => 'Giao hàng thất bại',
    'DELIVERY_REPORTED_LATE' => 'Ghi nhận giao hàng muộn',
    'ORDER_COMPLETED' => 'Đơn hàng hoàn thành',
    'ORDER_CANCELED' => 'Đơn hàng đã hủy',
    'RETURN_SHIPPING_STARTED' => 'Bắt đầu chuyển hoàn về người bán',
    'RETURN_SHIPPING_COMPLETED' => 'Chuyển hoàn thành công',
    'RETURN_SHIPPING_CONFLICT' => 'Xung đột chuyển hoàn',
    'RETURN_REQUESTED' => 'Yêu cầu trả hàng',
    'RETURN_SELLER_AGREED' => 'Người bán đồng ý trả hàng',
    'RETURN_SELLER_DISPUTED' => 'Người bán gửi phản biện trả hàng',
    'RETURN_SELLER_RESPONSE_EXPIRED' =>
      'Quá hạn 24h phản hồi — chuyển ADMIN xử lý',
    'RETURN_APPROVED' => 'Đã duyệt trả hàng',
    'RETURN_REJECTED' => 'Đã từ chối trả hàng',
    'RETURN_HANDOVER' => 'Đã bàn giao hàng trả',
    'RETURN_HANDOVER_FAILED' => 'Bàn giao hàng trả thất bại',
    'RETURN_HANDOVER_EXPIRED' => 'Quá hạn bàn giao hàng trả',
    'RETURN_RECEIVED' => 'Người bán đã nhận lại hàng',
    'COD_SETTLED' => 'Đã quyết toán cho người bán',
    'COD_REFUNDED' => 'Đã hoàn tiền cho người mua',
    _ => event,
  };
}

String codStatusLabel(String status) {
  return switch (status) {
    'NOT_COLLECTED' => 'Chưa thu COD',
    'HELD' => 'Đang giữ COD',
    'SETTLED' => 'Đã quyết toán',
    'REFUNDED' => 'Đã hoàn tiền',
    'NO_COLLECTION' => 'Không phát sinh thu COD',
    _ => status,
  };
}

String returnStatusLabel(String status) {
  return switch (status) {
    'ALL' => 'Tất cả',
    'PENDING_SELLER_RESPONSE' => 'Chờ người bán phản hồi',
    'PENDING' => 'Chờ ADMIN xử lý',
    'AWAITING_HANDOVER' => 'Chờ bàn giao hàng trả',
    'RETURNING' => 'Đang chuyển hoàn',
    'RETURNED' => 'Trả hàng thành công',
    'REJECTED' => 'Yêu cầu bị từ chối',
    'HANDOVER_EXPIRED' => 'Quá hạn bàn giao',
    _ => status,
  };
}

String formatRatePercent(double rate) {
  final fixed = rate.toStringAsFixed(2);
  if (fixed.endsWith('.00')) {
    return '${rate.toStringAsFixed(0)}%';
  }
  if (fixed.endsWith('0')) {
    return '${rate.toStringAsFixed(1)}%';
  }
  return '$fixed%';
}

String formatTransactionDate(String? value) {
  if (value == null || value.isEmpty) return '—';

  final parsed = DateTime.tryParse(value);

  if (parsed == null) return value;

  final date = parsed.toLocal();

  String two(int number) => number.toString().padLeft(2, '0');

  return '${two(date.hour)}:${two(date.minute)} '
      '${two(date.day)}/${two(date.month)}/${date.year}';
}
