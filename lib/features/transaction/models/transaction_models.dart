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

  String paymentStatusLabel({String? roleInOrder}) => codStatusLabel(
    text('codStatus') ?? '',
    paymentMethod: paymentMethod,
    roleInOrder: roleInOrder,
  );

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
    'COD' => 'Thanh toán khi nhận hàng',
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
  final actor = actorType?.trim().toUpperCase();
  final role = roleInOrder?.trim().toUpperCase();

  if (event == 'CANCEL_REQUESTED') {
    return switch (actor) {
      'SHIPPER' => switch (role) {
        'BUYER' => 'Đơn vị vận chuyển đang hoàn hàng về người bán',
        'SELLER' => 'Đơn vị vận chuyển đang hoàn hàng về cho bạn',
        _ => 'Đơn vị vận chuyển chuyển đơn sang chờ hoàn',
      },
      'ADMIN' || 'SYSTEM' => 'Hệ thống chuyển đơn sang chờ chuyển hoàn',
      'BUYER' =>
        role == 'BUYER'
            ? 'Bạn đã yêu cầu hủy đơn'
            : 'Người mua đã yêu cầu hủy đơn',
      _ => 'Đã yêu cầu hủy đơn',
    };
  }
  return switch (event) {
    'PAYMENT_SUCCEEDED' || 'PAYMENT_CONFIRMED' => switch (role) {
      'BUYER' => 'Bạn đã thanh toán VNPay thành công',
      'SELLER' => 'Người mua đã thanh toán VNPay',
      _ => 'Thanh toán VNPay thành công',
    },
    'LATE_PAYMENT_RECEIVED' => 'Ghi nhận thanh toán VNPay muộn, chờ hoàn tiền',
    'PICKED_UP' || 'PICKUP_CONFIRMED' => switch (role) {
      'BUYER' => 'Đơn vị vận chuyển đã nhận hàng từ người bán',
      'SELLER' => 'Đơn vị vận chuyển đã lấy hàng từ bạn',
      _ => 'Đơn vị vận chuyển đã lấy hàng từ người bán',
    },
    'PICKUP_FAILED' => switch (role) {
      'BUYER' => 'Đơn vị vận chuyển không lấy được hàng từ người bán',
      'SELLER' => 'Bàn giao hàng cho đơn vị vận chuyển thất bại',
      _ => 'Lấy hàng từ người bán thất bại',
    },
    'DELIVERED' || 'DELIVERY_CONFIRMED' => switch (role) {
      'BUYER' => 'Đơn hàng đã được giao đến bạn',
      'SELLER' => 'Đơn hàng đã giao thành công đến người mua',
      _ => 'Giao hàng thành công',
    },
    'DELIVERY_FAILED' => switch (role) {
      'BUYER' => 'Giao hàng đến bạn không thành công',
      'SELLER' => 'Giao hàng đến người mua không thành công',
      _ => 'Giao hàng thất bại',
    },
    'DELIVERY_REPORTED_LATE' => 'Ghi nhận giao hàng muộn',
    'ORDER_COMPLETED' => 'Đơn hàng đã hoàn thành',
    'ORDER_CANCELED' => 'Đơn hàng đã hủy',
    'RETURN_SHIPPING_STARTED' => switch (role) {
      'BUYER' => 'Đơn hàng đang được hoàn về người bán',
      'SELLER' => 'Đơn hàng đang được hoàn về cho bạn',
      _ => 'Bắt đầu chuyển hoàn về người bán',
    },
    'RETURN_SHIPPING_COMPLETED' => switch (role) {
      'BUYER' => 'Đơn hàng đã hoàn về người bán',
      'SELLER' => 'Bạn đã nhận lại hàng hoàn',
      _ => 'Chuyển hoàn thành công',
    },
    'RETURN_SHIPPING_CONFLICT' => 'Xung đột chuyển hoàn',
    'RETURN_REQUESTED' => switch (role) {
      'BUYER' => 'Bạn đã gửi yêu cầu trả hàng',
      'SELLER' => 'Người mua đã gửi yêu cầu trả hàng',
      _ => 'Yêu cầu trả hàng',
    },
    'RETURN_SELLER_AGREED' => switch (role) {
      'BUYER' => 'Người bán đã đồng ý trả hàng',
      'SELLER' => 'Bạn đã đồng ý nhận lại hàng trả',
      _ => 'Người bán đồng ý trả hàng',
    },
    'RETURN_SELLER_DISPUTED' => switch (role) {
      'BUYER' => 'Người bán đã phản đối yêu cầu trả hàng',
      'SELLER' => 'Bạn đã gửi phản biện trả hàng',
      _ => 'Người bán gửi phản biện trả hàng',
    },
    'RETURN_SELLER_RESPONSE_EXPIRED' =>
      'Quá hạn phản hồi, chuyển bộ phận hỗ trợ xử lý',
    'RETURN_APPROVED' => 'Yêu cầu trả hàng đã được duyệt',
    'RETURN_REJECTED' => 'Yêu cầu trả hàng bị từ chối',
    'RETURN_HANDOVER' => switch (role) {
      'BUYER' => 'Bạn đã bàn giao hàng trả cho đơn vị vận chuyển',
      'SELLER' => 'Người mua đã bàn giao hàng trả cho đơn vị vận chuyển',
      _ => 'Đã bàn giao hàng trả',
    },
    'RETURN_HANDOVER_FAILED' => switch (role) {
      'BUYER' => 'Bàn giao hàng trả không thành công',
      'SELLER' => 'Người mua bàn giao hàng trả không thành công',
      _ => 'Bàn giao hàng trả thất bại',
    },
    'RETURN_HANDOVER_EXPIRED' => 'Quá hạn bàn giao hàng trả',
    'RETURN_RECEIVED' => switch (role) {
      'BUYER' => 'Người bán đã nhận lại hàng trả',
      'SELLER' => 'Bạn đã nhận lại hàng trả',
      _ => 'Người bán đã nhận lại hàng trả',
    },
    'COD_SETTLED' => switch (role) {
      'SELLER' => 'Đã chuyển tiền bán hàng vào tài khoản của bạn',
      _ => 'Đã quyết toán cho người bán',
    },
    'REFUND_PENDING' => switch (role) {
      'BUYER' => 'Đang chờ hoàn tiền vào tài khoản của bạn',
      _ => 'Chuyển sang chờ hoàn tiền',
    },
    'COD_REFUNDED' => switch (role) {
      'BUYER' => 'Đã hoàn tiền vào tài khoản của bạn',
      _ => 'Đã hoàn tiền cho người mua',
    },
    'LATE_PAYMENT_REFUNDED' => switch (role) {
      'BUYER' => 'Đã hoàn tiền giao dịch VNPay muộn cho bạn',
      _ => 'Đã hoàn tiền VNPay muộn',
    },
    _ => event,
  };
}

