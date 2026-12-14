import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../core/network/api_error.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';
import 'admin_action_screen.dart';

class AdminScreen extends StatefulWidget {
  final Future<void> Function() onOpenProfile;

  const AdminScreen({super.key, required this.onOpenProfile});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _service = AdminService();
  final _searchController = TextEditingController();

  final List<TransactionRecord> _items = [];

  static const primaryColor = Color(0xFF17664E);

  int _tab = 0;
  int _page = 0;
  int _total = 0;

  bool _loading = false;
  bool _hasNext = false;
  bool _activeOnly = true;

  String _status = 'ALL';
  String _codStatus = 'ALL';

  String? _idFilter;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load({required bool reset}) async {
    if (_loading || _tab == 3) return;

    setState(() {
      _loading = true;
      _error = null;

      if (reset) {
        _items.clear();
        _page = 0;
        _total = 0;
        _hasNext = false;
      }
    });

    try {
      final nextPage = reset ? 0 : _page + 1;

      final result = await (switch (_tab) {
        0 => _service.getOrders(
          page: nextPage,
          status: _status,
          codStatus: _codStatus,
          orderId: _idFilter,
        ),

        1 => _service.getReturns(
          page: nextPage,
          status: _status,
          orderId: _idFilter,
        ),

        _ => _service.getRestrictions(
          page: nextPage,
          activeOnly: _activeOnly,
          userId: _idFilter,
        ),
      });

      if (!mounted) return;

      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.totalElements;
        _hasNext = result.hasNext;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _changeTab(int index) {
    if (_loading || index == _tab) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _tab = index;
      _items.clear();

      _page = 0;
      _total = 0;
      _hasNext = false;

      _status = 'ALL';
      _codStatus = 'ALL';
      _activeOnly = true;

      _searchController.clear();
      _idFilter = null;
      _error = null;
    });

    _load(reset: true);
  }

  Future<void> _search() async {
    if (_loading) return;

    final value = _searchController.text.trim();

    final id = int.tryParse(value);

    if (value.isNotEmpty && (id == null || id <= 0)) {
      _notify('Vui lòng nhập ID hợp lệ.');
      return;
    }

    FocusScope.of(context).unfocus();

    _idFilter = id?.toString();

    await _load(reset: true);
  }

Future<void> _openAction(AdminAction action, {int? targetId}) async {
    if (_loading) return;

    final quickAction =
        action.requiresTime || action == AdminAction.approveReturn;

    // Các thao tác chỉ cần xác nhận.
    if (quickAction) {
      if (targetId == null) {
        _notify('Không xác định được ID.');
        return;
      }

      final confirmed = await showConfirmDialog(
        context,
        title: '${action.label}?',
        message:
            '${action.idLabel}: #$targetId\n\n'
            '${action.description}',
        cancelText: 'Hủy',
        confirmText: 'Xác nhận',
      );

      if (!confirmed || !mounted || _loading) return;

      setState(() {
        _loading = true;
        _error = null;
      });

      try {
        final result = await _service.execute(
          action,
          id: targetId.toString(),
          text: '',
          actualAt: action.requiresTime ? DateTime.now() : null,
        );

        if (!mounted) return;

        _notify(result);
      } catch (e) {
        if (!mounted) return;

        final status = e is DioException ? e.response?.statusCode : null;

        final uncertain = status == null || status >= 500 || status == 408;

        _notify(
          uncertain
              ? 'Chưa xác định được kết quả. '
                    'Vui lòng kiểm tra lại trạng thái.'
              : ApiError.message(e),
        );
      } finally {
        if (mounted) {
          setState(() {
            _loading = false;
          });

          await _load(reset: true);
        }
      }

      return;
    }

    // Các thao tác cần nhập ID hoặc lý do.
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => AdminActionScreen(action: action, targetId: targetId),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      _notify(result);
    }

