class BankItem {
  final String bin;
  final String code;
  final String shortName;
  final String name;

  const BankItem({
    required this.bin,
    required this.code,
    required this.shortName,
    required this.name,
  });

  String get displayLabel {
    if (code.isEmpty || shortName.toUpperCase() == code.toUpperCase()) {
      return shortName;
    }
    return '$shortName ($code)';
  }

  factory BankItem.fromJson(Map<String, dynamic> json) {
    return BankItem(
      bin: (json['bin'] as String? ?? '').trim(),
      code: (json['code'] as String? ?? '').trim(),
      shortName: (json['shortName'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
    );
  }
}

class BankAccountInfo {
  final String bankBin;
  final String bankCode;
  final String bankShortName;
  final String bankName;
  final String accountNumber;
  final String accountHolder;

  const BankAccountInfo({
    required this.bankBin,
    required this.bankCode,
    required this.bankShortName,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
  });

  String get shortSummary => '$bankShortName · $accountNumber';

  String get fullSummary =>
      '$bankShortName ($bankBin) · $accountNumber · $accountHolder';

  factory BankAccountInfo.fromJson(Map<String, dynamic> json) {
    return BankAccountInfo(
      bankBin: (json['bankBin'] as String? ?? '').trim(),
      bankCode: (json['bankCode'] as String? ?? '').trim(),
      bankShortName: (json['bankShortName'] as String? ?? '').trim(),
      bankName: (json['bankName'] as String? ?? '').trim(),
      accountNumber: (json['accountNumber'] as String? ?? '').trim(),
      accountHolder: (json['accountHolder'] as String? ?? '').trim(),
    );
  }

  static BankAccountInfo? tryParse(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final bin = (raw['bankBin'] as String? ?? '').trim();
    final number = (raw['accountNumber'] as String? ?? '').trim();
    if (bin.isEmpty || number.isEmpty) return null;
    return BankAccountInfo.fromJson(raw);
  }
}

class FinancialTransferRecord {
  final int id;
  final int orderId;
  final int? paymentTransactionId;
  final String transferType;
  final int recipientUserId;
  final String recipientName;
  final int amount;
  final String bankBin;
  final String bankCode;
  final String bankShortName;
  final String bankAccountNumber;
  final String bankAccountHolder;
  final String transferReference;
  final String? proofImageUrl;
  final String? note;
  final int processedBy;
  final String? processedAt;

  const FinancialTransferRecord({
    required this.id,
    required this.orderId,
    this.paymentTransactionId,
    required this.transferType,
    required this.recipientUserId,
    required this.recipientName,
    required this.amount,
    required this.bankBin,
    required this.bankCode,
    required this.bankShortName,
    required this.bankAccountNumber,
    required this.bankAccountHolder,
    required this.transferReference,
    this.proofImageUrl,
    this.note,
    required this.processedBy,
    this.processedAt,
  });

  String get transferTypeLabel => financialTransferTypeLabel(transferType);

  bool get hasProofImage =>
      proofImageUrl != null && proofImageUrl!.trim().isNotEmpty;

  factory FinancialTransferRecord.fromJson(Map<String, dynamic> json) {
    return FinancialTransferRecord(
      id: (json['id'] as num).toInt(),
      orderId: (json['orderId'] as num).toInt(),
      paymentTransactionId: (json['paymentTransactionId'] as num?)?.toInt(),
      transferType: json['transferType'] as String? ?? '',
      recipientUserId: (json['recipientUserId'] as num?)?.toInt() ?? 0,
      recipientName: json['recipientName'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      bankBin: json['bankBin'] as String? ?? '',
      bankCode: json['bankCode'] as String? ?? '',
      bankShortName: json['bankShortName'] as String? ?? '',
      bankAccountNumber: json['bankAccountNumber'] as String? ?? '',
      bankAccountHolder: json['bankAccountHolder'] as String? ?? '',
      transferReference: json['transferReference'] as String? ?? '',
      proofImageUrl: json['proofImageUrl'] as String?,
      note: json['note'] as String?,
      processedBy: (json['processedBy'] as num?)?.toInt() ?? 0,
      processedAt: json['processedAt'] as String?,
    );
  }
}

class LatePaymentRefundItem {
  final int txId;
  final int orderId;
  final String listingTitle;
  final int buyerId;
  final String buyerName;
  final String txnRef;
  final String? gatewayTxnNo;
  final int amount;
  final String status;
  final String? paidAt;
  final BankAccountInfo? refundBankAccount;
  final bool canRefund;
  final FinancialTransferRecord? transfer;

  const LatePaymentRefundItem({
    required this.txId,
    required this.orderId,
    required this.listingTitle,
    required this.buyerId,
    required this.buyerName,
    required this.txnRef,
    this.gatewayTxnNo,
    required this.amount,
    required this.status,
    this.paidAt,
    this.refundBankAccount,
    required this.canRefund,
    this.transfer,
  });

  factory LatePaymentRefundItem.fromJson(Map<String, dynamic> json) {
    return LatePaymentRefundItem(
      txId: (json['txId'] as num).toInt(),
      orderId: (json['orderId'] as num).toInt(),
      listingTitle: json['listingTitle'] as String? ?? 'Đơn hàng',
      buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
      buyerName: json['buyerName'] as String? ?? '',
      txnRef: json['txnRef'] as String? ?? '',
      gatewayTxnNo: json['gatewayTxnNo'] as String?,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'REFUND_REQUIRED',
      paidAt: json['paidAt'] as String?,
      refundBankAccount: BankAccountInfo.tryParse(json['refundBankAccount']),
      canRefund: json['canRefund'] == true,
      transfer: json['transfer'] is Map<String, dynamic>
          ? FinancialTransferRecord.fromJson(
              json['transfer'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

class LatePaymentRefundPage {
  final List<LatePaymentRefundItem> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const LatePaymentRefundPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory LatePaymentRefundPage.fromJson(Map<String, dynamic> json) {
    return LatePaymentRefundPage(
      items: (json['items'] as List? ?? [])
          .map(
            (item) =>
                LatePaymentRefundItem.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

String financialTransferTypeLabel(String type) {
  return switch (type.trim().toUpperCase()) {
    'SELLER_PAYOUT' => 'Quyết toán người bán',
    'BUYER_REFUND' => 'Hoàn tiền đơn hàng',
    'LATE_PAYMENT_REFUND' => 'Hoàn tiền VNPay muộn',
    _ => type,
  };
}