String codStatusLabel(
  String status, {
  String? paymentMethod,
  String? roleInOrder,
}) {
  final isOnline = paymentMethod?.trim().toUpperCase() == 'ONLINE';
  final role = roleInOrder?.trim().toUpperCase();

  if (role == 'BUYER') {
    return switch (status) {
      'NOT_COLLECTED' => isOnline ? 'Chưa thanh toán' : 'Thanh toán khi nhận hàng',
      'HELD' || 'SETTLED' => 'Đã thanh toán',
      'REFUND_PENDING' => 'Đang chờ hoàn tiền',
      'REFUNDED' => 'Đã hoàn tiền',
      'NO_COLLECTION' => 'Không phát sinh thanh toán',
      _ => status,
    };
  }

  if (role == 'SELLER') {
    return switch (status) {
      'NOT_COLLECTED' => isOnline ? 'Chờ người mua thanh toán' : 'Chưa thu tiền',
      'HELD' => 'Chờ quyết toán',
      'SETTLED' => 'Đã quyết toán',
      'REFUND_PENDING' => 'Chờ hoàn tiền cho người mua',
      'REFUNDED' => 'Đã hoàn tiền cho người mua',
      'NO_COLLECTION' => 'Không phát sinh thu tiền',
      _ => status,
    };
  }

  return switch (status) {
    'NOT_COLLECTED' => isOnline ? 'Chưa thanh toán' : 'Chưa thu tiền',
    'HELD' => 'Đang tạm giữ',
    'SETTLED' => 'Đã quyết toán',
    'REFUND_PENDING' => 'Chờ hoàn tiền',
    'REFUNDED' => 'Đã hoàn tiền',
    'NO_COLLECTION' => 'Không phát sinh thu',
    _ => status,
  };
}

String returnStatusLabel(String status, {String? roleInOrder}) {
  final role = roleInOrder?.trim().toUpperCase();
  return switch (status) {
    'ALL' => 'Tất cả',
    'PENDING_SELLER_RESPONSE' =>
      role == 'SELLER' ? 'Chờ bạn phản hồi' : 'Chờ người bán phản hồi',
    'PENDING' => role == 'ADMIN' ? 'Chờ duyệt' : 'Đang xem xét',
    'AWAITING_HANDOVER' =>
      role == 'BUYER' ? 'Chờ bạn bàn giao hàng trả' : 'Chờ bàn giao hàng trả',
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
