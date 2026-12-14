import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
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

  Widget _line(String label, String? value) {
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
              style: const TextStyle(color: Color(0xFF66756B), fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    const types = ['ALL', 'USER_REPORT', 'ORDER_COMPLAINT'];
    const statuses = ['ALL', 'PENDING', 'RESOLVED'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey('my-report-type-$_type'),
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
          const SizedBox(height: 10),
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
          const SizedBox(height: 8),
          Text(
            '$_total phản ánh',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _card(UserReportRecord report) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
            Text(
              report.typeLabel,
              style: const TextStyle(
                fontSize: 13,
                color: _primaryColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Divider(height: 18),
            if (report.orderId != null)
              _line('Đơn hàng liên quan', '#${report.orderId}'),
            if (report.reportedUserId != null)
              _line('Người dùng bị phản ánh', 'ID #${report.reportedUserId}'),
            _line('Ngày gửi', formatTransactionDate(report.createdAt)),
            if (report.content != null && report.content!.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Nội dung:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(report.content!, style: const TextStyle(height: 1.4)),
            ],
            if (report.evidenceImages.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final url in report.evidenceImages)
                    InkWell(
                      onTap: () => _viewEvidence(url),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: ListingPhoto(url: url),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (report.isResolved) ...[
              const Divider(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F8F6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Kết quả xử lý từ ADMIN',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _primaryColor,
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
              onPressed: () => _load(reset: _items.isEmpty),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(36),
        child: Column(
          children: [
            Icon(Icons.flag_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Bạn chưa có báo cáo hoặc khiếu nại nào.'),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Báo cáo & khiếu nại của tôi'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : () => _load(reset: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _filters()),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _card(_items[index]),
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
        ),
      ),
    );
  }
}
