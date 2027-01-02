import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../listing/models/listing_models.dart';
import '../../notification/widgets/notification_bell_button.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/shipper_models.dart';
import '../services/shipper_service.dart';
import 'shipper_action_screen.dart';

class ShipperScreen extends StatefulWidget {
  final Future<void> Function() onOpenProfile;

  const ShipperScreen({super.key, required this.onOpenProfile});

  @override
  State<ShipperScreen> createState() => _ShipperScreenState();
}

enum _OrderBucket {
  available('Chờ lấy hàng', 'AVAILABLE', null),
  delivering('Đang giao', 'MINE', 'IN_TRANSIT'),
  cancelPending('Chờ chuyển hoàn', 'MINE', 'CANCEL_PENDING'),
  history('Lịch sử', 'MINE', 'ALL');

  final String label;
  final String scope;
  final String? status;

  const _OrderBucket(this.label, this.scope, this.status);
}

enum _ReturnBucket {
  available('Chờ lấy hàng trả', 'AVAILABLE', null),
  returning('Đang trả về shop', 'MINE', 'RETURNING'),
  history('Lịch sử', 'MINE', 'ALL');

  final String label;
  final String scope;
  final String? status;

  const _ReturnBucket(this.label, this.scope, this.status);
}

class _ShipperScreenState extends State<ShipperScreen> {
  final _service = ShipperService();
  final _searchController = TextEditingController();
  final _bellKey = GlobalKey<NotificationBellButtonState>();

  int _tab = 0; // 0: Đơn giao nhận, 1: Đơn trả hàng
  _OrderBucket _orderBucket = _OrderBucket.available;
  _ReturnBucket _returnBucket = _ReturnBucket.available;

