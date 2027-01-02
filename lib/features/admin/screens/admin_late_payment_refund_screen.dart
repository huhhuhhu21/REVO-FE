import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../bank/models/bank_models.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../transaction/models/transaction_models.dart';
import '../services/admin_service.dart';
import '../widgets/admin_transfer_sheet.dart';

/// Màn hình đối soát hoàn tiền các giao dịch VNPay muộn (`GET /admin/payments/refund-required`).
class AdminLatePaymentRefundScreen extends StatefulWidget {
  const AdminLatePaymentRefundScreen({super.key});

  @override
  State<AdminLatePaymentRefundScreen> createState() =>
      _AdminLatePaymentRefundScreenState();
}

class _AdminLatePaymentRefundScreenState
    extends State<AdminLatePaymentRefundScreen> {
  final _service = AdminService();
  final List<LatePaymentRefundItem> _items = [];

  String _status = 'REFUND_REQUIRED';
  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _error;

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
      final result = await _service.getLatePaymentRefunds(
        page: reset ? 0 : _page + 1,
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
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openRefundSheet(LatePaymentRefundItem item) async {
    final completed = await AdminTransferSheet.show(
      context,
      transferType: 'LATE_PAYMENT_REFUND',
      orderId: item.orderId,
      paymentTxId: item.txId,
      amount: item.amount,
      recipientTitle: '${item.buyerName} · #${item.buyerId}',
      bankAccount: item.refundBankAccount,
      onConfirm: ({
        required String transferReference,
        String? proofImageUploadToken,
        String? note,
      }) async {
        await _service.refundLatePayment(
          item.txId,
          transferReference: transferReference,
          proofImageUploadToken: proofImageUploadToken,
          note: note,
        );
      },
    );

    if (completed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã xác nhận hoàn tiền VNPay muộn cho giao dịch #${item.txId}.',
          ),
        ),
      );
      await _load(reset: true);
    }
  }

  Widget _chip(String value, String label) {
    final selected = _status == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: _loading
          ? null
          : (_) {
              if (_status == value) return;
              setState(() => _status = value);
              _load(reset: true);
            },
    );
  }

  Widget _card(LatePaymentRefundItem item) {
    final bank = item.refundBankAccount;
    final transfer = item.transfer;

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
                  'GD #${item.txId} · Đơn #${item.orderId}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                StatusBadge.fromStatus(
                  item.status,
                  label: item.status == 'REFUND_REQUIRED'
                      ? 'Cần hoàn tiền'
                      : 'Đã hoàn tiền',
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item.listingTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  ReceiptRow(
                    label: 'Số tiền cần hoàn',
                    value: formatPrice(item.amount),
                    emphasize: true,
                    valueColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                  ),
                  ReceiptRow(
                    label: 'Người mua',
                    value: '${item.buyerName} · #${item.buyerId}',
                    padding: const EdgeInsets.symmetric(vertical: 2),
                  ),
                  ReceiptRow(
                    label: 'Mã giao dịch VNPay',
                    value: item.txnRef,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                  ),
                  if (item.gatewayTxnNo != null &&
                      item.gatewayTxnNo!.isNotEmpty)
                    ReceiptRow(
                      label: 'Mã cổng VNPay',
                      value: item.gatewayTxnNo!,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                  if (item.paidAt != null)
                    ReceiptRow(
                      label: 'Thanh toán lúc',
                      value: formatTransactionDate(item.paidAt),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (bank != null)
              Text(
                'Tài khoản nhận hoàn: ${bank.shortSummary} · ${bank.accountHolder}',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              )
            else
              const Text(
                'Người mua chưa cập nhật tài khoản ngân hàng.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.dangerText,
                ),
              ),

            if (transfer != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.successBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.successBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Mã tham chiếu: ${transfer.transferReference}',
                      style: AppTheme.tabularStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.successText,
                      ),
                    ),
                    if (transfer.processedAt != null)
                      Text(
                        'Hoàn lúc: ${formatTransactionDate(transfer.processedAt)}',
                        style: AppTheme.tabularStyle(
                          fontSize: 11.5,
                          color: AppColors.successText,
                        ),
                      ),
                    if (transfer.hasProofImage) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            showDialog<void>(
                              context: context,
                              useRootNavigator: false,
                              builder: (dialogContext) => Dialog(
                                child: SizedBox(
                                  height: 400,
                                  child: InteractiveViewer(
                                    child: ListingPhoto(
                                      url: transfer.proofImageUrl!,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.receipt_outlined, size: 15),
                          label: const Text('Xem biên lai'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            if (item.canRefund) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 42,
                child: FilledButton.icon(
                  onPressed: _loading ? null : () => _openRefundSheet(item),
                  icon: const Icon(Icons.qr_code_2_outlined, size: 18),
                  label: const Text('Hoàn tiền VietQR'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hoàn tiền VNPay muộn'),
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Wrap(
                spacing: 8,
                children: [
                  _chip('REFUND_REQUIRED', 'Cần hoàn tiền'),
                  _chip('REFUNDED', 'Đã hoàn tiền'),
                  _chip('ALL', 'Tất cả'),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Text(
                '$_total giao dịch',
                style: AppTheme.tabularStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _load(reset: true),
                child: _loading && _items.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null && _items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.dangerText,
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
                      )
                    : _items.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(32),
                        children: const [
                          Center(
                            child: Text(
                              'Không có giao dịch VNPay muộn nào.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: _items.length + (_hasNext ? 1 : 0),
                        itemBuilder: (_, index) {
                          if (index >= _items.length) {
                            return Center(
                              child: OutlinedButton(
                                onPressed: _loading
                                    ? null
                                    : () => _load(reset: false),
                                child: const Text('Xem thêm'),
                              ),
                            );
                          }
                          return _card(_items[index]);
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
