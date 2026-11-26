import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Thời gian thực tế',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 12),

        Card(
          color: Colors.white,
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.schedule, color: Color(0xFF17664E)),
            title: Text(_formatTime(_actualAt)),
            subtitle: const Text('Theo múi giờ thiết bị'),
          ),
        ),

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _disabled ? null : _selectDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: const Text('Chọn ngày'),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: OutlinedButton.icon(
                onPressed: _disabled ? null : _selectTime,
                icon: const Icon(Icons.access_time, size: 18),
                label: const Text('Chọn giờ'),
              ),
            ),
          ],
        ),

        TextButton(
          onPressed: _disabled
              ? null
              : () {
                  setState(() {
                    _actualAt = DateTime.now();
                  });
                },
          child: const Text('Sử dụng thời gian hiện tại'),
        ),

        const Text(
          'Nhập đúng thời điểm sự kiện xảy ra, '
          'không phải thời điểm cập nhật dữ liệu.',
          style: TextStyle(fontSize: 13, color: Colors.grey),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Thao tác quản trị')),

        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _action.label,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 16),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F2E9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_action.description),
                  ),

                  const SizedBox(height: 24),

                  TextFormField(
                    controller: _id,
                    readOnly: widget.targetId != null,
                    enabled: !_disabled,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _action.idLabel,
                      prefixIcon: const Icon(Icons.tag),
                    ),
                    validator: (value) {
                      final id = int.tryParse(value?.trim() ?? '');

                      if (id == null || id <= 0) {
                        return 'ID không hợp lệ.';
                      }

                      return null;
                    },
                  ),

                  if (_action.requiresTime) ...[
                    const SizedBox(height: 24),
                    _dateTimeSection(),
                  ],

                  const SizedBox(height: 24),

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

                  if (_error != null) ...[
                    const SizedBox(height: 16),

                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFE8E8),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Color(0xFFB3261E)),
                      ),
                    ),
                  ],

                  if (_busy) ...[
                    const SizedBox(height: 20),
                    const LinearProgressIndicator(),
                  ],

                  const SizedBox(height: 24),

                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _action.destructive
                            ? const Color(0xFFB3261E)
                            : null,
                      ),
                      onPressed: _disabled ? null : _submit,
                      child: const Text('Xác nhận'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