  final List<ShipperOrderItem> _orders = [];
  final List<ShipperReturnItem> _returns = [];

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _orderIdFilter;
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
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _orders.clear();
        _returns.clear();
        _page = 0;
        _total = 0;
        _hasNext = false;
      }
    });

    try {
      final nextPage = reset ? 0 : _page + 1;
      if (_tab == 0) {
        final result = await _service.getOrders(
          scope: _orderBucket.scope,
          status: _orderBucket.status,
          orderId: _orderIdFilter,
          page: nextPage,
        );
        if (!mounted) return;
        setState(() {
          _orders.addAll(result.items);
          _page = result.page;
          _total = result.totalElements;
          _hasNext = result.hasNext;
        });
      } else {
        final result = await _service.getReturns(
          scope: _returnBucket.scope,
          status: _returnBucket.status,
          orderId: _orderIdFilter,
          page: nextPage,
        );
        if (!mounted) return;
        setState(() {
          _returns.addAll(result.items);
          _page = result.page;
          _total = result.totalElements;
          _hasNext = result.hasNext;
        });
      }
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

  Future<void> _refresh() async {
    _bellKey.currentState?.reload();
    await _load(reset: true);
  }

  void _changeTab(int index) {
    if (_loading || index == _tab) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = index;
      _searchController.clear();
      _orderIdFilter = null;
    });
    _load(reset: true);
  }

  Future<void> _applySearch() async {
    if (_loading) return;
    final raw = _searchController.text.trim();
    if (raw.isNotEmpty) {
      final parsed = int.tryParse(raw);
      if (parsed == null || parsed <= 0) {
        _notify('Vui lòng nhập mã đơn hàng hợp lệ.');
        return;
      }
      _orderIdFilter = parsed.toString();
    } else {
      _orderIdFilter = null;
    }
    FocusScope.of(context).unfocus();
    await _load(reset: true);
  }

  Future<void> _runAction(
    ShipperAction action, {
    required int targetId,
    String? subtitle,
    String? customDescription,
  }) async {
    if (_loading) return;

    if (action.requiresReason) {
      final result = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => ShipperActionScreen(
            action: action,
            targetId: targetId,
            subtitle: subtitle,
          ),
        ),
      );
      if (!mounted) return;
      if (result != null && result.isNotEmpty) {
        _notify(result);
      }
      await _load(reset: true);
      return;
    }

    final confirmed = await showConfirmDialog(
      context,
      title: '${action.label}?',
      message:
          '${action.idLabel}: #$targetId'
          '${subtitle != null && subtitle.isNotEmpty ? '\n$subtitle' : ''}\n\n'
          '${customDescription ?? action.description}',
      cancelText: 'Hủy',
      confirmText: 'Xác nhận',
      destructive: action.destructive,
    );

    if (!confirmed || !mounted || _loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final message = await _service.execute(
        action,
        targetId: targetId,
        actualAt: DateTime.now(),
      );
      if (!mounted) return;
      _notify(message);
    } catch (e) {
      if (!mounted) return;
      final status = e is DioException ? e.response?.statusCode : null;
      final uncertain = status == null || status >= 500 || status == 408;
      _notify(
        uncertain
            ? 'Chưa xác định được kết quả. Vui lòng làm mới để kiểm tra trạng thái.'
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
  }

  Widget _bucketChip({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.pillBorder,
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: TextField(
            controller: _searchController,
            enabled: !_loading,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _applySearch(),
            style: AppTheme.tabularStyle(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Tìm theo mã đơn hàng...',
              prefixIcon: const Icon(Icons.search, size: 20),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_orderIdFilter != null ||
                      _searchController.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Xóa',
                      onPressed: _loading
                          ? null
                          : () {
                              _searchController.clear();
                              _orderIdFilter = null;
                              _load(reset: true);
                            },
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  IconButton(
                    tooltip: 'Tìm kiếm',
                    onPressed: _loading ? null : _applySearch,
                    icon: const Icon(Icons.arrow_forward, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _tab == 0
                  ? [
                      for (final bucket in _OrderBucket.values) ...[
                        _bucketChip(
                          label: bucket.label,
                          selected: _orderBucket == bucket,
                          onTap: _loading || _orderBucket == bucket
                              ? null
                              : () {
                                  setState(() => _orderBucket = bucket);
                                  _load(reset: true);
                                },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ]
                  : [
                      for (final bucket in _ReturnBucket.values) ...[
                        _bucketChip(
                          label: bucket.label,
                          selected: _returnBucket == bucket,
                          onTap: _loading || _returnBucket == bucket
                              ? null
                              : () {
                                  setState(() => _returnBucket = bucket);
                                  _load(reset: true);
                                },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            '$_total ${_tab == 0 ? 'đơn vận chuyển' : 'đơn trả hàng'}',
            style: AppTheme.tabularStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _addressBlock({
    required IconData icon,
    required Color iconColor,
    required String heading,
    required String contactName,
    String? phone,
    required String address,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  heading,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  phone != null && phone.isNotEmpty
                      ? '$contactName · $phone'
                      : contactName,
                  style: AppTheme.tabularStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (address.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    address,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderCard(ShipperOrderItem order) {
    final badgeStatus = order.hasCancellationPending
        ? 'CANCEL_PENDING'
        : order.status;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Đơn #${order.id}',
                  style: AppTheme.tabularStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 6),
                StatusBadge(
                  label: paymentMethodShortLabel(order.paymentMethod),
                  tone: order.isOnline ? StatusTone.info : StatusTone.neutral,
                  showDot: false,
                  fontSize: 10.5,
                ),
                const Spacer(),
                Flexible(
                  child: StatusBadge.fromStatus(
                    badgeStatus,
                    label: order.statusLabel,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              order.listingTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            _addressBlock(
              icon: Icons.storefront_outlined,
              iconColor: AppColors.primary,
              heading: 'Lấy hàng tại người bán',
              contactName: order.sellerName,
              phone: order.sellerPhone,
              address: order.pickupAddress,
            ),
            const SizedBox(height: 8),
            _addressBlock(
              icon: Icons.location_on_outlined,
              iconColor: AppColors.dangerText,
              heading: 'Giao tới người nhận',
              contactName: order.recipientName,
              phone: order.recipientPhone,
              address: order.deliveryAddress,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: order.isOnline
                    ? AppColors.infoBg
                    : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    order.isOnline
                        ? Icons.verified_outlined
                        : Icons.payments_outlined,
                    size: 17,
                    color: order.isOnline
                        ? AppColors.infoText
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.isOnline ? 'Thanh toán' : 'Thu tiền mặt',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    order.isOnline
                        ? 'Đã thanh toán VNPay'
                        : formatPrice(order.cashToCollect),
                    style: AppTheme.tabularStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: order.isOnline
                          ? AppColors.infoText
                          : AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            if (order.pickupDeadline != null &&
                order.status == 'PENDING_PICKUP') ...[
              const SizedBox(height: 8),
              Text(
                'Hạn lấy hàng: ${formatTransactionDate(order.pickupDeadline)}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.warningText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (order.pickedUpAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'Đã lấy lúc: ${formatTransactionDate(order.pickedUpAt)}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (order.deliveredAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Đã giao lúc: ${formatTransactionDate(order.deliveredAt)}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (order.canPickup || order.canMarkPickupFailed) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (order.canMarkPickupFailed)
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.dangerText,
                            side: const BorderSide(
                              color: AppColors.dangerBorder,
                            ),
                          ),
                          onPressed: _loading
                              ? null
                              : () => _runAction(
                                  ShipperAction.pickupFailed,
                                  targetId: order.id,
                                  subtitle: order.listingTitle,
                                ),
                          child: const Text('Lấy thất bại'),
                        ),
                      ),
                    ),
                  if (order.canMarkPickupFailed && order.canPickup)
                    const SizedBox(width: 8),
                  if (order.canPickup)
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: FilledButton(
                          onPressed: _loading
                              ? null
                              : () => _runAction(
                                  ShipperAction.pickup,
                                  targetId: order.id,
                                  subtitle: order.listingTitle,
                                ),
                          child: const Text('Nhận & lấy hàng'),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (order.canDeliver || order.canMarkDeliveryFailed) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (order.canMarkDeliveryFailed)
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.dangerText,
                            side: const BorderSide(
                              color: AppColors.dangerBorder,
                            ),
                          ),
                          onPressed: _loading
                              ? null
                              : () => _runAction(
                                  ShipperAction.deliveryFailed,
                                  targetId: order.id,
                                  subtitle: order.listingTitle,
                                ),
                          child: const Text('Giao thất bại'),
                        ),
                      ),
                    ),
                  if (order.canMarkDeliveryFailed && order.canDeliver)
                    const SizedBox(width: 8),
                  if (order.canDeliver)
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: FilledButton(
                          onPressed: _loading
                              ? null
                              : () => _runAction(
                                  ShipperAction.deliver,
                                  targetId: order.id,
                                  subtitle: order.isOnline
                                      ? 'Đã thanh toán trước qua VNPay'
                                      : 'Thu tiền mặt: ${formatPrice(order.cashToCollect)}',
                                  customDescription: order.isOnline
                                      ? 'Xác nhận đã giao kiện hàng đến tay người nhận. Không thu thêm tiền mặt.'
                                      : 'Xác nhận đã giao kiện hàng và thu đủ ${formatPrice(order.cashToCollect)} tiền mặt từ người nhận.',
                                ),
                          child: const Text('Giao thành công'),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (order.canCompleteReturnShipping) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: FilledButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _runAction(
                          ShipperAction.completeReturnShipping,
                          targetId: order.id,
                          subtitle: order.listingTitle,
                        ),
                  icon: const Icon(Icons.undo_outlined, size: 17),
                  label: const Text('Xác nhận đã hoàn về shop'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _returnCard(ShipperReturnItem rr) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Trả hàng #${rr.id} · Đơn #${rr.orderId}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: StatusBadge.fromStatus(
                    rr.status,
                    label: returnStatusLabel(rr.status),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              rr.listingTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            if (rr.reason.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Lý do trả: ${rr.reason}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 10),
            _addressBlock(
              icon: Icons.person_pin_circle_outlined,
              iconColor: AppColors.warningText,
              heading: 'Lấy hàng trả từ người mua',
              contactName: rr.buyerName,
              phone: rr.buyerPickupPhone,
              address: rr.buyerPickupAddress,
            ),
            const SizedBox(height: 8),
            _addressBlock(
              icon: Icons.storefront_outlined,
              iconColor: AppColors.primary,
              heading: 'Trả hàng về người bán',
              contactName: rr.sellerName,
              phone: rr.sellerPhone,
              address: rr.sellerReturnAddress,
            ),
            if (rr.returnDeadline != null &&
                rr.status == 'AWAITING_HANDOVER') ...[
              const SizedBox(height: 8),
              Text(
                'Hạn bàn giao: ${formatTransactionDate(rr.returnDeadline)}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.warningText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (rr.handedOverAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'Đã lấy hàng trả: ${formatTransactionDate(rr.handedOverAt)}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (rr.returnedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Đã trả về shop: ${formatTransactionDate(rr.returnedAt)}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (rr.canRecordHandover || rr.canRecordHandoverFailed) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (rr.canRecordHandoverFailed)
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.dangerText,
                            side: const BorderSide(
                              color: AppColors.dangerBorder,
                            ),
                          ),
                          onPressed: _loading
                              ? null
                              : () => _runAction(
                                  ShipperAction.returnHandoverFailed,
                                  targetId: rr.id,
                                  subtitle: 'Đơn #${rr.orderId}',
                                ),
                          child: const Text('Bàn giao thất bại'),
                        ),
                      ),
                    ),
                  if (rr.canRecordHandoverFailed && rr.canRecordHandover)
                    const SizedBox(width: 8),
                  if (rr.canRecordHandover)
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: FilledButton(
                          onPressed: _loading
                              ? null
                              : () => _runAction(
                                  ShipperAction.returnHandover,
                                  targetId: rr.id,
                                  subtitle: 'Đơn #${rr.orderId}',
                                ),
                          child: const Text('Nhận hàng trả'),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (rr.canRecordReceipt) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: FilledButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _runAction(
                          ShipperAction.returnReceipt,
                          targetId: rr.id,
                          subtitle: 'Đơn #${rr.orderId}',
                        ),
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: const Text('Xác nhận đã trả về shop'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return RevoSectionCard(
        child: Column(
          children: [
            const Icon(
              Icons.error_outline,
              size: 34,
              color: AppColors.dangerText,
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _load(reset: true),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    final empty = _tab == 0 ? _orders.isEmpty : _returns.isEmpty;
    if (empty) {
      return RevoSectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Column(
          children: [
            Icon(
              _tab == 0
                  ? Icons.local_shipping_outlined
                  : Icons.assignment_return_outlined,
              size: 44,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 10),
            Text(
              _tab == 0
                  ? 'Chưa có đơn giao nhận nào trong mục này.'
                  : 'Chưa có đơn trả hàng nào trong mục này.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    if (_hasNext) {
      return Center(
        child: OutlinedButton(
          onPressed: () => _load(reset: false),
          child: const Text('Xem thêm'),
        ),
      );
    }
    return const SizedBox(height: 20);
  }

  @override
  Widget build(BuildContext context) {
    final itemCount = _tab == 0 ? _orders.length : _returns.length;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: const Border(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text.rich(
              TextSpan(
                text: 'revo',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.15,
                ),
                children: [
                  TextSpan(
                    text: '.',
                    style: TextStyle(color: AppColors.logoAccent),
                  ),
                  TextSpan(
                    text: ' Giao hàng',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Nhân viên vận chuyển',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.85),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          NotificationBellButton(key: _bellKey, onReturned: _refresh),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Tài khoản',
            onPressed: _loading
                ? null
                : () async {
                    await widget.onOpenProfile();
                    if (mounted) {
                      await _refresh();
                    }
                  },
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _filters()),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _tab == 0
                        ? _orderCard(_orders[index])
                        : _returnCard(_returns[index]),
                    childCount: itemCount,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                sliver: SliverToBoxAdapter(child: _footer()),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _changeTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping),
              label: 'Đơn giao nhận',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_return_outlined),
              selectedIcon: Icon(Icons.assignment_return),
              label: 'Đơn trả hàng',
            ),
          ],
        ),
      ),
    );
  }
}
