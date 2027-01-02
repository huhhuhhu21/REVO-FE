import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/status_badge.dart';
import '../../bank/models/bank_models.dart';
import '../../bank/utils/vietqr_builder.dart';
import '../../listing/models/listing_models.dart';
import '../services/admin_service.dart';

/// Bottom sheet đối soát chuyển khoản VietQR  cho ADMIN:
/// - `SELLER_PAYOUT`: quyết toán tiền bán hàng cho người bán.
/// - `BUYER_REFUND`: hoàn tiền đơn hủy / trả hàng cho người mua.
/// - `LATE_PAYMENT_REFUND`: hoàn tiền giao dịch VNPay muộn.
class AdminTransferSheet extends StatefulWidget {
  final String transferType;
  final int orderId;
  final int? paymentTxId;
  final int amount;
  final String recipientTitle;
  final BankAccountInfo? bankAccount;
  final Future<void> Function({
    required String transferReference,
    String? proofImageUploadToken,
    String? note,
  })
  onConfirm;

  const AdminTransferSheet({
    super.key,
    required this.transferType,
    required this.orderId,
    this.paymentTxId,
    required this.amount,
    required this.recipientTitle,
    required this.bankAccount,
    required this.onConfirm,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String transferType,
    required int orderId,
    int? paymentTxId,
    required int amount,
    required String recipientTitle,
    required BankAccountInfo? bankAccount,
    required Future<void> Function({
      required String transferReference,
      String? proofImageUploadToken,
      String? note,
    })
    onConfirm,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (_) => AdminTransferSheet(
        transferType: transferType,
        orderId: orderId,
        paymentTxId: paymentTxId,
        amount: amount,
        recipientTitle: recipientTitle,
        bankAccount: bankAccount,
        onConfirm: onConfirm,
      ),
    );
  }

  @override
  State<AdminTransferSheet> createState() => _AdminTransferSheetState();
}

class _AdminTransferSheetState extends State<AdminTransferSheet> {
  final _formKey = GlobalKey<FormState>();
  final _adminService = AdminService();
  final _picker = ImagePicker();

  final _referenceController = TextEditingController();
  final _noteController = TextEditingController();

  XFile? _proofImage;
  bool _busy = false;
  String _progress = '';
  String? _error;

  String get _defaultMemo {
    return switch (widget.transferType) {
      'SELLER_PAYOUT' => 'REVO SETTLE ORD${widget.orderId}',
      'LATE_PAYMENT_REFUND' =>
        'REVO LATE TX${widget.paymentTxId ?? 0} ORD${widget.orderId}',
      _ => 'REVO REFUND ORD${widget.orderId}',
    };
  }

  String get _sheetTitle {
    return switch (widget.transferType) {
      'SELLER_PAYOUT' => 'Quyết toán VietQR · Đơn #${widget.orderId}',
      'LATE_PAYMENT_REFUND' =>
        'Hoàn VNPay muộn #${widget.paymentTxId ?? '—'} · Đơn #${widget.orderId}',
      _ => 'Hoàn tiền VietQR · Đơn #${widget.orderId}',
    };
  }

