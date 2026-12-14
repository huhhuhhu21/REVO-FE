import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../listing/widgets/listing_card.dart';
import '../../report/models/report_models.dart';
import '../../report/services/report_service.dart';
import '../../transaction/models/transaction_models.dart';
import '../../transaction/screens/transaction_detail_screen.dart';
import '../../transaction/services/transaction_service.dart';

class AdminReportDetailScreen extends StatefulWidget {
  final int reportId;

  const AdminReportDetailScreen({super.key, required this.reportId});

  @override
  State<AdminReportDetailScreen> createState() =>
      _AdminReportDetailScreenState();
}

class _AdminReportDetailScreenState extends State<AdminReportDetailScreen> {
  static const _primaryColor = Color(0xFF17664E);
  static const _maxReasonLength = 5000;

  final _service = ReportService();
  final _transactionService = TransactionService();

  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  final _targetUserIdController = TextEditingController();

  UserReportRecord? _report;
  String _resolutionAction = 'IGNORE';

  bool _loading = true;
  bool _busy = false;
  bool _uncertain = false;

  String? _loadError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _targetUserIdController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final report = await _service.getReportDetail(widget.reportId);

      int? inferredTargetId = report.reportedUserId;
      if (inferredTargetId == null &&
          report.isPending &&
          report.isOrderComplaint &&
          report.orderId != null) {
        try {
          final order = await _transactionService.getOrderDetail(
            report.orderId!,
          );
          final buyerId = (order.object('buyer')['id'] as num?)?.toInt();
          final sellerId = (order.object('seller')['id'] as num?)?.toInt();
          if (buyerId != null && sellerId != null) {
            inferredTargetId = buyerId == report.reporterId
                ? sellerId
                : buyerId;
          }
        } catch (_) {
          // ADMIN vẫn có thể nhập thủ công ID tài khoản cần hạn chế nếu cần.
        }
      }

      if (!mounted) return;

