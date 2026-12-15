import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../admin/screens/admin_listing_detail_screen.dart';
import '../../admin/screens/admin_report_detail_screen.dart';
import '../../auth/providers/auth_provider.dart';
import '../../listing/screens/listing_detail_screen.dart';
import '../../report/screens/my_reports_screen.dart';
import '../../transaction/models/transaction_models.dart';
import '../../transaction/screens/transaction_detail_screen.dart';
import '../models/notification_models.dart';
import '../services/notification_service.dart';

class NotificationListScreen extends StatefulWidget {
  const NotificationListScreen({super.key});

  @override
  State<NotificationListScreen> createState() => _NotificationListScreenState();
}

class _NotificationListScreenState extends State<NotificationListScreen> {
  static const _primaryColor = Color(0xFF17664E);
  static const double _loadMoreThresholdPx = 250;

  final _service = NotificationService();
  final _scrollController = ScrollController();
  final List<AppNotification> _items = [];

  bool _unreadOnly = false;
  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  bool _loadingMore = false;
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

  Future<void> _onTapNotification(int index) async {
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

  Widget _tile(int index) {
    final item = _items[index];
    final unread = !item.isRead;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: unread ? const Color(0xFFEEF6F2) : Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onTapNotification(index),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: unread
                    ? _primaryColor
                    : const Color(0xFFE9F2E9),
                foregroundColor: unread ? Colors.white : _primaryColor,
                child: Icon(item.icon, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.typeLabel,
                            style: TextStyle(
                              fontWeight: unread
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              fontSize: 14,
                              color: unread ? _primaryColor : null,
                            ),
                          ),
                        ),
                        if (unread)
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: const BoxDecoration(
                              color: _primaryColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.content,
                      style: const TextStyle(height: 1.4, fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatTransactionDate(item.createdAt),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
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
    if (_loading && _items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && _items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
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

    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          children: [
            const Icon(
              Icons.notifications_none_outlined,
              size: 56,
              color: Colors.grey,
            ),
            const SizedBox(height: 12),
            Text(
              _unreadOnly
                  ? 'Bạn không có thông báo chưa đọc.'
                  : 'Chưa có thông báo nào.',
            ),
          ],
        ),
      );
    }

    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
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
              style: const TextStyle(fontSize: 13, color: Color(0xFFB3261E)),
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

    return const SizedBox(height: 24);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Tất cả')),
                      ButtonSegment(value: true, label: Text('Chưa đọc')),
                    ],
                    selected: {_unreadOnly},
                    showSelectedIcon: false,
                    onSelectionChanged: _loading
                        ? null
                        : (values) {
                            setState(() {
                              _unreadOnly = values.first;
                            });
                            _load(reset: true);
                          },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$_total thông báo',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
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
