import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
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
  static const _primaryColor = Color(0xFF17664E);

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

  Widget _filters() {
    const types = ['ALL', 'USER_REPORT', 'ORDER_COMPLAINT'];
    const statuses = ['ALL', 'PENDING', 'RESOLVED'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('admin-report-type-$_type'),
          initialValue: _type,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Loại phản ánh'),
          items: [
            for (final value in types)
              DropdownMenuItem(
                value: value,
                child: Text(reportTypeLabel(value)),
              ),
          ],
          onChanged: _loading
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _type = value;
                  });
                  _load(reset: true);
                },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final value in statuses)
              ChoiceChip(
                label: Text(reportStatusLabel(value)),
                selected: _status == value,
                onSelected: _loading
                    ? null
                    : (_) {
                        setState(() {
                          _status = value;
                        });
                        _load(reset: true);
                      },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '$_total phản ánh',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _reportCard(UserReportRecord report) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(report),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Phản ánh #${report.id}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Chip(
                    label: Text(
                      report.statusLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: report.isPending
                            ? const Color(0xFF946200)
                            : _primaryColor,
                      ),
                    ),
                    backgroundColor: report.isPending
                        ? const Color(0xFFFFF3E0)
                        : const Color(0xFFE9F2E9),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    report.typeLabel,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _primaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (report.orderId != null)
                    Text(
                      '· Đơn #${report.orderId}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF66756B),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Người gửi: #${report.reporterId}'
                '${report.reportedUserId != null ? ' · Bị phản ánh: #${report.reportedUserId}' : ''}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF66756B)),
              ),
              if (report.content != null && report.content!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  report.content!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (report.isResolved && report.resolutionAction != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Kết quả: ${report.resolutionActionLabel}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _primaryColor,
                  ),
                ),
              ],
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatTransactionDate(report.createdAt),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  Text(
                    report.isPending ? 'Xem & xử lý' : 'Xem chi tiết',
                    style: const TextStyle(
                      color: _primaryColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: _primaryColor),
                ],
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
      return Column(
        children: [
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _load(reset: _items.isEmpty),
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
            Icon(Icons.flag_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Không có báo cáo hoặc khiếu nại phù hợp.'),
          ],
        ),
      );
    }

    if (_hasNext) {
      return OutlinedButton(
        onPressed: () => _load(reset: false),
        child: const Text('Xem thêm'),
      );
    }

    return const SizedBox(height: 24);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: reload,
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
                (context, index) => _reportCard(_items[index]),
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
}
