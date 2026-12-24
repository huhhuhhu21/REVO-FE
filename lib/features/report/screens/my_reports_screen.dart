import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../../listing/widgets/listing_card.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/report_models.dart';
import '../services/report_service.dart';

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final _service = ReportService();
  final List<UserReportRecord> _items = [];

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _error;

  String _type = 'ALL';
  String _status = 'ALL';

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_loading) return;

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
      final result = await _service.getMyReports(
        page: nextPage,
        type: _type,
        status: _status,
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
                    onPressed: () => Navigator.pop(dialogContext),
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

  Widget _line(String label, String? value, {bool tabular = false}) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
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
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    )
                  : const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required bool isType,
    required VoidCallback? onTap,
  }) {
    final bg = selected
        ? (isType ? AppColors.primarySoft : AppColors.primary)
        : AppColors.surface;
    final fg = selected
        ? (isType ? AppColors.primary : Colors.white)
        : AppColors.textSecondary;
    final border = selected ? AppColors.primary : AppColors.border;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.pillBorder,
        side: BorderSide(color: border),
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

  Widget _filters() {
    const types = ['ALL', 'USER_REPORT', 'ORDER_COMPLAINT'];
    const statuses = ['ALL', 'PENDING', 'RESOLVED'];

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
            for (int i = 0; i < types.length; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              _chip(
                label: reportTypeLabel(types[i]),
                selected: _type == types[i],
                isType: true,
                onTap: _loading
                    ? null
                    : () {
                        if (_type == types[i]) return;
                        setState(() {
                          _type = types[i];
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
              _chip(
                label: reportStatusLabel(statuses[i]),
                selected: _status == statuses[i],
                isType: false,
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

  Widget _card(UserReportRecord report) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Phản ánh #${report.id}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                StatusBadge(
                  label: report.statusLabel,
                  tone: report.isPending
                      ? StatusTone.warning
                      : StatusTone.success,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                label: report.typeLabel,
                tone: report.type == 'ORDER_COMPLAINT'
                    ? StatusTone.info
                    : StatusTone.neutral,
                showDot: false,
                fontSize: 11,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            if (report.orderId != null)
              _line('Đơn hàng liên quan', '#${report.orderId}', tabular: true),
            if (report.reportedUserId != null)
              _line(
                'Người dùng bị phản ánh',
                'ID #${report.reportedUserId}',
                tabular: true,
              ),
            _line(
              'Ngày gửi',
              formatTransactionDate(report.createdAt),
              tabular: true,
            ),
            if (report.content != null && report.content!.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Nội dung:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                report.content!,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textPrimary,
                  height: 1.45,
                ),
              ),
            ],
            if (report.evidenceImages.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final url in report.evidenceImages)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _viewEvidence(url),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: ListingPhoto(url: url),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (report.evidenceVideoUrl != null &&
                report.evidenceVideoUrl!.isNotEmpty) ...[
              const SizedBox(height: 10),
              VideoPreviewCard(
                videoUrl: report.evidenceVideoUrl!,
                label: 'Video bằng chứng',
                subtitle: 'Bấm để xem video đã đính kèm',
              ),
            ],
            if (report.isResolved) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: AppRadius.innerBorder,
                  border: Border.all(color: AppColors.successBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Kết quả xử lý từ ADMIN',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _line('Quyết định', report.resolutionActionLabel),
                    if (report.resolutionReason != null &&
                        report.resolutionReason!.isNotEmpty)
                      _line('Ghi chú xử lý', report.resolutionReason),
                    _line(
                      'Thời điểm xử lý',
                      formatTransactionDate(report.resolvedAt),
                      tabular: true,
                    ),
                  ],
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
              onPressed: () => _load(reset: _items.isEmpty),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return const RevoSectionCard(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 34),
        child: Column(
          children: [
            Icon(Icons.flag_outlined, size: 46, color: AppColors.textMuted),
            SizedBox(height: 12),
            Text(
              'Bạn chưa có báo cáo hoặc khiếu nại nào.',
              textAlign: TextAlign.center,
              style: TextStyle(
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

    return const SizedBox(height: 16);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Báo cáo & khiếu nại của tôi'),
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
            _filters(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: _items.length + 2,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          '$_total phản ánh',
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}