    await _load(reset: true);
  }

  Widget _dropdown({
    required String label,
    required String value,
    required Map<String, String> options,
    required ValueChanged<String> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$_tab-$label-$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final entry in options.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: _loading
            ? null
            : (value) {
                if (value != null) {
                  onChanged(value);
                }
              },
      ),
    );
  }

  Widget _filters() {
    final orderStatuses = [
      'ALL',
      'PENDING_PAYMENT',
      'PENDING_PICKUP',
      'IN_TRANSIT',
      'DELIVERED',
      'COMPLETED',
      'CANCELED',
      'RETURNED',
    ];

    final returnStatuses = [
      'ALL',
      'PENDING',
      'AWAITING_HANDOVER',
      'RETURNING',
      'RETURNED',
      'REJECTED',
      'HANDOVER_EXPIRED',
    ];

    final codStatuses = [
      'ALL',
      'NOT_COLLECTED',
      'HELD',
      'SETTLED',
      'REFUNDED',
      'NO_COLLECTION',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_tab == 2) ...[
          FilledButton.icon(
            onPressed: _loading
                ? null
                : () => _openAction(AdminAction.restrictUser),
            icon: const Icon(Icons.person_off_outlined),
            label: const Text('Hạn chế tài khoản'),
          ),

          const SizedBox(height: 16),
        ],

        TextField(
          controller: _searchController,
          enabled: !_loading,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            labelText: _tab == 2
                ? 'Tìm theo ID người dùng'
                : 'Tìm theo mã đơn hàng',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              onPressed: _loading ? null : _search,
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),

        if (_tab == 0)
          _dropdown(
            label: 'Trạng thái đơn',
            value: _status,
            options: {
              for (final value in orderStatuses)
                value: transactionStatusLabel(value),
            },
            onChanged: (value) {
              setState(() {
                _status = value;
              });

              _load(reset: true);
            },
          ),

        if (_tab == 0)
          _dropdown(
            label: 'Trạng thái COD',
            value: _codStatus,
            options: {
              for (final value in codStatuses)
                value: value == 'ALL' ? 'Tất cả' : codStatusLabel(value),
            },
            onChanged: (value) {
              setState(() {
                _codStatus = value;
              });

              _load(reset: true);
            },
          ),

        if (_tab == 1)
          _dropdown(
            label: 'Trạng thái trả hàng',
            value: _status,
            options: {
              for (final value in returnStatuses)
                value: value == 'ALL' ? 'Tất cả' : returnStatusLabel(value),
            },
            onChanged: (value) {
              setState(() {
                _status = value;
              });

              _load(reset: true);
            },
          ),

        if (_tab == 2)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Chỉ xem hạn chế đang hiệu lực'),
            value: _activeOnly,
            onChanged: _loading
                ? null
                : (value) {
                    setState(() {
                      _activeOnly = value;
                    });

                    _load(reset: true);
                  },
          ),

        const SizedBox(height: 16),

        Text(
          '$_total kết quả',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),

        const SizedBox(height: 16),
      ],
    );
  }

  Widget _line(String label, Object? value) {
    if (value == null || value.toString().isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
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
            child: Text(value.toString(), textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }

  Widget _date(TransactionRecord record, String field, String label) {
    final value = record.text(field);

    return value == null
        ? const SizedBox.shrink()
        : _line(label, formatTransactionDate(value));
  }

  Widget _card({
    required String title,
    required String status,
    required List<Widget> children,
  }) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                label: Text(status),
                backgroundColor: const Color(0xFFE9F2E9),
              ),
            ),

            const Divider(),

            ...children,
          ],
        ),
      ),
    );
  }

  Widget _actionButton(TransactionRecord record, AdminAction action) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: FilledButton(
        onPressed: _loading
            ? null
            : () => _openAction(action, targetId: record.id),
        style: FilledButton.styleFrom(
          backgroundColor: action.destructive ? const Color(0xFFB3261E) : null,
          minimumSize: const Size(0, 48),
        ),
        child: Text(action.label, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _orderCard(TransactionRecord order) {
    final pendingCancellation = order.flag('hasCancellationPending');

    final pendingException = order.flag('hasPendingException');

    final cod = order.text('codStatus');
    final paymentMethod = order.text('paymentMethod') ?? 'COD';
    final validPreDeliveryPayment = paymentMethod == 'ONLINE'
        ? cod == 'HELD'
        : cod == 'NOT_COLLECTED';

    final price = order.number('transactionPrice');
    final shippingFee = order.number('shippingFee');
    final codAmount = order.number('codAmount');
    final platformFee = order.number('platformFeeAmount');
    final feeRate = order.decimal('platformFeeRate');
    final sellerPayout = order.number('sellerPayoutAmount');

    final canPickup =
        order.status == 'PENDING_PICKUP' &&
        validPreDeliveryPayment &&
        !pendingCancellation;

    final canDeliver =
        order.status == 'IN_TRANSIT' &&
        order.text('pickedUpAt') != null &&
        validPreDeliveryPayment &&
        !pendingCancellation &&
        !pendingException;

    final canCompleteReturnShipping =
        order.status == 'IN_TRANSIT' &&
        order.text('pickedUpAt') != null &&
        pendingCancellation;

    return _card(
      title: 'Đơn hàng #${order.id}',
      status: pendingCancellation ? 'Đang chờ chuyển hoàn' : order.statusLabel,
      children: [
        _line('ID người mua', order.number('buyerId')),

        _line('ID người bán', order.number('sellerId')),

        _line('Phương thức', paymentMethodLabel(paymentMethod)),

        if (price != null) _line('Giá giao dịch', formatPrice(price)),

        if (shippingFee != null) _line('Phí giao hàng', formatPrice(shippingFee)),

        if (codAmount != null) _line('Tổng thanh toán', formatPrice(codAmount)),

        if (platformFee != null)
          _line(
            feeRate == null
                ? 'Phí sàn'
                : 'Phí sàn (${formatRatePercent(feeRate)})',
            formatPrice(platformFee),
          ),

        if (sellerPayout != null)
          _line('Thực nhận người bán', formatPrice(sellerPayout)),

        _line('Trạng thái thanh toán', order.codLabel),

        _date(order, 'createdAt', 'Ngày tạo'),
        _date(order, 'pickedUpAt', 'Đã lấy hàng'),
        _date(order, 'deliveredAt', 'Đã giao hàng'),

        if (pendingException)
          const Text(
            'Đơn hàng đang có ngoại lệ chưa xử lý.',
            style: TextStyle(color: Colors.red),
          ),

        if (canPickup) _actionButton(order, AdminAction.pickup),

        if (canDeliver) ...[
          _actionButton(order, AdminAction.deliver),
          _actionButton(order, AdminAction.deliveryFailed),
        ],

        if (canCompleteReturnShipping)
          _actionButton(order, AdminAction.completeReturnShipping),
      ],
    );
  }

  void _viewEvidence(String url) {
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        return Dialog(
          child: SizedBox(
            height: 400,
            width: double.infinity,
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ),

                Expanded(
                  child: InteractiveViewer(
                    child: ListingPhoto(url: url, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _evidenceImages(TransactionRecord request) {
    final images = request.strings('evidenceImages');

    if (images.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ảnh bằng chứng',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),

          const SizedBox(height: 12),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final url in images)
                InkWell(
                  onTap: () => _viewEvidence(url),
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
      ),
    );
  }

  Widget _returnCard(TransactionRecord request) {
    final orderId = request.number('orderId');

    return _card(
      title: 'Trả hàng #${request.id}',
      status: returnStatusLabel(request.status),
      children: [
        _line('Mã đơn hàng', orderId),

        _line('ID người mua', request.number('buyerId')),

        _date(request, 'createdAt', 'Ngày yêu cầu'),

        const SizedBox(height: 12),

        const Text(
          'Lý do trả hàng',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 8),

        Text(request.text('reason') ?? ''),

        _evidenceImages(request),

        const SizedBox(height: 16),

        _line('ADMIN xử lý', request.number('processedBy')),

        _line('Phản hồi ADMIN', request.text('adminReason')),

        _date(request, 'processedAt', 'Ngày xử lý'),

        _date(request, 'returnDeadline', 'Hạn bàn giao'),

        _date(request, 'handedOverAt', 'Đã bàn giao'),

        _date(request, 'returnedAt', 'Đã nhận lại hàng'),

        if (request.flag('canApprove') && request.flag('canReject')) ...[
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _loading
                      ? null
                      : () => _openAction(
                          AdminAction.rejectReturn,
                          targetId: request.id,
                        ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Từ chối', maxLines: 1, softWrap: false),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: FilledButton(
                  onPressed: _loading
                      ? null
                      : () => _openAction(
                          AdminAction.approveReturn,
                          targetId: request.id,
                        ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Chấp nhận', maxLines: 1, softWrap: false),
                  ),
                ),
              ),
            ],
          ),
        ] else ...[
          if (request.flag('canApprove'))
            _actionButton(request, AdminAction.approveReturn),

          if (request.flag('canReject'))
            _actionButton(request, AdminAction.rejectReturn),
        ],

        if (request.flag('canRecordHandover'))
          _actionButton(request, AdminAction.returnHandover),

        if (request.flag('canRecordReceipt'))
          _actionButton(request, AdminAction.returnReceipt),
      ],
    );
  }

  Widget _restrictionCard(TransactionRecord restriction) {
    final active = restriction.flag('active');

    return _card(
      title: 'Hạn chế #${restriction.id}',
      status: active ? 'Đang hiệu lực' : 'Đã gỡ hạn chế',
      children: [
        _line('ID người dùng', restriction.number('userId')),

        _line('ADMIN thực hiện', restriction.number('restrictedBy')),

        _line('Lý do hạn chế', restriction.text('reason')),

        _date(restriction, 'restrictedAt', 'Thời điểm hạn chế'),

        if (!active) ...[
          const Divider(),

          _line('ADMIN gỡ hạn chế', restriction.number('releasedBy')),

          _line('Lý do gỡ', restriction.text('releaseReason')),

          _date(restriction, 'releasedAt', 'Thời điểm gỡ'),
        ],

        if (active) _actionButton(restriction, AdminAction.releaseRestriction),
      ],
    );
  }

  Widget _item(TransactionRecord record) {
    return switch (_tab) {
      0 => _orderCard(record),
      1 => _returnCard(record),
      _ => _restrictionCard(record),
    };
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Column(
        children: [
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red),
          ),

          const SizedBox(height: 12),

          OutlinedButton(
            onPressed: () {
              _load(reset: _items.isEmpty);
            },
            child: const Text('Thử lại'),
          ),
        ],
      );
    }

    if (_items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.inventory_2_outlined, size: 56, color: Colors.grey),

            SizedBox(height: 16),

            Text('Không có dữ liệu phù hợp.'),
          ],
        ),
      );
    }

    if (_hasNext) {
      return OutlinedButton(
        onPressed: () {
          _load(reset: false);
        },
        child: const Text('Xem thêm'),
      );
    }

    return const SizedBox(height: 24);
  }

  Widget _moderationPage() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Kiểm duyệt bài đăng',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 16),

        Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: primaryColor,
                  size: 56,
                ),

                const SizedBox(height: 16),

                const Text(
                  'Ẩn bài đăng vi phạm',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 12),

                const Text(
                  'Nhập ID bài đăng và lý do để thực hiện '
                  'kiểm duyệt. Cần kiểm tra đúng ID '
                  'trước khi xác nhận.',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 24),

                FilledButton.icon(
                  onPressed: () {
                    _openAction(AdminAction.hideListing);
                  },
                  icon: const Icon(Icons.visibility_off_outlined),
                  label: const Text('Ẩn bài đăng'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _recordsPage() {
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(child: _filters()),
          ),

          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _item(_items[index]),
                childCount: _items.length,
              ),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(child: _footer()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('revo. ADMIN', style: TextStyle(fontWeight: FontWeight.bold)),

            Text('Quản trị hệ thống', style: TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          if (_tab != 3)
            IconButton(
              tooltip: 'Làm mới',
              onPressed: _loading ? null : () => _load(reset: true),
              icon: const Icon(Icons.refresh),
            ),

          IconButton(
            tooltip: 'Tài khoản',
            onPressed: _loading
                ? null
                : () async {
                    await widget.onOpenProfile();

                    if (mounted) {
                      await _load(reset: true);
                    }
                  },
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),

      body: SafeArea(child: _tab == 3 ? _moderationPage() : _recordsPage()),

      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _changeTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            label: 'Đơn hàng',
          ),

          NavigationDestination(
            icon: Icon(Icons.assignment_return_outlined),
            label: 'Trả hàng',
          ),

          NavigationDestination(
            icon: Icon(Icons.person_off_outlined),
            label: 'Hạn chế',
          ),

          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            label: 'Kiểm duyệt',
          ),
        ],
      ),
    );
  }
}
