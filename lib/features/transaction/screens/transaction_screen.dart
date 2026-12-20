import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../profile/services/profile_service.dart';
import '../models/transaction_models.dart';
import '../services/listing_thumbnail_cache.dart';
import '../services/transaction_service.dart';
import 'transaction_detail_screen.dart';

class TransactionScreen extends StatefulWidget {
  const TransactionScreen({super.key});

  @override
  State<TransactionScreen> createState() => _TransactionScreenState();
}

class _TransactionScreenState extends State<TransactionScreen> {
  final _service = TransactionService();
  final _profileService = ProfileService();
  final _scrollController = ScrollController();

  final List<TransactionRecord> _items = [];
  final Map<int, TransactionRecord> _linkedOrders = {};
  final Map<int, UserReputation?> _buyerReputations = {};

  bool _orders = false;
  bool _received = false;

  String _role = 'ALL';
  String _status = 'ALL';

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  int _loadSeq = 0;

  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loading || !_hasNext || _error != null) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 220) {
      _load(reset: false);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (_loading) return;

    final seq = ++_loadSeq;

    setState(() {
      _loading = true;
      _error = null;

      if (reset) {
        _items.clear();
        _linkedOrders.clear();
        _buyerReputations.clear();
        _page = 0;
        _total = 0;
        _hasNext = false;
      }
    });

    try {
      final nextPage = reset ? 0 : _page + 1;
      final isOrdersTab = _orders;

      final result = isOrdersTab
          ? await _service.getOrders(
              role: _role,
              status: _status,
              page: nextPage,
            )
          : await _service.getPurchaseRequests(
              received: _received,
              status: _status,
              page: nextPage,
            );

      if (!mounted || seq != _loadSeq) return;

      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.totalElements;
        _hasNext = result.hasNext;
      });

      _prefetchThumbnails(result.items, seq);

      if (!isOrdersTab) {
        _syncLinkedOrderStatuses(result.items, seq);
        if (_received) {
          _prefetchBuyerReputations(result.items, seq);
        }
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;

      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted && seq == _loadSeq) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _prefetchThumbnails(
    List<TransactionRecord> items,
    int seq,
  ) async {
    final ids = items
        .where((item) {
          final direct = item.object('listing')['thumbnailUrl'] as String?;
          return (direct == null || direct.trim().isEmpty) &&
              item.listingId != null;
        })
        .map((item) => item.listingId!)
        .toSet();

    if (ids.isEmpty) return;

    final updated = await ListingThumbnailCache.prefetchAll(ids);
    if (updated && mounted && seq == _loadSeq) {
      setState(() {});
    }
  }

  Future<void> _syncLinkedOrderStatuses(
    List<TransactionRecord> items,
    int seq,
  ) async {
    final orderIds = items
        .where(
          (item) =>
              item.status == 'ACCEPTED' &&
              item.orderId != null &&
              !_linkedOrders.containsKey(item.orderId),
        )
        .map((item) => item.orderId!)
        .toSet()
        .toList();

    if (orderIds.isEmpty) return;

    final fetched = await Future.wait(
      orderIds.map((orderId) async {
        try {
          return await _service.getOrderDetail(orderId);
        } catch (_) {
          return null;
        }
      }),
    );

    if (!mounted || seq != _loadSeq) return;

    final updates = <int, TransactionRecord>{};
    for (final order in fetched) {
      if (order != null) {
        updates[order.id] = order;
      }
    }

    if (updates.isNotEmpty) {
      setState(() {
        _linkedOrders.addAll(updates);
      });
    }
  }

  Future<void> _prefetchBuyerReputations(
    List<TransactionRecord> items,
    int seq,
  ) async {
    final buyerIds = items
        .map((item) => (item.object('buyer')['id'] as num?)?.toInt())
        .whereType<int>()
        .where((id) => !_buyerReputations.containsKey(id))
        .toSet()
        .toList();

    if (buyerIds.isEmpty) return;

    final fetched = await Future.wait(
      buyerIds.map((buyerId) async {
        try {
          final rep = await _profileService.getUserReputation(buyerId);
          return MapEntry(buyerId, rep);
        } catch (_) {
          return null;
        }
      }),
    );

    if (!mounted || seq != _loadSeq) return;

    final updates = <int, UserReputation?>{};
    for (final entry in fetched) {
      if (entry != null) {
        updates[entry.key] = entry.value;
      }
    }

    if (updates.isNotEmpty) {
      setState(() {
        _buyerReputations.addAll(updates);
      });
    }
  }

  String _effectiveStatus(TransactionRecord item) {
    if (!_orders && item.status == 'ACCEPTED') {
      final orderStatus = item.text('orderStatus');
      final cancelCode = item.text('cancelCode');
      final linked = item.orderId != null ? _linkedOrders[item.orderId!] : null;
      if (orderStatus == 'CANCELED' ||
          cancelCode == 'PAYMENT_EXPIRED' ||
          linked?.status == 'CANCELED') {
        return 'CANCELED';
      }
    }
    return item.status;
  }

  Future<void> _openDetail(TransactionRecord item) async {
    final openLinkedOrder =
        !_orders && item.status == 'ACCEPTED' && item.orderId != null;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TransactionDetailScreen(
          id: openLinkedOrder ? item.orderId! : item.id,
          isOrder: _orders || openLinkedOrder,
        ),
      ),
    );

    if (mounted) {
      await _load(reset: true);
    }
  }

  // Tầng 1: Tab Yêu cầu mua / Đơn hàng
  Widget _tierOneTabs() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: Row(
        children: [
          _tabItem(
            label: 'Yêu cầu mua',
            active: !_orders,
            onTap: _loading || !_orders
                ? null
                : () {
                    setState(() {
                      _orders = false;
                      _status = 'ALL';
                    });
                    _load(reset: true);
                  },
          ),
          _tabItem(
            label: 'Đơn hàng',
            active: _orders,
            onTap: _loading || _orders
                ? null
                : () {
                    setState(() {
                      _orders = true;
                      _status = 'ALL';
                    });
                    _load(reset: true);
                  },
          ),
        ],
      ),
    );
  }

  Widget _tabItem({
    required String label,
    required bool active,
    required VoidCallback? onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? AppColors.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
              if (active && !_loading) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: AppRadius.pillBorder,
                  ),
                  child: Text(
                    '$_total',
                    style: AppTheme.tabularStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Tầng 2: Hàng chip vai trò + chip trạng thái trượt ngang
  Widget _tierTwoChipStrip() {
    final roleOptions = _orders
        ? const [
            ('ALL', 'Tất cả'),
            ('BUYER', 'Đơn mua'),
            ('SELLER', 'Đơn bán'),
          ]
        : const [('SENT', 'Đã gửi'), ('RECEIVED', 'Đã nhận')];

    final activeRole = _orders ? _role : (_received ? 'RECEIVED' : 'SENT');

    final statuses = _orders
        ? const ['ALL', 'PROCESSING', 'COMPLETED', 'CANCELED', 'RETURNED']
        : const ['ALL', 'PENDING', 'ACCEPTED', 'REJECTED', 'EXPIRED', 'ENDED'];

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            for (int i = 0; i < roleOptions.length; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              _filterChip(
                label: roleOptions[i].$2,
                selected: activeRole == roleOptions[i].$1,
                isRole: true,
                onTap: _loading
                    ? null
                    : () {
                        final key = roleOptions[i].$1;
                        if (activeRole == key) return;
                        setState(() {
                          _status = 'ALL';
                          if (_orders) {
                            _role = key;
                          } else {
                            _received = key == 'RECEIVED';
                          }
                        });
                        _load(reset: true);
                      },
              ),
            ],
            Container(
              width: 1,
              height: 20,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              color: AppColors.borderStrong,
            ),
            for (int i = 0; i < statuses.length; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              _filterChip(
                label: statuses[i] == 'ALL'
                    ? 'Mọi trạng thái'
                    : transactionStatusLabel(statuses[i]),
                selected: _status == statuses[i],
                isRole: false,
                onTap: _loading
                    ? null
                    : () {
                        if (_status == statuses[i]) return;
                        setState(() {
                          _status = statuses[i];
                        });
                        _load(reset: true);
                      },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required bool isRole,
    required VoidCallback? onTap,
  }) {
    final bg = selected
        ? (isRole ? AppColors.primarySoft : AppColors.primary)
        : AppColors.surface;
    final fg = selected
        ? (isRole ? AppColors.primary : Colors.white)
        : AppColors.textSecondary;
    final border = selected ? AppColors.primary : AppColors.border;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.pillBorder,
        side: BorderSide(color: border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }

  bool _isMutedStatus(String status) {
    return status == 'CANCELED' ||
        status == 'REJECTED' ||
        status == 'EXPIRED' ||
        status == 'ENDED';
  }

  Widget _thumbnail(TransactionRecord item, String effectiveStatus) {
    final directThumb = item.object('listing')['thumbnailUrl'] as String?;
    final thumbUrl = (directThumb != null && directThumb.trim().isNotEmpty)
        ? directThumb
        : ListingThumbnailCache.getCached(item.listingId);
    final muted = _isMutedStatus(effectiveStatus);

    if (thumbUrl != null && thumbUrl.trim().isNotEmpty) {
      return ClipRRect(
        borderRadius: AppRadius.innerBorder,
        child: SizedBox(
          width: 56,
          height: 56,
          child: ListingPhoto(url: thumbUrl),
        ),
      );
    }

    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: muted ? AppColors.neutralBg : AppColors.primarySoft,
        borderRadius: AppRadius.innerBorder,
      ),
      child: Icon(
        _orders ? Icons.shopping_bag_outlined : Icons.receipt_long_outlined,
        size: 24,
        color: muted ? AppColors.textMuted : AppColors.primary,
      ),
    );
  }

  Widget _card(TransactionRecord item) {
    final effectiveStatus = _effectiveStatus(item);
    final effectiveStatusLabel = transactionStatusLabel(effectiveStatus);
    final price = item.number(_orders ? 'transactionPrice' : 'offeredPrice');
    final shippingFee = item.number('shippingFee');
    final total = item.number(_orders ? 'codAmount' : 'totalAmount') ?? price;
    final sellerPayout = item.number('sellerPayoutAmount');
    final method = item.text('paymentMethod');
    final isOnline = method == 'ONLINE';
    final role = item.text('roleInOrder');
    final isSeller = role == 'SELLER';
    final isPendingPayment = _orders && effectiveStatus == 'PENDING_PAYMENT';

    final String? paymentExpiresAt = item.text('paymentExpiresAt');
    final String? expiresAt = item.text('expiresAt');
    final buyerId = (item.object('buyer')['id'] as num?)?.toInt();
    final buyerReputation =
        !_orders && _received && buyerId != null
            ? _buyerReputations[buyerId]
            : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardBorder,
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openDetail(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Đầu thẻ: chỉ giữ mã đơn hàng (nếu là Đơn hàng) + trạng thái chính
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Row(
                  children: [
                    if (_orders) ...[
                      Text(
                        '#ĐH-${item.id}',
                        style: AppTheme.tabularStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: StatusBadge.fromStatus(
                        effectiveStatus,
                        label: effectiveStatusLabel,
                        fontSize: 11,
                      ),
                    ),
                    if (!_orders) const Spacer(),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.dividerSoft),

              // Thân thẻ: Ảnh/Icon + Tên SP + Phương thức + Giá/Ship/Tổng
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _thumbnail(item, effectiveStatus),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.listingTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusBadge(
                                label: paymentMethodShortLabel(method),
                                tone: isOnline
                                    ? StatusTone.info
                                    : StatusTone.neutral,
                                showDot: false,
                                fontSize: 10.5,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                              ),
                              if (_orders && item.codLabel.isNotEmpty)
                                Text(
                                  '· ${item.codLabel}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                )
                                else if (!_orders && item.buyerName.isNotEmpty)
                                  Text(
                                    '· ${item.buyerName}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                            ],
                          ),
                          if (buyerReputation != null) ...[
                            const SizedBox(height: 8),
                            BuyerReputationStrip(reputation: buyerReputation),
                          ],
                          const ReceiptDivider(
                            color: AppColors.border,
                            verticalPadding: 8,
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Expanded(
                                child: Text(
                                  _orders && isSeller
                                      ? (price != null
                                            ? 'Giá bán ${formatPrice(price)}'
                                            : '')
                                      : (price != null && shippingFee != null
                                            ? '${_orders ? 'SP' : 'Đề xuất'} ${formatPrice(price)} + Ship ${formatPrice(shippingFee)}'
                                            : price != null
                                            ? '${_orders ? 'Giá SP' : 'Đề xuất'} ${formatPrice(price)}'
                                            : ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.tabularStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              if (_orders && isSeller && sellerPayout != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  formatPrice(sellerPayout),
                                  style: AppTheme.tabularStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ] else if (total != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  formatPrice(total),
                                  style: AppTheme.tabularStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Chân thẻ: Gợi ý hành động / Hạn thanh toán / Thời gian
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceAlt,
                  border: Border(
                    top: BorderSide(color: AppColors.dividerSoft, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    if (isPendingPayment && !isSeller) ...[
                      const Icon(
                        Icons.timer_outlined,
                        size: 15,
                        color: AppColors.warningText,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          paymentExpiresAt != null
                              ? 'Hạn TT: ${formatTransactionDate(paymentExpiresAt)}'
                              : 'Chờ thanh toán VNPay',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabularStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.warningText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningBanner,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Thanh toán',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ] else if (isPendingPayment && isSeller) ...[
                      const Icon(
                        Icons.schedule_outlined,
                        size: 15,
                        color: AppColors.warningText,
                      ),
                      const SizedBox(width: 5),
                      const Expanded(
                        child: Text(
                          'Chờ người mua thanh toán',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.warningText,
                          ),
                        ),
                      ),
                      const Text(
                        'Chi tiết ›',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ] else if (_orders &&
                        isSeller &&
                        sellerPayout != null) ...[
                      Expanded(
                        child: Text(
                          'Thực nhận ${formatPrice(sellerPayout)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabularStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const Text(
                        'Đối soát ›',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ] else if (!_orders &&
                        effectiveStatus == 'PENDING' &&
                        expiresAt != null) ...[
                      Expanded(
                        child: Text(
                          'Hạn phản hồi: ${formatTransactionDate(expiresAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabularStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        _received ? 'Phản hồi ›' : 'Chi tiết ›',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: Text(
                          formatTransactionDate(item.text('createdAt')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabularStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      Text(
                        !_orders &&
                                item.status == 'ACCEPTED' &&
                                item.orderId != null
                            ? 'Xem đơn hàng ›'
                            : 'Chi tiết ›',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: RevoSectionCard(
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
                style: const TextStyle(
                  color: AppColors.dangerText,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _load(reset: _items.isEmpty),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: RevoSectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
          child: const Column(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 46,
                color: AppColors.textMuted,
              ),
              SizedBox(height: 12),
              Text(
                'Chưa có giao dịch phù hợp.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_hasNext) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: OutlinedButton(
            onPressed: () => _load(reset: false),
            child: const Text('Xem thêm'),
          ),
        ),
      );
    }

    return const SizedBox(height: 16);
  }

  Widget _content() {
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '$_total ${_orders ? 'đơn hàng' : 'yêu cầu mua'}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            );
          }

          if (index == _items.length + 1) {
            return _footer();
          }

          return _card(_items[index - 1]);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Giao dịch'),
        shape: const Border(),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : () => _load(reset: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _tierOneTabs(),
            _tierTwoChipStrip(),
            Expanded(child: _content()),
          ],
        ),
      ),
    );
  }
}
