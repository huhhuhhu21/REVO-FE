import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';
import 'admin_action_screen.dart';

class AdminListingDetailScreen extends StatefulWidget {
  final int listingId;

  const AdminListingDetailScreen({super.key, required this.listingId});

  @override
  State<AdminListingDetailScreen> createState() =>
      _AdminListingDetailScreenState();
}

class _AdminListingDetailScreenState extends State<AdminListingDetailScreen> {
  static const _primaryColor = Color(0xFF17664E);

  final _service = AdminService();

  AdminListingDetail? _detail;
  bool _loading = true;
  bool _changed = false;
  String? _error;
  int _imageIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.getAdminListingDetail(widget.listingId);
      if (!mounted) return;
      setState(() {
        _detail = result;
        _imageIndex = 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _detail = null;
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

  Future<void> _runModeration(AdminAction action) async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            AdminActionScreen(action: action, targetId: widget.listingId),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      _changed = true;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result)));
      await _load();
    }
  }

  Widget _heading(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _line(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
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

  Widget _gallery(AdminListingDetail detail) {
    if (detail.images.isEmpty) {
      return const SizedBox(height: 220, child: ListingPhoto(url: null));
    }

    return SizedBox(
      height: 280,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            key: ValueKey(detail.images.map((e) => e.url).join()),
            itemCount: detail.images.length,
            onPageChanged: (index) {
              setState(() {
                _imageIndex = index;
              });
            },
            itemBuilder: (_, index) {
              return ListingPhoto(
                url: detail.images[index].url,
                fit: BoxFit.contain,
              );
            },
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '${_imageIndex + 1}/${detail.images.length}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyCard(ModerationRecord record) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: record.isHide
                        ? const Color(0xFFFFE8E8)
                        : const Color(0xFFE9F2E9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    record.actionLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: record.isHide
                          ? const Color(0xFFB3261E)
                          : _primaryColor,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  'ADMIN #${record.adminId}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF66756B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(record.reason),
            const SizedBox(height: 6),
            Text(
              formatTransactionDate(record.createdAt),
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(AdminListingDetail detail) {
    final hiddenReason = adminHiddenReasonLabel(detail.hiddenReasonType);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _gallery(detail),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Bài đăng #${detail.id}',
                  style: const TextStyle(color: Color(0xFF66756B)),
                ),
                const SizedBox(height: 4),
                Text(
                  detail.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formatPrice(detail.listedPrice),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: _primaryColor,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(label: Text(detail.statusLabel)),
                    Chip(label: Text(detail.conditionLabel)),
                    if (detail.isAdminHidden)
                      const Chip(
                        label: Text(
                          'ADMIN đã ẩn',
                          style: TextStyle(color: Color(0xFFB3261E)),
                        ),
                        backgroundColor: Color(0xFFFFE8E8),
                      ),
                    if (detail.isDeleted)
                      const Chip(
                        label: Text('Đã xóa mềm'),
                        backgroundColor: Color(0xFFEEEEEE),
                      ),
                  ],
                ),
                _heading('Thông tin bài đăng'),
                Card(
                  color: Colors.white,
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _line('Danh mục', detail.category.name),
                        _line('Địa điểm', detail.location),
                        if (hiddenReason.isNotEmpty)
                          _line('Nguồn ẩn bài', hiddenReason),
                        _line(
                          'Ngày tạo',
                          formatTransactionDate(detail.createdAt),
                        ),
                        _line(
                          'Cập nhật',
                          formatTransactionDate(detail.updatedAt),
                        ),
                        if (detail.description != null &&
                            detail.description!.trim().isNotEmpty) ...[
                          const Divider(height: 20),
                          const Text(
                            'Mô tả sản phẩm',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            detail.description!,
                            style: const TextStyle(height: 1.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _heading('Người bán'),
                Card(
                  color: Colors.white,
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _line('ID người bán', '#${detail.seller.id}'),
                        _line('Họ tên', detail.seller.fullName),
                        _line('Trạng thái tài khoản', detail.seller.status),
                      ],
                    ),
                  ),
                ),
                _heading('Lịch sử kiểm duyệt'),
                if (detail.moderationHistory.isEmpty)
                  const Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Bài đăng chưa có lịch sử ẩn / bỏ ẩn.',
                        style: TextStyle(color: Color(0xFF66756B)),
                      ),
                    ),
                  )
                else
                  for (final record in detail.moderationHistory)
                    _historyCard(record),
                const SizedBox(height: 20),
                if (detail.canHide)
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB3261E),
                      ),
                      onPressed: () => _runModeration(AdminAction.hideListing),
                      icon: const Icon(Icons.visibility_off_outlined),
                      label: const Text('Ẩn bài đăng'),
                    ),
                  ),
                if (detail.canUnhide)
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: () =>
                          _runModeration(AdminAction.unhideListing),
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('Bỏ ẩn bài đăng'),
                    ),
                  ),
                if (!detail.canHide && !detail.canUnhide && detail.isDeleted)
                  const Text(
                    'Bài đăng đã xóa mềm nên không thể thực hiện ẩn hoặc bỏ ẩn.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF66756B)),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.pop(context, _changed);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Kiểm duyệt bài #${widget.listingId}'),
          leading: IconButton(
            onPressed: () => Navigator.pop(context, _changed),
            icon: const Icon(Icons.arrow_back),
          ),
          actions: [
            IconButton(
              tooltip: 'Làm mới',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : detail == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error ?? 'Không tìm thấy bài đăng.',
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
              : _content(detail),
        ),
      ),
    );
  }
}
