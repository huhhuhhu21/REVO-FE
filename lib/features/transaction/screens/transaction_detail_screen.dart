import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/screens/listing_detail_screen.dart';
import '../../listing/widgets/listing_card.dart';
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

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  final _service = TransactionService();

  TransactionRecord? _record;
  TransactionRecord? _returnRequest;

  bool _loading = true;
  bool _busy = false;

  String? _error;
  String? _returnError;

  static const primaryColor = Color(0xFF17664E);

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _purchaseAction(String action) async {
    if (_busy) return;

    final title = switch (action) {
      'accept' => 'Chấp nhận yêu cầu?',
      'reject' => 'Từ chối yêu cầu?',
      _ => 'Rút yêu cầu mua?',
    };

    final message = switch (action) {
      'accept' =>
        'Đơn hàng sẽ được tạo với mức giá đề xuất. '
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

  Widget _line(String label, String? value) {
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
              style: const TextStyle(color: Color(0xFF66756B)),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w500),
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

  Widget _moneyLine(TransactionRecord record, String key, String label) {
    final value = record.number(key);

    return _line(label, value == null ? null : formatPrice(value));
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
          _moneyLine(record, 'offeredPrice', 'Giá đề xuất'),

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

  String _eventLabel(String event) {
    return switch (event) {
      'CANCEL_REQUESTED' => 'Đã yêu cầu hủy',
      'RETURN_SHIPPING_COMPLETED' => 'Chuyển hoàn thành công',
      'ORDER_COMPLETED' => 'Đơn hàng hoàn thành',
      'ORDER_CANCELED' => 'Đơn hàng đã hủy',
      'RETURN_APPROVED' => 'Đã duyệt trả hàng',
      'RETURN_HANDOVER' => 'Đã bàn giao hàng trả',
      'RETURN_REJECTED' => 'Đã từ chối trả hàng',
      _ => event,
    };
  }

  Widget _shippingTimeline(TransactionRecord record) {
    final events = record.objects('shippingTimeline');

    return _section([
      _dateLine(record, 'createdAt', 'Ngày tạo đơn'),

      _dateLine(record, 'pickupDeadline', 'Hạn bàn giao'),

      _dateLine(record, 'pickedUpAt', 'Đã bàn giao'),

      _dateLine(record, 'deliveredAt', 'Đã giao hàng'),

      _dateLine(record, 'completedAt', 'Hoàn thành'),

      _dateLine(record, 'canceledAt', 'Đã hủy lúc'),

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
            title: Text(_eventLabel(event['eventType'] as String? ?? '')),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Thông tin thanh toán'),

        _section([
          _moneyLine(record, 'transactionPrice', 'Giá giao dịch'),

          _moneyLine(record, 'shippingFee', 'Phí vận chuyển'),

          const Divider(),

          _moneyLine(record, 'codAmount', 'Tổng COD'),

          _line('Trạng thái COD', record.codLabel),

          _dateLine(record, 'codCollectedAt', 'Thời điểm thu'),

          _dateLine(record, 'codSettledAt', 'Quyết toán lúc'),

          _dateLine(record, 'codRefundedAt', 'Hoàn tiền lúc'),

          const SizedBox(height: 12),

          const Text(
            'COD chỉ là dữ liệu thanh toán mô phỏng.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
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

        if (record.flag('canConfirmCompletion'))
          FilledButton(
            onPressed: _busy ? null : _confirmCompletion,
            child: const Text('Xác nhận hoàn thành'),
          ),

        if (record.flag('canRequestReturn'))
          OutlinedButton(
            onPressed: _busy ? null : _openReturnForm,
            child: const Text('Yêu cầu trả hàng'),
          ),

        if (record.flag('canCancel'))
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB3261E),
            ),
            onPressed: _busy ? null : _cancelOrder,
            child: const Text('Hủy đơn hàng'),
          ),
      ],
    );
  }

  Widget _content(TransactionRecord record) {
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