  @override
  void dispose() {
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _copyText(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép $label.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _pickProofImage(ImageSource source) async {
    if (_busy) return;
    try {
      final file = await _picker.pickImage(source: source);
      if (file == null || !mounted) return;

      final size = await file.length();
      if (!mounted) return;

      if (size <= 0 || size > 3 * 1024 * 1024) {
        setState(() {
          _error = 'Ảnh biên lai không hợp lệ hoặc vượt quá 3 MB.';
        });
        return;
      }

      setState(() {
        _proofImage = file;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể chọn ảnh biên lai. Vui lòng thử lại.';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_busy || widget.bankAccount == null) return;
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
      _progress = _proofImage != null
          ? 'Đang tải ảnh biên lai chuyển khoản...'
          : 'Đang xác nhận đối soát...';
    });

    try {
      String? proofToken;
      if (_proofImage != null) {
        proofToken = await _adminService.uploadTransferProof(_proofImage!);
      }

      if (!mounted) return;
      setState(() {
        _progress = 'Đang ghi nhận chứng từ chuyển khoản...';
      });

      final note = _noteController.text.trim();
      await widget.onConfirm(
        transferReference: _referenceController.text.trim(),
        proofImageUploadToken: proofToken,
        note: note.isEmpty ? null : note,
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Widget _copyRow({
    required String label,
    required String value,
    String? copyValue,
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTheme.tabularStyle(
                fontSize: highlight ? 14 : 12.5,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w700,
                color: highlight ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _copyText(label.toLowerCase(), copyValue ?? value),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(
                Icons.copy_outlined,
                size: 16,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bank = widget.bankAccount;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    String? qrPayload;
    if (bank != null) {
      try {
        qrPayload = VietQrBuilder.build(
          bankBin: bank.bankBin,
          accountNumber: bank.accountNumber,
          amount: widget.amount,
          addInfo: _defaultMemo,
        );
      } catch (_) {
        qrPayload = null;
      }
    }

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    StatusBadge(
                      label: financialTransferTypeLabel(widget.transferType),
                      tone: widget.transferType == 'SELLER_PAYOUT'
                          ? StatusTone.success
                          : StatusTone.warning,
                      showDot: false,
                    ),
                    const Spacer(),
                    Text(
                      formatPrice(widget.amount),
                      style: AppTheme.tabularStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _sheetTitle,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Người nhận: ${widget.recipientTitle}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),

                if (bank == null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.dangerBorder),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_outlined,
                          size: 19,
                          color: AppColors.dangerText,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Người nhận chưa cập nhật tài khoản ngân hàng. Không thể tạo mã VietQR hoặc xác nhận chuyển khoản cho đến khi người dùng bổ sung số tài khoản.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.dangerText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  // Khối VietQR offline chuẩn EMVCo / NAPAS 247
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: AppRadius.cardBorder,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        if (qrPayload != null) ...[
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: QrImageView(
                              data: qrPayload,
                              version: QrVersions.auto,
                              size: 196,
                              backgroundColor: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Quét mã VietQR bằng ứng dụng ngân hàng để chuyển khoản',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(height: 1),
                          ),
                        ],
                        _copyRow(
                          label: 'Ngân hàng',
                          value: bank.bankShortName,
                          copyValue: bank.bankShortName,
                        ),
                        _copyRow(
                          label: 'Số tài khoản',
                          value: bank.accountNumber,
                          highlight: true,
                        ),
                        _copyRow(
                          label: 'Chủ tài khoản',
                          value: bank.accountHolder,
                        ),
                        _copyRow(
                          label: 'Số tiền',
                          value: formatPrice(widget.amount),
                          copyValue: widget.amount.toString(),
                          highlight: true,
                        ),
                        _copyRow(label: 'Nội dung CK', value: _defaultMemo),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  TextFormField(
                    controller: _referenceController,
                    enabled: !_busy,
                    maxLength: 100,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Mã giao dịch / Mã tham chiếu ngân hàng *',
                      hintText: 'VD: FT263649182736 hoặc mã bút toán',
                      prefixIcon: Icon(Icons.tag, size: 19),
                      counterText: '',
                    ),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.length < 3 || trimmed.length > 100) {
                        return 'Mã giao dịch phải từ 3 đến 100 ký tự.';
                      }
                      return null;
                    },
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),

                  // Ảnh biên lai chuyển khoản (không bắt buộc)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Ảnh biên lai chuyển khoản',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (_proofImage != null)
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => setState(() => _proofImage = null),
                                child: const Text('Gỡ ảnh'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (_proofImage != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              height: 150,
                              child: Image.file(
                                File(_proofImage!.path),
                                fit: BoxFit.cover,
                              ),
                            ),
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _pickProofImage(
                                          ImageSource.gallery,
                                        ),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('Thư viện'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () =>
                                            _pickProofImage(ImageSource.camera),
                                  icon: const Icon(
                                    Icons.camera_alt_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('Chụp ảnh'),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _noteController,
                    enabled: !_busy,
                    maxLines: 2,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú đối soát',
                      hintText: 'Nhập ghi chú chuyển khoản...',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],

                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.dangerBorder),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.dangerText,
                      ),
                    ),
                  ),
                ],

                if (_busy) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                  if (_progress.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      _progress,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],

                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: (_busy || bank == null) ? null : _submit,
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(
                    _busy ? 'Đang xác nhận...' : 'Xác nhận đã chuyển khoản',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
