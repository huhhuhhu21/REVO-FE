class TransactionRecord {
  final Map<String, dynamic> _data;

  const TransactionRecord(this._data);

  int get id => _data['id'] as int;

  String get status => text('status') ?? '';

  String? text(String key) {
    return _data[key] as String?;
  }

  int? number(String key) {
    return (_data[key] as num?)?.toInt();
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

  int? get listingId => object('listing')['id'] as int?;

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

    'PENDING_PICKUP' => 'Chờ lấy hàng',
    'IN_TRANSIT' => 'Đang vận chuyển',
    'DELIVERED' => 'Giao hàng thành công',
    'COMPLETED' => 'Hoàn thành',
    'CANCELED' => 'Đã hủy',
    'RETURNED' => 'Đã trả hàng',

    _ => status,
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
    'PENDING' => 'Chờ ADMIN xử lý',
    'AWAITING_HANDOVER' => 'Chờ bàn giao hàng trả',
    'RETURNING' => 'Đang chuyển hoàn',
    'RETURNED' => 'Trả hàng thành công',
    'REJECTED' => 'Yêu cầu bị từ chối',
    'HANDOVER_EXPIRED' => 'Quá hạn bàn giao',
    _ => status,
  };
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
