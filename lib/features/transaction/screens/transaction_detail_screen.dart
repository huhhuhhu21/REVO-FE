import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/screens/listing_detail_screen.dart';
import '../../listing/widgets/listing_card.dart';
import '../../report/screens/report_form_screen.dart';
import '../models/transaction_models.dart';
import '../services/transaction_service.dart';
import 'return_form_screen.dart';

class TransactionDetailScreen extends StatefulWidget {
  final int id;
  final bool isOrder;

  const TransactionDetailScreen({
    super.key,
    required this.id,
    required this.isOrder,
  });

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen>
    with WidgetsBindingObserver {
  final _service = TransactionService();

  TransactionRecord? _record;
  TransactionRecord? _returnRequest;

  bool _loading = true;
  bool _busy = false;
  bool _awaitingPaymentReturn = false;

  String? _error;
  String? _returnError;

  static const primaryColor = Color(0xFF17664E);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.isOrder &&
        !_loading &&
        !_busy &&
        (_awaitingPaymentReturn || _record?.status == 'PENDING_PAYMENT')) {
      _awaitingPaymentReturn = false;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _returnError = null;
      _returnRequest = null;
    });

    try {
      final record = widget.isOrder
          ? await _service.getOrderDetail(widget.id)
          : await _service.getPurchaseDetail(widget.id);

      if (!mounted) return;

      _record = record;

      if (widget.isOrder && record.number('returnRequestId') != null) {
        try {
          final result = await _service.getReturnRequest(widget.id);

          if (!mounted) return;

          _returnRequest = result;
        } catch (e) {
          if (!mounted) return;

          _returnError = ApiError.message(e);
        }
      }
    } catch (e) {
      if (!mounted) return;

      _record = null;
      _error = ApiError.message(e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openOrder(int orderId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TransactionDetailScreen(id: orderId, isOrder: true),
      ),
    );

    if (mounted) {
      await _load();
    }
  }

  Future<void> _openListing(TransactionRecord record) async {
    if (!record.listingAccessible || record.listingId == null) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListingDetailScreen(listingId: record.listingId!),
      ),
    );

    if (mounted) {
      await _load();
    }
  }

  // Xử lý thao tác có xác nhận.
  Future<void> _execute(Future<void> Function() operation) async {
    if (_busy || _loading) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await operation();
    } catch (e) {
      if (!mounted) return;

      _notify(ApiError.message(e));
    } finally {
      if (mounted) {
        // Luôn lấy lại trạng thái thật từ server,
        // kể cả khi thao tác thất bại.
        await _load();

        if (mounted) {
          setState(() {
            _busy = false;
          });
        }
      }
    }
  }

  Future<void> _payWithVnpay() async {
    if (_busy || _loading) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final payment = await _service.createVnpayPayment(widget.id);

      if (!mounted) return;

      final uri = Uri.tryParse(payment.paymentUrl);

      if (uri == null || !uri.hasScheme) {
        _notify('Đường dẫn thanh toán VNPay không hợp lệ.');
        return;
      }

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!mounted) return;

      if (!launched) {
        _notify(
          'Không thể mở trình duyệt để thanh toán VNPay. '
          'Vui lòng kiểm tra ứng dụng trình duyệt trên thiết bị.',
        );
        return;
      }

      _awaitingPaymentReturn = true;
      _notify(
        'Đang mở cổng VNPay Sandbox. Sau khi hoàn tất, '
        'hãy quay lại ứng dụng để cập nhật trạng thái đơn.',
      );
    } catch (e) {
      if (!mounted) return;

      _notify(ApiError.message(e));
      await _load();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _purchaseAction(String action) async {
    if (_busy) return;

    final title = switch (action) {
      'accept' => 'Chấp nhận yêu cầu?',
      'reject' => 'Từ chối yêu cầu?',
      _ => 'Rút yêu cầu mua?',
    };

    final isOnline = _record?.text('paymentMethod') == 'ONLINE';

    final message = switch (action) {
      'accept' =>
        isOnline
            ? 'Đơn hàng sẽ được tạo với mức giá đề xuất. '
                  'Người mua cần thanh toán qua VNPay trong thời hạn quy định trước khi bàn giao hàng.'
            : 'Đơn hàng sẽ được tạo với mức giá đề xuất. '
                  'Bạn cần bàn giao hàng trong vòng 48 giờ.',
      'reject' => 'Yêu cầu mua sẽ kết thúc và không tạo đơn hàng.',
      _ => 'Bạn sẽ rút lại đề nghị mua sản phẩm này.',
    };

    final confirmed = await showConfirmDialog(
      context,
      title: title,
      message: message,
      confirmText: switch (action) {
        'accept' => 'Chấp nhận',
        'reject' => 'Từ chối',
        _ => 'Rút yêu cầu',
      },
      destructive: action != 'accept',
    );

    if (!confirmed || !mounted) return;

    int? createdOrderId;

    await _execute(() async {
      if (action == 'accept') {
        createdOrderId = await _service.acceptPurchase(widget.id);

        if (mounted) {
          _notify('Đã chấp nhận yêu cầu mua.');
        }
      } else if (action == 'reject') {
        await _service.rejectPurchase(widget.id);

        if (mounted) {
          _notify('Đã từ chối yêu cầu mua.');
        }
      } else {
        await _service.withdrawPurchase(widget.id);

        if (mounted) {
          _notify('Đã rút yêu cầu mua.');
        }
      }
    });

    if (mounted && createdOrderId != null) {
      await _openOrder(createdOrderId!);
    }
  }

  Future<void> _confirmCompletion() async {
    if (_busy) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Xác nhận hoàn thành?',
      message:
          'Bạn xác nhận đơn hàng đã được giao thành công. '
          'Quyền yêu cầu trả hàng trong thời hạn hợp lệ '
          'vẫn được giữ nguyên.',
      confirmText: 'Xác nhận',
    );

    if (!confirmed || !mounted) return;

    await _execute(() async {
      await _service.confirmCompletion(widget.id);

      if (mounted) {
        _notify('Đã xác nhận hoàn thành đơn hàng.');
      }
    });
  }

  Future<String?> _askCancelReason() async {
    final formKey = GlobalKey<FormState>();
    String reason = '';

    return showDialog<String>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          title: const Text('Hủy đơn hàng'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Vui lòng nhập lý do hủy đơn.'),

                  const SizedBox(height: 16),

                  TextFormField(
                    maxLines: 4,
                    maxLength: 2000,
                    onChanged: (value) {
                      reason = value.trim();
                    },
                    decoration: const InputDecoration(
                      labelText: 'Lý do hủy',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      if (value?.trim().isEmpty ?? true) {
                        return 'Vui lòng nhập lý do.';
                      }

                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),

          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Quay lại', maxLines: 1),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB3261E),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () {
                      if (formKey.currentState!.validate()) {
                        Navigator.pop(dialogContext, reason);
                      }
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Hủy đơn', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _cancelOrder() async {
    if (_busy) return;

    final reason = await _askCancelReason();

    if (reason == null || !mounted) return;

    await _execute(() async {
      final message = await _service.cancelOrder(widget.id, reason);

      if (mounted) {
        _notify(message);
      }
    });
  }

  Future<void> _openReturnForm() async {
    if (_busy) return;

    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ReturnFormScreen(orderId: widget.id)),
    );

    if (mounted) {
      await _load();
    }
  }

  Widget _heading(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _line(
    String label,
    String? value, {
    bool emphasize = false,
    Color? valueColor,
  }) {
    if (value == null || value.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                color: emphasize ? null : const Color(0xFF66756B),
                fontWeight: emphasize ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: emphasize ? FontWeight.bold : FontWeight.w500,
                fontSize: emphasize ? 16 : 14,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateLine(TransactionRecord record, String key, String label) {
    final value = record.text(key);

    return value == null
        ? const SizedBox.shrink()
        : _line(label, formatTransactionDate(value));
  }

  Widget _moneyLine(
    TransactionRecord record,
    String key,
    String label, {
    bool emphasize = false,
    Color? valueColor,
  }) {
    final value = record.number(key);

    return _line(
      label,
      value == null ? null : formatPrice(value),
      emphasize: emphasize,
      valueColor: valueColor,
    );
  }

  Widget _section(List<Widget> children) {
    return Card(
      color: Colors.white,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _statusHeader(TransactionRecord record) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: primaryColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            record.statusLabel,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            '${widget.isOrder ? 'Đơn hàng' : 'Yêu cầu mua'} '
            '#${record.id}',
            style: const TextStyle(color: Color(0xFFDCEDE1)),
          ),

          if (record.object('cancellation')['returnShippingPending'] ==
              true) ...[
            const SizedBox(height: 16),

            const Text(
              'Đã yêu cầu hủy. Đang chờ hàng '
              'được chuyển về người bán.',
              style: TextStyle(color: Colors.white),
            ),
          ],
        ],
      ),
    );
  }

  Widget _delivery(TransactionRecord record) {
    final delivery = record.deliveryContact;

    final address = [
      delivery['deliveryAddressLine'],
      delivery['deliveryWard'],
      delivery['deliveryProvince'],
    ].whereType<String>().where((value) => value.isNotEmpty).join(', ');

    return _section([
      _line('Người nhận', delivery['recipientName'] as String?),

      _line('Số điện thoại', delivery['recipientPhone'] as String?),

      _line('Địa chỉ', address),
    ]);
  }

  Widget _purchaseInfo(TransactionRecord record) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Thông tin yêu cầu'),

        _section([
          _line(
            'Phương thức thanh toán',
            paymentMethodLabel(record.text('paymentMethod')),
          ),

          _moneyLine(record, 'offeredPrice', 'Giá đề xuất'),

          _moneyLine(record, 'shippingFee', 'Phí giao hàng'),

          const Divider(),

          _moneyLine(
            record,
            'totalAmount',
            'Tổng thanh toán',
            emphasize: true,
            valueColor: primaryColor,
          ),

          _dateLine(record, 'createdAt', 'Ngày gửi'),

          _dateLine(record, 'expiresAt', 'Hạn phản hồi'),

          _dateLine(record, 'respondedAt', 'Ngày phản hồi'),

          _line('Ghi chú', record.text('note')),
        ]),

        if (record.orderId != null) ...[
          const SizedBox(height: 16),

          OutlinedButton(
            onPressed: _busy ? null : () => _openOrder(record.orderId!),
            child: const Text('Xem đơn hàng'),
          ),
        ],

        if (record.flag('canAccept') ||
            record.flag('canReject') ||
            record.flag('canWithdraw'))
          _heading('Thao tác'),

        if (record.flag('canAccept') && record.flag('canReject'))
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _purchaseAction('reject'),
                  child: const Text('Từ chối'),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : () => _purchaseAction('accept'),
                  child: const Text('Chấp nhận'),
                ),
              ),
            ],
          )
        else ...[
          if (record.flag('canAccept'))
            FilledButton(
              onPressed: _busy ? null : () => _purchaseAction('accept'),
              child: const Text('Chấp nhận yêu cầu'),
            ),

          if (record.flag('canReject'))
            OutlinedButton(
              onPressed: _busy ? null : () => _purchaseAction('reject'),
              child: const Text('Từ chối yêu cầu'),
            ),
        ],

        if (record.flag('canWithdraw'))
          OutlinedButton(
            onPressed: _busy ? null : () => _purchaseAction('withdraw'),
            child: const Text('Rút yêu cầu mua'),
          ),
      ],
    );
  }

  Widget _shippingTimeline(TransactionRecord record) {
    final events = record.objects('shippingTimeline');
    final cancelCode = cancelCodeLabel(record.text('cancelCode'));

    return _section([
      _dateLine(record, 'createdAt', 'Ngày tạo đơn'),

      _dateLine(record, 'paymentExpiresAt', 'Hạn thanh toán'),

      _dateLine(record, 'pickupDeadline', 'Hạn bàn giao'),

      _dateLine(record, 'pickedUpAt', 'Đã bàn giao'),

      _dateLine(record, 'deliveredAt', 'Đã giao hàng'),

      _dateLine(record, 'completedAt', 'Hoàn thành'),

      _dateLine(record, 'canceledAt', 'Đã hủy lúc'),

      if (cancelCode.isNotEmpty) _line('Phân loại hủy', cancelCode),

      _line('Lý do hủy', record.text('cancelReason')),

      if (events.isNotEmpty) ...[
        const Divider(),

        for (final event in events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.check_circle_outline,
              color: primaryColor,
            ),
            title: Text(
              shippingEventLabel(event['eventType'] as String? ?? ''),
            ),
            subtitle: Text(
              'Thực tế: ${formatTransactionDate(event['actualAt'] as String?)}\n'
              'Ghi nhận: ${formatTransactionDate(event['recordedAt'] as String?)}',
            ),
          ),
      ],
    ]);
  }

  Widget _returnInfo(TransactionRecord request) {
    final images = request.strings('evidenceImages');

    return _section([
      Text(
        returnStatusLabel(request.status),
        style: const TextStyle(
          color: primaryColor,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),

      const SizedBox(height: 12),

      _line('Mã yêu cầu', '#${request.id}'),
      _line('Lý do', request.text('reason')),

      _dateLine(request, 'createdAt', 'Ngày yêu cầu'),

      _dateLine(request, 'processedAt', 'Ngày xử lý'),

      _line('Phản hồi ADMIN', request.text('adminReason')),

      _dateLine(request, 'returnDeadline', 'Hạn bàn giao'),

      _dateLine(request, 'handedOverAt', 'Đã bàn giao'),

      _dateLine(request, 'returnedAt', 'Đã chuyển hoàn'),

      if (images.isNotEmpty) ...[
        const Divider(),

        const Text('Ảnh bằng chứng'),

        const SizedBox(height: 12),

        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final url in images)
              InkWell(
                onTap: () {
                  showDialog<void>(
                    context: context,
                    useRootNavigator: false,
                    builder: (dialogContext) {
                      return Dialog(
                        child: SizedBox(
                          height: 360,
                          child: InteractiveViewer(
                            child: ListingPhoto(url: url, fit: BoxFit.contain),
                          ),
                        ),
                      );
                    },
                  );
                },
                child: SizedBox(
                  width: 90,
                  height: 90,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ListingPhoto(url: url),
                  ),
                ),
              ),
          ],
        ),
      ],
    ]);
  }

  Widget _orderInfo(TransactionRecord record) {
    final returnRequest = _returnRequest;
    final method = record.text('paymentMethod') ?? 'COD';
    final isOnline = method == 'ONLINE';
    final feeRate = record.decimal('platformFeeRate');
    final feeLabel = feeRate == null
        ? 'Phí sàn'
        : 'Phí sàn (${formatRatePercent(feeRate)})';
    final sellerPayout = record.number('sellerPayoutAmount');
    final cancelCode = cancelCodeLabel(record.text('cancelCode'));

    final currentUser = context.watch<AuthProvider>().user;
    final buyerId = (record.object('buyer')['id'] as num?)?.toInt();
    final sellerId = (record.object('seller')['id'] as num?)?.toInt();
    final isBuyer = currentUser != null && currentUser.id == buyerId;
    final isSeller = currentUser != null && currentUser.id == sellerId;
    final canFileComplaint =
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.emailVerified &&
        (isBuyer || isSeller);
    final counterpartyId = isBuyer ? sellerId : buyerId;
    final counterpartyName = isBuyer ? record.sellerName : record.buyerName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Thông tin thanh toán'),

        _section([
          _line('Phương thức thanh toán', paymentMethodLabel(method)),

          _moneyLine(record, 'transactionPrice', 'Giá giao dịch'),

          _moneyLine(record, 'shippingFee', 'Phí giao hàng'),

          const Divider(),

          _moneyLine(
            record,
            'codAmount',
            isOnline ? 'Tổng thanh toán VNPay' : 'Tổng thanh toán (COD)',
            emphasize: true,
          ),

          _moneyLine(record, 'platformFeeAmount', feeLabel),

          if (sellerPayout != null)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFE9F2E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Người bán thực nhận',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                      ),
                    ),
                  ),
                  Text(
                    formatPrice(sellerPayout),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),

          _line('Trạng thái thanh toán', record.codLabel),

          _dateLine(record, 'paymentExpiresAt', 'Hạn thanh toán'),

          _dateLine(record, 'codCollectedAt', 'Thời điểm thu'),

          _dateLine(record, 'codSettledAt', 'Quyết toán lúc'),

          _dateLine(record, 'codRefundedAt', 'Hoàn tiền lúc'),

          if (cancelCode.isNotEmpty) _line('Phân loại hủy', cancelCode),

          const SizedBox(height: 12),

          Text(
            isOnline
                ? 'Đơn hàng thanh toán trực tuyến qua VNPay Sandbox. '
                      'Hệ thống tạm giữ tiền và quyết toán cho người bán sau thời hạn đối soát.'
                : 'Thanh toán tiền mặt khi nhận hàng (COD). '
                      'Hệ thống tạm giữ tiền thu hộ và quyết toán cho người bán sau thời hạn đối soát.',
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ]),

        _heading('Tiến trình giao hàng'),

        _shippingTimeline(record),

        if (returnRequest != null) ...[
          _heading('Yêu cầu trả hàng'),

          _returnInfo(returnRequest),
        ],

        if (_returnError != null) ...[
          _heading('Yêu cầu trả hàng'),

          Text(_returnError!, style: const TextStyle(color: Colors.red)),

          TextButton(
            onPressed: _busy ? null : _load,
            child: const Text('Thử lại'),
          ),
        ],

        const SizedBox(height: 24),

        if (record.flag('canPay')) ...[
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _busy ? null : _payWithVnpay,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Thanh toán VNPay'),
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (record.flag('canConfirmCompletion')) ...[
          FilledButton(
            onPressed: _busy ? null : _confirmCompletion,
            child: const Text('Xác nhận hoàn thành'),
          ),
          const SizedBox(height: 12),
        ],

        if (record.flag('canRequestReturn')) ...[
          OutlinedButton(
            onPressed: _busy ? null : _openReturnForm,
            child: const Text('Yêu cầu trả hàng'),
          ),
          const SizedBox(height: 12),
        ],

        if (record.flag('canCancel')) ...[
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB3261E),
            ),
            onPressed: _busy ? null : _cancelOrder,
            child: const Text('Hủy đơn hàng'),
          ),
          const SizedBox(height: 12),
        ],

        if (canFileComplaint)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFB3261E),
            ),
            onPressed: _busy
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ReportFormScreen(
                          reportType: 'ORDER_COMPLAINT',
                          orderId: record.id,
                          reportedUserId: counterpartyId,
                          reportedUserName: counterpartyName.isEmpty
                              ? null
                              : counterpartyName,
                        ),
                      ),
                    );
                  },
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Khiếu nại đơn hàng'),
          ),
      ],
    );
  }

  Widget _content(TransactionRecord record) {
    final currentUser = context.watch<AuthProvider>().user;
    final buyerId = (record.object('buyer')['id'] as num?)?.toInt();
    final sellerId = (record.object('seller')['id'] as num?)?.toInt();
    final isBuyer = currentUser != null && currentUser.id == buyerId;
    final isSeller = currentUser != null && currentUser.id == sellerId;
    final counterpartyId = isBuyer ? sellerId : buyerId;
    final counterpartyName = isBuyer ? record.sellerName : record.buyerName;
    final canChatCounterparty =
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.emailVerified &&
        (isBuyer || isSeller) &&
        counterpartyId != null;

    return RefreshIndicator(
      onRefresh: _busy ? () async {} : _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _statusHeader(record),

          _heading('Sản phẩm'),

          Card(
            margin: EdgeInsets.zero,
            color: Colors.white,
            child: ListTile(
              leading: const Icon(
                Icons.inventory_2_outlined,
                color: primaryColor,
              ),
              title: Text(record.listingTitle),
              subtitle: Text(
                record.listingAccessible
                    ? 'Xem chi tiết sản phẩm'
                    : 'Sản phẩm không còn khả dụng',
              ),
              trailing: record.listingAccessible
                  ? const Icon(Icons.chevron_right)
                  : null,
              onTap: _busy || !record.listingAccessible
                  ? null
                  : () => _openListing(record),
            ),
          ),

          _heading('Thông tin giao dịch'),

          _section([
            _line('Người mua', record.buyerName),
            _line('Người bán', record.sellerName),
            if (canChatCounterparty) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChatRoomScreen(
                              recipientId: counterpartyId,
                              recipientName: counterpartyName.isEmpty
                                  ? null
                                  : counterpartyName,
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(
                  isBuyer ? 'Nhắn tin người bán' : 'Nhắn tin người mua',
                ),
              ),
            ],
          ]),

          _heading('Địa chỉ nhận hàng'),

          _delivery(record),

          if (widget.isOrder) _orderInfo(record) else _purchaseInfo(record),

          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final record = _record;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.isOrder ? 'Chi tiết đơn hàng' : 'Chi tiết yêu cầu mua',
          ),
          actions: [
            IconButton(
              onPressed: _loading || _busy ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),

        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : record == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error ?? 'Không tìm thấy giao dịch.',
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 16),

                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  ),
                )
              : _content(record),
        ),
      ),
    );
  }
}
