import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../../report/models/report_models.dart';
import '../../report/services/report_service.dart';
import '../../transaction/models/transaction_models.dart';
import '../screens/admin_report_detail_screen.dart';

class AdminReportView extends StatefulWidget {
  const AdminReportView({super.key});

  @override
  State<AdminReportView> createState() => AdminReportViewState();
}

class AdminReportViewState extends State<AdminReportView> {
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
    reload();
  }

  Future<void> reload() => _load(reset: true);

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
      final result = await _service.getAdminReports(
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

  Future<void> _openDetail(UserReportRecord report) async {
    final message = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => AdminReportDetailScreen(reportId: report.id),
      ),
    );

    if (!mounted) return;

    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
    await reload();
  }

  Widget _chip({
    required String label,
    required bool selected,
    bool soft = false,
    required VoidCallback? onTap,
  }) {
    final bg = selected
        ? (soft ? AppColors.primarySoft : AppColors.primary)
        : AppColors.surface;
    final fg = selected
        ? (soft ? AppColors.primary : Colors.white)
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              bottom: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                for (int i = 0; i < types.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  _chip(
                    label: reportTypeLabel(types[i]),
                    selected: _type == types[i],
                    soft: true,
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
                  if (i > 0) const SizedBox(width: 6),
                  _chip(
                    label: reportStatusLabel(statuses[i]),
                    selected: _status == statuses[i],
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
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            '$_total phản ánh',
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

  Widget _reportCard(UserReportRecord report) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        onTap: () => _openDetail(report),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Phản ánh #${report.id}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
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
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  label: report.typeLabel,
                  tone: report.isOrderComplaint
                      ? StatusTone.info
                      : StatusTone.neutral,
                  showDot: false,
                  fontSize: 11,
                ),
                if (report.orderId != null)
                  Text(
                    '· Đơn #${report.orderId}',
                    style: AppTheme.tabularStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              'Người gửi: #${report.reporterId}'
              '${report.reportedUserId != null ? ' · Bị phản ánh: #${report.reportedUserId}' : ''}',
              style: AppTheme.tabularStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            if (report.content != null && report.content!.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                report.content!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
              ),
            ],
            if (report.evidenceVideoUrl != null &&
                report.evidenceVideoUrl!.isNotEmpty) ...[
              const SizedBox(height: 8),
              VideoPreviewCard(
                videoUrl: report.evidenceVideoUrl!,
                label: 'Xem video bằng chứng',
                compact: true,
              ),
            ],
            if (report.isResolved && report.resolutionAction != null) ...[
              const SizedBox(height: 7),
              Text(
                'Kết quả: ${report.resolutionActionLabel}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatTransactionDate(report.createdAt),
                    style: AppTheme.tabularStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                Text(
                  report.isPending ? 'Xem & xử lý ›' : 'Xem chi tiết ›',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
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
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Column(
          children: [
            Icon(Icons.flag_outlined, size: 44, color: AppColors.textMuted),
            SizedBox(height: 10),
            Text(
              'Không có báo cáo hoặc khiếu nại phù hợp.',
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

    return const SizedBox(height: 20);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: reload,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _filters()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _reportCard(_items[index]),
                childCount: _items.length,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            sliver: SliverToBoxAdapter(child: _footer()),
          ),
        ],
      ),
    );
  }
}
