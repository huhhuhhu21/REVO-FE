import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../models/shipper_models.dart';
import '../services/shipper_service.dart';

class ShipperActionScreen extends StatefulWidget {
  final ShipperAction action;
  final int targetId;
  final String? subtitle;

  const ShipperActionScreen({
    super.key,
    required this.action,
    required this.targetId,
    this.subtitle,
  });

  @override
  State<ShipperActionScreen> createState() => _ShipperActionScreenState();
}

class _ShipperActionScreenState extends State<ShipperActionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = ShipperService();
  final _text = TextEditingController();

  bool _busy = false;
  bool _uncertain = false;
  String? _error;

  ShipperAction get _action => widget.action;
  bool get _disabled => _busy || _uncertain;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_disabled) return;
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    final reasonText = _text.text.trim();

    final confirmed = await showConfirmDialog(
      context,
      title: '${_action.label}?',
      message: [
        '${_action.idLabel}: #${widget.targetId}',
        if (reasonText.isNotEmpty)
          '${_action.requiresReason ? 'Lý do' : 'Ghi chú'}: $reasonText'
        else
          _action.description,
      ].join('\n\n'),
      cancelText: 'Quay lại',
      confirmText: 'Xác nhận',
      destructive: _action.destructive,
    );

    if (!confirmed || !mounted || _disabled) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final message = await _service.execute(
        _action,
        targetId: widget.targetId,
        text: reasonText,
        actualAt: DateTime.now(),
      );
      if (!mounted) return;
      Navigator.pop(context, message);
    } catch (e) {
      if (!mounted) return;
      final status = e is DioException ? e.response?.statusCode : null;
      final uncertain = status == null || status >= 500 || status == 408;
      setState(() {
        _uncertain = uncertain;
        _error = uncertain
            ? 'Chưa xác định được kết quả thao tác. Vui lòng kiểm tra lại danh sách trước khi thử lại.\n\n${ApiError.message(e)}'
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

  @override
  Widget build(BuildContext context) {
    final isDestructive = _action.destructive;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Cập nhật vận chuyển')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RevoSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _action.label,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_action.idLabel}: #${widget.targetId}'
                          '${widget.subtitle != null && widget.subtitle!.isNotEmpty ? ' · ${widget.subtitle}' : ''}',
                          style: AppTheme.tabularStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDestructive
                                ? AppColors.warningBg
                                : AppColors.primarySoft,
                            borderRadius: AppRadius.innerBorder,
                            border: Border.all(
                              color: isDestructive
                                  ? AppColors.warningBorder
                                  : AppColors.successBorder,
                            ),
                          ),
                          child: Text(
                            _action.description,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: isDestructive
                                  ? AppColors.warningText
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  RevoSectionCard(
                    title: _action.requiresReason
                        ? 'Lý do thất bại'
                        : 'Ghi chú giao nhận',
                    icon: Icons.local_shipping_outlined,
                    child: TextFormField(
                      controller: _text,
                      enabled: !_disabled,
                      maxLines: 4,
                      maxLength: _action.maxLength,
                      decoration: InputDecoration(
                        labelText: _action.requiresReason
                            ? 'Lý do (bắt buộc)'
                            : 'Ghi chú (không bắt buộc)',
                        hintText: _action.requiresReason
                            ? 'VD: Gọi 3 lần không nghe máy / Khách hẹn lại nhưng không nhận'
                            : 'VD: Đã giao tận tay khách',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        if (_action.requiresReason &&
                            (value?.trim().isEmpty ?? true)) {
                          return 'Vui lòng nhập lý do.';
                        }
                        return null;
                      },
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.dangerBg,
                        borderRadius: AppRadius.innerBorder,
                        border: Border.all(color: AppColors.dangerBorder),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.dangerText,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: StickyBottomBar(
          primary: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isDestructive
                  ? AppColors.dangerText
                  : AppColors.primary,
            ),
            onPressed: _disabled ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Xác nhận'),
          ),
        ),
      ),
    );
  }
}
