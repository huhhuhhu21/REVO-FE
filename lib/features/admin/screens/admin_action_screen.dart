import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';

class AdminActionScreen extends StatefulWidget {
  final AdminAction action;
  final int? targetId;

  const AdminActionScreen({super.key, required this.action, this.targetId});

  @override
  State<AdminActionScreen> createState() => _AdminActionScreenState();
}

class _AdminActionScreenState extends State<AdminActionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = AdminService();

  late final TextEditingController _id;
  final _text = TextEditingController();

  DateTime _actualAt = DateTime.now();

  bool _busy = false;
  bool _uncertain = false;

  String? _error;

  AdminAction get _action => widget.action;

  bool get _disabled => _busy || _uncertain;

  @override
  void initState() {
    super.initState();
    _id = TextEditingController(text: widget.targetId?.toString() ?? '');
  }

  @override
  void dispose() {
    _id.dispose();
    _text.dispose();
    super.dispose();
  }

  String _formatTime(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');

    return '${two(date.hour)}:'
        '${two(date.minute)}:'
        '${two(date.second)} '
        '${two(date.day)}/'
        '${two(date.month)}/'
        '${date.year}';
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _actualAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );

    if (date == null || !mounted) return;

    setState(() {
      _actualAt = DateTime(
        date.year,
        date.month,
        date.day,
        _actualAt.hour,
        _actualAt.minute,
        _actualAt.second,
      );
    });
  }

  Future<void> _selectTime() async {
    final time = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: TimeOfDay.fromDateTime(_actualAt),
    );

    if (time == null || !mounted) return;

    setState(() {
      _actualAt = DateTime(
        _actualAt.year,
        _actualAt.month,
        _actualAt.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (_disabled) return;
    if (!_formKey.currentState!.validate()) return;

    if (_action.requiresTime && _actualAt.isAfter(DateTime.now())) {
      setState(() {
        _error = 'Thời gian thực tế không được ở tương lai.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    final target = _id.text.trim();

    final confirmed = await showConfirmDialog(
      context,
      title: '${_action.label}?',
      message: [
        '${_action.idLabel}: $target',
        if (_action.requiresTime) 'Thời gian: ${_formatTime(_actualAt)}',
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
        id: target,
        text: _text.text,
        actualAt: _action.requiresTime ? _actualAt : null,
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
            ? 'Chưa xác định được kết quả thao tác. '
                  'Hãy quay lại danh sách và kiểm tra '
                  'trước khi thực hiện lại.\n\n'
                  '${ApiError.message(e)}'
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

  Widget _dateTimeSection() {
    return RevoSectionCard(
      title: 'Thời gian thực tế',
      icon: Icons.schedule_outlined,
      trailing: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: _disabled
            ? null
            : () {
                setState(() {
                  _actualAt = DateTime.now();
                });
              },
        child: const Text('Hiện tại', style: TextStyle(fontSize: 12.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: AppRadius.innerBorder,
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.schedule, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _formatTime(_actualAt),
                    style: AppTheme.tabularStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const Text(
                  'Giờ thiết bị',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _disabled ? null : _selectDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 17),
                  label: const Text('Chọn ngày'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _disabled ? null : _selectTime,
                  icon: const Icon(Icons.access_time, size: 17),
                  label: const Text('Chọn giờ'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Nhập đúng thời điểm sự kiện xảy ra, không phải thời điểm cập nhật dữ liệu.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDestructive = _action.destructive;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Thao tác quản trị')),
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _action.label,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            StatusBadge(
                              label: isDestructive ? 'Tác động cao' : 'Vận hành',
                              tone: isDestructive
                                  ? StatusTone.danger
                                  : StatusTone.success,
                              showDot: false,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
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
                    title: 'Thông tin thực hiện',
                    icon: Icons.admin_panel_settings_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _id,
                          readOnly: widget.targetId != null,
                          enabled: !_disabled,
                          keyboardType: TextInputType.number,
                          style: AppTheme.tabularStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            labelText: _action.idLabel,
                            fillColor: widget.targetId != null
                                ? AppColors.lockedFill
                                : AppColors.surface,
                            prefixIcon: const Icon(Icons.tag),
                            suffixIcon: widget.targetId != null
                                ? const Icon(Icons.lock_outline, size: 18)
                                : null,
                          ),
                          validator: (value) {
                            final id = int.tryParse(value?.trim() ?? '');
                            if (id == null || id <= 0) {
                              return 'ID không hợp lệ.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _text,
                          enabled: !_disabled,
                          maxLines: 4,
                          maxLength: _action.maxLength,
                          decoration: InputDecoration(
                            labelText: _action.requiresReason
                                ? 'Lý do'
                                : 'Ghi chú (không bắt buộc)',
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
                      ],
                    ),
                  ),

                  if (_action.requiresTime) ...[
                    const SizedBox(height: 12),
                    _dateTimeSection(),
                  ],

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