      setState(() {
        _report = report;
        if (inferredTargetId != null) {
          _targetUserIdController.text = inferredTargetId.toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _report = null;
        _loadError = ApiError.message(e);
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

  Future<void> _resolve() async {
    final report = _report;
    if (report == null || !report.isPending || _busy || _uncertain) return;
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    final isRestrict = _resolutionAction == 'RESTRICT_USER';
    final int? targetUserId = isRestrict
        ? (report.reportedUserId ??
              int.tryParse(_targetUserIdController.text.trim()))
        : null;

    if (isRestrict && (targetUserId == null || targetUserId <= 0)) {
      setState(() {
        _submitError = 'Vui lòng nhập ID người dùng cần hạn chế hợp lệ.';
      });
      return;
    }

    final confirmed = await showConfirmDialog(
      context,
      title: isRestrict
          ? 'Hạn chế tài khoản và đóng phản ánh?'
          : 'Bỏ qua phản ánh này?',
      message: isRestrict
          ? 'Tài khoản #$targetUserId sẽ bị hạn chế.\n\n'
                'Cảnh báo: Hệ thống sẽ tự động kết thúc các yêu cầu mua đang chờ, '
                'hủy các đơn chưa lấy hàng và yêu cầu chuyển hoàn đối với đơn đang vận chuyển '
                'liên quan đến tài khoản này.'
          : 'Phản ánh #${report.id} sẽ được đánh dấu đã giải quyết với kết quả '
                'không phát hiện vi phạm (IGNORE).',
      cancelText: 'Quay lại',
      confirmText: isRestrict ? 'Xác nhận hạn chế' : 'Xác nhận bỏ qua',
      destructive: isRestrict,
    );

    if (!confirmed || !mounted || _busy || _uncertain) return;

    setState(() {
      _busy = true;
      _submitError = null;
    });

    try {
      final result = await _service.resolveAdminReport(
        reportId: report.id,
        resolutionAction: _resolutionAction,
        resolutionReason: _reasonController.text,
        targetUserId: targetUserId,
      );

      if (!mounted) return;

      final message = [
        'Đã giải quyết phản ánh #${report.id} (${reportResolutionActionLabel(_resolutionAction)}).',
        if (result.restrictionEffect != 'NONE')
          restrictionEffectLabel(result.restrictionEffect),
      ].join('\n');

      Navigator.pop(context, message);
    } catch (e) {
      if (!mounted) return;

      final status = ApiError.statusCode(e);
      final uncertain = status == null || status >= 500 || status == 408;

      setState(() {
        _uncertain = uncertain;
        _submitError = uncertain
            ? 'Chưa xác định được kết quả xử lý phản ánh. '
                  'Hãy quay lại danh sách và kiểm tra trạng thái '
                  'trước khi thực hiện lại.\n\n${ApiError.message(e)}'
            : ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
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

  Widget _heading(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _resolutionForm(UserReportRecord report) {
    final disabled = _busy || _uncertain;
    final isRestrict = _resolutionAction == 'RESTRICT_USER';

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Chọn quyết định',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'IGNORE',
                    icon: Icon(Icons.check_circle_outline),
                    label: Text('Bỏ qua'),
                  ),
                  ButtonSegment(
                    value: 'RESTRICT_USER',
                    icon: Icon(Icons.person_off_outlined),
                    label: Text('Hạn chế TK'),
                  ),
                ],
                selected: {_resolutionAction},
                showSelectedIcon: false,
                onSelectionChanged: disabled
                    ? null
                    : (values) {
                        setState(() {
                          _resolutionAction = values.first;
                          _submitError = null;
                        });
                      },
              ),
              if (isRestrict) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Hạn chế tài khoản sẽ áp dụng đồng thời các tác động giao dịch '
                    'theo quy tắc hệ thống (kết thúc yêu cầu mua chờ, hủy đơn chưa lấy '
                    'và chuyển hoàn đơn đang giao).',
                    style: TextStyle(fontSize: 13, color: Color(0xFF946200)),
                  ),
                ),
                if (report.reportedUserId == null) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _targetUserIdController,
                    enabled: !disabled,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ID tài khoản bị hạn chế (bên còn lại của đơn)',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) {
                      if (!isRestrict) return null;
                      final id = int.tryParse(value?.trim() ?? '');
                      if (id == null || id <= 0) {
                        return 'Vui lòng nhập ID người dùng hợp lệ.';
                      }
                      return null;
                    },
                  ),
                ],
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _reasonController,
                enabled: !disabled,
                maxLines: 4,
                maxLength: _maxReasonLength,
                decoration: const InputDecoration(
                  labelText: 'Lý do / ghi chú xử lý',
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) {
                    return 'Vui lòng nhập lý do xử lý.';
                  }
                  if (text.length > _maxReasonLength) {
                    return 'Lý do tối đa $_maxReasonLength ký tự.';
                  }
                  return null;
                },
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE8E8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _submitError!,
                    style: const TextStyle(color: Color(0xFFB3261E)),
                  ),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: isRestrict
                        ? const Color(0xFFB3261E)
                        : null,
                  ),
                  onPressed: disabled ? null : _resolve,
                  child: Text(
                    isRestrict
                        ? 'Hạn chế tài khoản & đóng phản ánh'
                        : 'Xác nhận bỏ qua phản ánh',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(UserReportRecord report) {
    return RefreshIndicator(
      onRefresh: _busy ? () async {} : _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _primaryColor,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.typeLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Phản ánh #${report.id} · ${report.statusLabel}',
                  style: const TextStyle(color: Color(0xFFDCEDE1)),
                ),
              ],
            ),
          ),
          _heading('Thông tin chung'),
          Card(
            color: Colors.white,
            elevation: 0,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _line('Trạng thái', report.statusLabel),
                  _line('Người gửi', 'ID #${report.reporterId}'),
                  if (report.reportedUserId != null)
                    _line('Người bị phản ánh', 'ID #${report.reportedUserId}'),
                  if (report.orderId != null)
                    _line('Đơn hàng liên quan', '#${report.orderId}'),
                  _line('Ngày gửi', formatTransactionDate(report.createdAt)),
                  if (report.orderId != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => TransactionDetailScreen(
                                    id: report.orderId!,
                                    isOrder: true,
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: Text('Xem chi tiết đơn #${report.orderId}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          _heading('Nội dung & bằng chứng'),
          Card(
            color: Colors.white,
            elevation: 0,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    report.content != null && report.content!.isNotEmpty
                        ? report.content!
                        : 'Không có mô tả văn bản.',
                    style: const TextStyle(height: 1.5),
                  ),
                  if (report.evidenceImages.isNotEmpty) ...[
                    const Divider(height: 20),
                    const Text(
                      'Ảnh bằng chứng',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final url in report.evidenceImages)
                          InkWell(
                            onTap: () => _viewEvidence(url),
                            child: SizedBox(
                              width: 90,
                              height: 90,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: ListingPhoto(url: url),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (report.isResolved) ...[
            _heading('Kết quả đã xử lý'),
            Card(
              color: Colors.white,
              elevation: 0,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _line('Quyết định', report.resolutionActionLabel),
                    _line('Lý do xử lý', report.resolutionReason),
                    if (report.resolvedBy != null)
                      _line('ADMIN xử lý', 'ID #${report.resolvedBy}'),
                    _line(
                      'Thời điểm xử lý',
                      formatTransactionDate(report.resolvedAt),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            _heading('Xử lý phản ánh'),
            _resolutionForm(report),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Phản ánh #${widget.reportId}'),
          actions: [
            IconButton(
              tooltip: 'Làm mới',
              onPressed: _loading || _busy ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : report == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _loadError ?? 'Không tìm thấy phản ánh.',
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
              : _content(report),
        ),
      ),
    );
  }
}
