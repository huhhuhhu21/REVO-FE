import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../admin/screens/admin_listing_detail_screen.dart';
import '../../admin/screens/admin_report_detail_screen.dart';
import '../../admin/services/admin_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../listing/screens/listing_detail_screen.dart';
import '../../report/screens/my_reports_screen.dart';
import '../../transaction/models/transaction_models.dart';
import '../../transaction/screens/transaction_detail_screen.dart';
import '../../transaction/services/transaction_service.dart';
import '../models/notification_models.dart';
import '../services/notification_service.dart';

class NotificationListScreen extends StatefulWidget {
  const NotificationListScreen({super.key});

  @override
  State<NotificationListScreen> createState() => _NotificationListScreenState();
}

class _NotificationListScreenState extends State<NotificationListScreen> {
  static const double _loadMoreThresholdPx = 250;

  final _service = NotificationService();
  final _transactionService = TransactionService();
  final _adminService = AdminService();
  final _scrollController = ScrollController();
  final List<AppNotification> _items = [];

  bool _unreadOnly = false;
  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _resolvingTarget = false;
  String? _error;
  String? _loadMoreError;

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
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter > _loadMoreThresholdPx) return;
    if (_hasNext && !_loading && !_loadingMore && _loadMoreError == null) {
      _load(reset: false);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      if (_loading) return;
      setState(() {
        _loading = true;
        _error = null;
        _loadMoreError = null;
        _items.clear();
        _page = 0;
        _total = 0;
        _hasNext = false;
      });
    } else {
      if (_loading || _loadingMore || !_hasNext) return;
      setState(() {
        _loadingMore = true;
        _loadMoreError = null;
      });
    }

    try {
      final nextPage = reset ? 0 : _page + 1;
      final result = await _service.getNotifications(
        page: nextPage,
        unreadOnly: _unreadOnly,
      );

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
        if (reset) {
          _error = ApiError.message(e);
        } else {
          _loadMoreError = ApiError.message(e);
        }
      });
    } finally {
      if (mounted) {
        setState(() {
          if (reset) {
            _loading = false;
          } else {
            _loadingMore = false;
          }
        });
      }
    }
  }

  Future<int?> _resolveOrderIdForReturn(
    int returnId, {
    required bool isAdmin,
  }) async {
    try {
      if (isAdmin) {
        for (int p = 0; p < 10; p++) {
          final result = await _adminService.getReturns(
            page: p,
            status: 'ALL',
          );
          for (final item in result.items) {
            if (item.id == returnId) {
              return item.number('orderId');
            }
          }
          if (!result.hasNext) break;
        }
        return null;
      }

      for (int p = 0; p < 5; p++) {
        final result = await _transactionService.getOrders(
          role: 'ALL',
          status: 'ALL',
          page: p,
          size: 20,
        );

        final candidates = result.items.where(
          (o) =>
              o.status == 'DELIVERED' ||
              o.status == 'COMPLETED' ||
              o.status == 'RETURNED',
        );

        final details = await Future.wait(
          candidates.map((order) async {
            try {
              return await _transactionService.getOrderDetail(order.id);
            } catch (_) {
              return null;
            }
          }),
        );

        for (final detail in details) {
          if (detail != null && detail.number('returnRequestId') == returnId) {
            return detail.id;
          }
        }

        if (!result.hasNext) break;
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  Future<void> _onTapNotification(int index) async {
    if (_resolvingTarget) return;
    final item = _items[index];

    if (!item.isRead) {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      setState(() {
        if (_unreadOnly) {
          _items.removeAt(index);
          if (_total > 0) _total -= 1;
        } else {
          _items[index] = item.copyWith(readAt: nowIso);
        }
      });

      try {
        final serverReadAt = await _service.markAsRead(item.id);
        if (mounted && !_unreadOnly && serverReadAt != null) {
          final currentIndex = _items.indexWhere((n) => n.id == item.id);
          if (currentIndex != -1) {
            setState(() {
              _items[currentIndex] = _items[currentIndex].copyWith(
                readAt: serverReadAt,
              );
            });
          }
        }
      } catch (_) {
        // Không chặn điều hướng nếu đánh dấu đã đọc gặp lỗi nhẹ.
      }
    }

    if (!mounted) return;

    final refId = item.refId;
    final refType = item.refType;
    if (refId == null || refType == null) return;

    final isAdmin = context.read<AuthProvider>().user?.isAdmin == true;

    Widget? target;
    switch (refType) {
      case 'ORDER':
        target = TransactionDetailScreen(id: refId, isOrder: true);
      case 'RETURN_REQUEST':
        setState(() {
          _resolvingTarget = true;
        });
        final orderId = await _resolveOrderIdForReturn(
          refId,
          isAdmin: isAdmin,
        );
        if (!mounted) return;
        setState(() {
          _resolvingTarget = false;
        });
        if (orderId != null) {
          target = TransactionDetailScreen(id: orderId, isOrder: true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Không tìm thấy đơn hàng liên quan đến yêu cầu trả hàng này.',
              ),
            ),
          );
        }
      case 'PURCHASE_REQUEST':
        if (!isAdmin) {
          target = TransactionDetailScreen(id: refId, isOrder: false);
        }
      case 'LISTING':
        target = isAdmin
            ? AdminListingDetailScreen(listingId: refId)
            : ListingDetailScreen(listingId: refId);
      case 'REPORT':
        target = isAdmin
            ? AdminReportDetailScreen(reportId: refId)
            : const MyReportsScreen();
    }

    if (target != null && mounted) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => target!));
    }
  }

  StatusTone _toneForType(String type) {
    final upper = type.toUpperCase();
    if (upper.contains('FAILED') ||
        upper.contains('CANCELED') ||
        upper.contains('REJECTED') ||
        upper.contains('HIDDEN') ||
        upper.contains('RESTRICTED') ||
        upper.contains('EXPIRED') ||
        upper.contains('REFUND_REQUIRED') ||
        upper.contains('REPORT_RECEIVED')) {
      return StatusTone.danger;
    }
    if (upper.contains('SETTLED') ||
        upper.contains('COMPLETED') ||
        upper.contains('DELIVERED') ||
        upper.contains('ACCEPTED') ||
        upper.contains('AGREED') ||
        upper.contains('APPROVED') ||
        upper.contains('UNHIDDEN') ||
        upper.contains('RELEASED') ||
        upper.contains('RESOLVED') ||
        upper.contains('SUCCEEDED') ||
        upper.contains('REFUNDED')) {
      return StatusTone.success;
    }
    if (upper.contains('INSTANT_BUY') ||
        upper.contains('PAYMENT') ||
        upper.contains('HANDOVER_RECORDED') ||
        upper.contains('PICKED_UP') ||
        upper.contains('TRANSIT') ||
        upper.contains('RETURNING')) {
      return StatusTone.info;
    }
    return StatusTone.warning;
  }

  Widget _filterChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(int index) {
    final item = _items[index];
    final unread = !item.isRead;
    final palette = AppColors.paletteFor(_toneForType(item.type));

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: unread ? const Color(0xFFF4FAF7) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: unread ? AppColors.successBorder : AppColors.border,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _onTapNotification(index),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: palette.background,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(item.icon, size: 20, color: palette.foreground),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.typeLabel,
                              style: TextStyle(
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                fontSize: 13.5,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (unread)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(left: 8, top: 5),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.content,
                        style: const TextStyle(
                          height: 1.4,
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        formatTransactionDate(item.createdAt),
                        style: AppTheme.tabularStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer() {
    if (_loading && _items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && _items.isEmpty) {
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
                onPressed: () => _load(reset: true),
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
          child: Column(
            children: [
              const Icon(
                Icons.notifications_none_outlined,
                size: 46,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                _unreadOnly
                    ? 'Bạn không có thông báo chưa đọc.'
                    : 'Chưa có thông báo nào.',
                style: const TextStyle(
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

    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Text(
              _loadMoreError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.dangerText,
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _load(reset: false),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    return const SizedBox(height: 20);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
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
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  bottom: BorderSide(color: AppColors.border, width: 1),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  _filterChip(
                    label: 'Tất cả',
                    selected: !_unreadOnly,
                    onTap: _loading || !_unreadOnly
                        ? null
                        : () {
                            setState(() {
                              _unreadOnly = false;
                            });
                            _load(reset: true);
                          },
                  ),
                  const SizedBox(width: 8),
                  _filterChip(
                    label: 'Chưa đọc',
                    selected: _unreadOnly,
                    onTap: _loading || _unreadOnly
                        ? null
                        : () {
                            setState(() {
                              _unreadOnly = true;
                            });
                            _load(reset: true);
                          },
                  ),
                  const Spacer(),
                  Text(
                    '$_total thông báo',
                    style: AppTheme.tabularStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (_resolvingTarget) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: _items.length + 1,
                  itemBuilder: (context, index) {
                    if (index == _items.length) {
                      return _footer();
                    }
                    return _tile(index);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
