import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/video_media_widgets.dart';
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
      final notFound =
          ApiError.code(e) == 'LISTING_NOT_FOUND' ||
          ApiError.statusCode(e) == 404;
      setState(() {
        _detail = null;
        _error = notFound ? 'Bài đăng không tồn tại.' : ApiError.message(e);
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

  Widget _line(String label, String? value, {bool tabular = false}) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: tabular
                  ? AppTheme.tabularStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    )
                  : const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gallery(AdminListingDetail detail) {
    final total = detail.images.length;
    return Container(
      height: 256,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: total == 0
          ? const ListingPhoto(url: null)
          : Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  key: ValueKey(detail.images.map((e) => e.url).join()),
                  itemCount: total,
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
                  right: 14,
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary.withValues(alpha: 0.72),
                      borderRadius: AppRadius.pillBorder,
                    ),
                    child: Text(
                      '${_imageIndex + 1}/$total',
                      style: AppTheme.tabularStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _historyCard(ModerationRecord record) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: AppRadius.innerBorder,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusBadge(
                  label: record.actionLabel,
                  tone: record.isHide ? StatusTone.danger : StatusTone.success,
                  showDot: false,
                ),
                const Spacer(),
                Text(
                  'ADMIN #${record.adminId}',
                  style: AppTheme.tabularStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              record.reason,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              formatTransactionDate(record.createdAt),
              style: AppTheme.tabularStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RevoSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StatusBadge.fromStatus(
                            detail.status,
                            label: detail.statusLabel,
                          ),
                          StatusBadge(
                            label: detail.conditionLabel,
                            tone: StatusTone.neutral,
                            showDot: false,
                          ),
                          if (detail.isAdminHidden)
                            StatusBadge.fromStatus(
                              'ADMIN_HIDDEN',
                              label: 'ADMIN đã ẩn',
                              showDot: false,
                            ),
                          if (detail.isDeleted)
                            const StatusBadge(
                              label: 'Đã xóa mềm',
                              tone: StatusTone.neutral,
                              showDot: false,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Bài đăng #${detail.id}',
                        style: AppTheme.tabularStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        detail.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        formatPrice(detail.listedPrice),
                        style: AppTheme.tabularStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      if (detail.videoUrl != null &&
                          detail.videoUrl!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        VideoPreviewCard(
                          videoUrl: detail.videoUrl!,
                          label: 'Video sản phẩm',
                          subtitle: 'Bấm để phát video đính kèm',
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                RevoSectionCard(
                  title: 'Thông số chi tiết (8 trường)',
                  icon: Icons.fact_check_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _line(
                        'Mức độ tình trạng',
                        conditionGradeLongLabel(detail.conditionGrade),
                      ),
                      _line(
                        'Thương hiệu',
                        (detail.brand != null && detail.brand!.trim().isNotEmpty)
                            ? detail.brand
                            : 'Không có',
                      ),
                      _line(
                        'Bảo hành',
                        warrantyTypeLabel(detail.warrantyType),
                      ),
                      if (detail.warrantyUntil != null &&
                          detail.warrantyUntil!.trim().isNotEmpty)
                        _line(
                          'Hạn bảo hành',
                          formatIsoDateOnly(detail.warrantyUntil),
                          tabular: true,
                        ),
                      _line(
                        'Phụ kiện đi kèm',
                        (detail.includedAccessories != null &&
                                detail.includedAccessories!.trim().isNotEmpty)
                            ? detail.includedAccessories
                            : 'Không có',
                      ),
                      _line(
                        'Có lỗi / khuyết điểm',
                        detail.hasDefects ? 'Có' : 'Không',
                      ),
                      if (detail.hasDefects &&
                          detail.knownDefects != null &&
                          detail.knownDefects!.trim().isNotEmpty)
                        _line('Mô tả lỗi', detail.knownDefects),
                      _line(
                        'Cho phép trả giá',
                        detail.allowNegotiation
                            ? 'Cho phép trả giá'
                            : 'Giá cố định',
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                RevoSectionCard(
                  title: 'Thông tin bài đăng',
                  icon: Icons.inventory_2_outlined,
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
                        tabular: true,
                      ),
                      _line(
                        'Cập nhật',
                        formatTransactionDate(detail.updatedAt),
                        tabular: true,
                      ),
                      if (detail.description != null &&
                          detail.description!.trim().isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(height: 1),
                        ),
                        const Text(
                          'Mô tả sản phẩm',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          detail.description!,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textPrimary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                RevoSectionCard(
                  title: 'Người bán',
                  icon: Icons.person_outline,
                  trailing: StatusBadge.fromStatus(detail.seller.status),
                  child: Column(
                    children: [
                      _line(
                        'ID người bán',
                        '#${detail.seller.id}',
                        tabular: true,
                      ),
                      _line('Họ tên', detail.seller.fullName),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                RevoSectionCard(
                  title: 'Lịch sử kiểm duyệt',
                  icon: Icons.history_outlined,
                  child: detail.moderationHistory.isEmpty
                      ? const Text(
                          'Bài đăng chưa có lịch sử ẩn / bỏ ẩn.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final record in detail.moderationHistory)
                              _historyCard(record),
                          ],
                        ),
                ),

                if (!detail.canHide && !detail.canUnhide && detail.isDeleted) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.neutralBg,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.neutralBorder),
                    ),
                    child: const Text(
                      'Bài đăng đã xóa mềm nên không thể thực hiện ẩn hoặc bỏ ẩn.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.neutralText,
                      ),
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

  Widget? _buildBottomBar(AdminListingDetail? detail) {
    if (detail == null || _loading) return null;
    if (!detail.canHide && !detail.canUnhide) return null;

    return StickyBottomBar(
      primary: detail.canHide
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.dangerText,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _runModeration(AdminAction.hideListing),
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: const Text('Ẩn bài đăng'),
            )
          : FilledButton.icon(
              onPressed: () => _runModeration(AdminAction.unhideListing),
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('Bỏ ẩn bài đăng'),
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
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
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
        bottomNavigationBar: _buildBottomBar(detail),
      ),
    );
  }
}
