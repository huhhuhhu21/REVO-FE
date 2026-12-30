import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../../shared/widgets/status_filter_bottom_sheet.dart';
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
  final Map<int, TransactionRecord> _orderReturns = {};
  final Map<int, UserReputation?> _buyerReputations = {};

  bool _orders = false;
  bool _received = false;

  String _role = 'ALL';
  String _status = 'PENDING';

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

  static const Set<String> _detailedOrderSubStatuses = {
    'PENDING_PAYMENT',
    'PENDING_PICKUP',
    'IN_TRANSIT',
    'DELIVERED',
    'CANCEL_PENDING',
  };

  static const List<StatusFilterOption> _requestStatusOptions = [
    StatusFilterOption(
      value: 'ALL',
      label: 'Tất cả trạng thái',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'PENDING',
      label: 'Chờ phản hồi',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'ACCEPTED',
      label: 'Đã chấp nhận',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'REJECTED',
      label: 'Đã từ chối',
      tone: StatusTone.danger,
    ),
    StatusFilterOption(
      value: 'EXPIRED',
      label: 'Hết hạn',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'ENDED',
      label: 'Đã kết thúc',
      tone: StatusTone.neutral,
    ),
  ];

  static const List<StatusFilterOption> _orderStatusOptions = [
    StatusFilterOption(
      value: 'ALL',
      label: 'Tất cả trạng thái',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'PROCESSING',
      label: 'Đang xử lý (tất cả)',
      tone: StatusTone.info,
      subtitle: 'Gồm chờ thanh toán, chờ lấy, đang giao, đã giao',
    ),
    StatusFilterOption(
      value: 'PENDING_PAYMENT',
      label: 'Chờ thanh toán',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'PENDING_PICKUP',
      label: 'Chờ lấy hàng',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'IN_TRANSIT',
      label: 'Đang giao hàng',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'DELIVERED',
      label: 'Đã giao hàng',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'CANCEL_PENDING',
      label: 'Chờ chuyển hoàn',
      tone: StatusTone.warning,
      subtitle: 'Hủy khi đang giao, chờ trả hàng về người bán',
    ),
    StatusFilterOption(
      value: 'COMPLETED',
      label: 'Hoàn thành',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'CANCELED',
      label: 'Đã hủy',
      tone: StatusTone.danger,
    ),
    StatusFilterOption(
      value: 'RETURNED',
      label: 'Đã trả hàng',
      tone: StatusTone.warning,
    ),
  ];

  bool get _isClientOrderSubFilter =>
      _orders && _detailedOrderSubStatuses.contains(_status);

  String get _backendOrderStatus =>
      _isClientOrderSubFilter ? 'PROCESSING' : _status;

  List<TransactionRecord> get _visibleItems {
    if (!_isClientOrderSubFilter) return _items;
    return _items.where((item) => _effectiveStatus(item) == _status).toList();
  }

  StatusFilterOption _selectedStatusOption() {
    final options = _orders ? _orderStatusOptions : _requestStatusOptions;
    for (final opt in options) {
      if (opt.value == _status) return opt;
    }
    return options.first;
  }

  Future<void> _openStatusFilterSheet() async {
    if (_loading) return;
    final options = _orders ? _orderStatusOptions : _requestStatusOptions;
    final chosen = await StatusFilterBottomSheet.show(
      context,
      title: _orders ? 'Lọc trạng thái đơn hàng' : 'Lọc trạng thái yêu cầu mua',
      options: options,
      selectedValue: _status,
    );
    if (chosen == null || chosen == _status || !mounted) return;
    setState(() {
      _status = chosen;
    });
    _load(reset: true);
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
        _orderReturns.clear();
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
              status: _backendOrderStatus,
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

      _prefetchThumbnails(result.items, seq, forceRefresh: reset);

      if (isOrdersTab) {
        _prefetchOrderReturns(result.items, seq);
      } else {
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
    int seq, {
    bool forceRefresh = false,
  }) async {
    final ids = items
        .where((item) {
          final direct = item.object('listing')['thumbnailUrl'] as String?;
          return (direct == null || direct.trim().isEmpty) &&
              item.listingId != null;
        })
        .map((item) => item.listingId!)
        .toSet();

    if (ids.isEmpty) return;

    final updated = await ListingThumbnailCache.prefetchAll(
      ids,
      forceRefresh: forceRefresh,
    );
    if (updated && mounted && seq == _loadSeq) {
      setState(() {});
    }
  }

  Future<void> _handleThumbnailError(int? listingId, String failedUrl) async {
    if (listingId == null) return;
    final refreshed = await ListingThumbnailCache.refreshAfterImageError(
      listingId,
      failedUrl,
    );
    if (refreshed && mounted) {
      setState(() {});
    }
  }

  Future<void> _prefetchOrderReturns(
    List<TransactionRecord> items,
    int seq,
  ) async {
    final orderIds = items
        .where(
          (item) =>
              item.number('returnRequestId') != null &&
              (item.text('returnStatus') == null ||
                  item.text('returnStatus')!.trim().isEmpty) &&
              !_orderReturns.containsKey(item.id),
        )
        .map((item) => item.id)
        .toSet()
        .toList();

    if (orderIds.isEmpty) return;

    final fetched = await Future.wait(
      orderIds.map((orderId) async {
        try {
          final ret = await _service.getReturnRequest(orderId);
          return ret == null ? null : MapEntry(orderId, ret);
        } catch (_) {
          return null;
        }
      }),
    );

    if (!mounted || seq != _loadSeq) return;

    final updates = <int, TransactionRecord>{};
    for (final entry in fetched) {
      if (entry != null) {
        updates[entry.key] = entry.value;
      }
    }

    if (updates.isNotEmpty) {
      setState(() {
        _orderReturns.addAll(updates);
      });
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
    // C03 V1.2 đã nhúng trực tiếp buyerReputation; chỉ fallback gọi A14 nếu item thiếu trường này.
    final buyerIds = items
        .where((item) => item.object('buyerReputation').isEmpty)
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

  bool _hasCancellationPending(TransactionRecord? record) {
    if (record == null) return false;
    return record.flag('hasCancellationPending') ||
        record.object('cancellation')['returnShippingPending'] == true;
  }

  String _effectiveStatus(TransactionRecord item) {
    if (_orders) {
      if (_hasCancellationPending(item)) {
        return 'CANCEL_PENDING';
      }
      return item.status;
    }

    if (item.status == 'ACCEPTED') {
      final linked = item.orderId != null ? _linkedOrders[item.orderId!] : null;
      if (_hasCancellationPending(linked)) {
        return 'CANCEL_PENDING';
      }
      final orderStatus = linked?.status ?? item.text('orderStatus');
      if (orderStatus != null && orderStatus.isNotEmpty) {
        return orderStatus;
      }
      if (item.text('cancelCode') == 'PAYMENT_EXPIRED') {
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
                      _status = 'PENDING';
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

  // Tầng 2 (Phương án 1): Thanh 1 hàng gồm Segmented chọn Vai trò bên trái
  // và nút Dropdown mở StatusFilterBottomSheet bên phải.
  Widget _tierTwoChipStrip() {
    final roleOptions = _orders
        ? const [
            ('ALL', 'Tất cả'),
            ('BUYER', 'Mua'),
            ('SELLER', 'Bán'),
          ]
        : const [('RECEIVED', 'Đã nhận'), ('SENT', 'Đã gửi')];

    final activeRole = _orders ? _role : (_received ? 'RECEIVED' : 'SENT');
    final selectedStatus = _selectedStatusOption();
    final hasStatusFilter = _status != 'ALL';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in roleOptions)
                  _roleSegmentButton(
                    label: option.$2,
                    selected: activeRole == option.$1,
                    onTap: _loading
                        ? null
                        : () {
                            final key = option.$1;
                            if (activeRole == key) return;
                            setState(() {
                              if (_orders) {
                                _role = key;
                                _status = 'ALL';
                              } else {
                                _received = key == 'RECEIVED';
                                _status = 'PENDING';
                              }
                            });
                            _load(reset: true);
                          },
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StatusFilterDropdownButton(
              label: hasStatusFilter
                  ? selectedStatus.label
                  : 'Trạng thái: Tất cả',
              active: hasStatusFilter,
              dotTone: hasStatusFilter ? selectedStatus.tone : null,
              onTap: _loading ? null : _openStatusFilterSheet,
            ),
          ),
        ],
      ),
    );
  }

  Widget _roleSegmentButton({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: selected ? AppColors.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                )
              : null,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.primary : AppColors.textSecondary,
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
          child: ListingPhoto(
            url: thumbUrl,
            onImageError: () => _handleThumbnailError(item.listingId, thumbUrl),
          ),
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
    final estimatedFee = item.number('estimatedPlatformFeeAmount');
    final estimatedPayout = item.number('estimatedSellerPayoutAmount');
    final method = item.text('paymentMethod');
    final isOnline = method == 'ONLINE';
    final role = item.text('roleInOrder');
    final isSeller = role == 'SELLER';
    final isPendingPayment = _orders && effectiveStatus == 'PENDING_PAYMENT';

    final String? paymentExpiresAt = item.text('paymentExpiresAt');
    final String? expiresAt = item.text('expiresAt');
    final linkedOrder = (!_orders && item.orderId != null)
        ? _linkedOrders[item.orderId!]
        : null;
    final returnOrderSource = _orders ? item : linkedOrder;
    final returnRequestRecord = returnOrderSource != null
        ? _orderReturns[returnOrderSource.id]
        : null;
    final String? returnStatus =
        returnOrderSource?.text('returnStatus') ??
        (returnOrderSource?.object('returnRequest')['status'] as String?) ??
        returnRequestRecord?.status;
    final bool isActiveReturn =
        const {
          'PENDING_SELLER_RESPONSE',
          'PENDING',
          'AWAITING_HANDOVER',
          'RETURNING',
        }.contains(returnStatus) &&
        effectiveStatus != 'RETURNED' &&
        effectiveStatus != 'CANCELED';
    final hasReturnRequest =
        (returnOrderSource?.number('returnRequestId') != null ||
            (returnStatus != null && returnStatus.trim().isNotEmpty)) &&
        effectiveStatus != 'RETURNED';
    final StatusTone returnTone = returnStatus != null &&
            returnStatus.trim().isNotEmpty
        ? AppColors.toneForStatus(returnStatus)
        : StatusTone.warning;
    final String returnBannerText = switch (returnStatus) {
      'PENDING_SELLER_RESPONSE' =>
        isSeller
            ? 'Yêu cầu trả hàng · Chờ bạn phản hồi (24h)'
            : 'Yêu cầu trả hàng · Chờ người bán phản hồi',
      final s? when s.trim().isNotEmpty =>
        'Trả hàng · ${returnStatusLabel(s)}',
      _ => 'Đơn hàng đang có yêu cầu trả hàng',
    };
    final buyerId = (item.object('buyer')['id'] as num?)?.toInt();
    UserReputation? buyerReputation;
    if (!_orders && _received) {
      final embeddedBuyerRep = item.object('buyerReputation');
      if (embeddedBuyerRep.isNotEmpty) {
        final buyerRep = BuyerReputation.fromJson(embeddedBuyerRep);
        buyerReputation = UserReputation(
          totalCompletedOrders: buyerRep.completedPurchasesCount,
          seller: const SellerReputation(
            completedSalesCount: 0,
            returnedSalesCount: 0,
            sellerFaultCanceledCount: 0,
            fulfillmentRate: null,
          ),
          buyer: buyerRep,
        );
      } else if (buyerId != null) {
        buyerReputation = _buyerReputations[buyerId];
      }
    }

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
              // Đầu thẻ: trạng thái đơn & nhãn yêu cầu trả hàng (nếu có)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isActiveReturn) ...[
                      StatusBadge.fromStatus(
                        returnStatus!,
                        label: returnStatusLabel(returnStatus),
                        fontSize: 11,
                      ),
                      if (returnStatus == 'PENDING_SELLER_RESPONSE' && isSeller)
                        const StatusBadge(
                          label: 'Cần phản hồi (24h)',
                          tone: StatusTone.warning,
                          icon: Icons.schedule_outlined,
                          showDot: false,
                          fontSize: 10.5,
                        ),
                    ] else ...[
                      StatusBadge.fromStatus(
                        effectiveStatus,
                        label: effectiveStatusLabel,
                        fontSize: 11,
                      ),
                      if (hasReturnRequest)
                        StatusBadge(
                          label: 'Có yêu cầu trả hàng',
                          tone: returnTone,
                          icon: Icons.assignment_return_outlined,
                          showDot: false,
                          fontSize: 10.5,
                        ),
                    ],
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
                          if (hasReturnRequest) ...[
                            const SizedBox(height: 8),
                            Builder(
                              builder: (_) {
                                final palette = AppColors.paletteFor(
                                  returnTone,
                                );
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.background,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: palette.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.assignment_return_outlined,
                                        size: 14,
                                        color: palette.foreground,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          returnBannerText,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: palette.foreground,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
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
                                      : (!_orders &&
                                                _received &&
                                                estimatedFee != null
                                            ? 'Phí sàn ~${formatPrice(estimatedFee)}'
                                            : (price != null &&
                                                      shippingFee != null
                                                  ? '${_orders ? 'SP' : 'Đề xuất'} ${formatPrice(price)} + Ship ${formatPrice(shippingFee)}'
                                                  : price != null
                                                  ? '${_orders ? 'Giá SP' : 'Đề xuất'} ${formatPrice(price)}'
                                                  : '')),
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
                              ] else if (!_orders &&
                                  _received &&
                                  estimatedPayout != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  'Nhận ~${formatPrice(estimatedPayout)}',
                                  style: AppTheme.tabularStyle(
                                    fontSize: 14.5,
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

    final visibleItems = _visibleItems;

    if (visibleItems.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: RevoSectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
          child: Column(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 46,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                _status == 'ALL'
                    ? 'Chưa có giao dịch phù hợp.'
                    : 'Không có ${_orders ? 'đơn hàng' : 'yêu cầu mua'} ở trạng thái "${_selectedStatusOption().label}".',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              if (_status != 'ALL') ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _status = 'ALL';
                    });
                    _load(reset: true);
                  },
                  child: const Text('Xem tất cả'),
                ),
              ],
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
    final visibleItems = _visibleItems;
    final displayCount = _isClientOrderSubFilter ? visibleItems.length : _total;

    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: visibleItems.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$displayCount ${_orders ? 'đơn hàng' : 'yêu cầu mua'}',
                      style: AppTheme.tabularStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (_status != 'ALL')
                    InkWell(
                      onTap: _loading
                          ? null
                          : () {
                              setState(() {
                                _status = 'ALL';
                              });
                              _load(reset: true);
                            },
                      borderRadius: BorderRadius.circular(6),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          'Xóa lọc trạng thái',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          }

          if (index == visibleItems.length + 1) {
            return _footer();
          }

          return _card(visibleItems[index - 1]);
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
