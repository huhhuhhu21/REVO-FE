import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../models/report_models.dart';
import '../services/report_service.dart';

class ReportFormScreen extends StatefulWidget {
  final String reportType; // 'USER_REPORT' | 'ORDER_COMPLAINT'
  final int? reportedUserId;
  final String? reportedUserName;
  final int? orderId;

  const ReportFormScreen({
    super.key,
    required this.reportType,
    this.reportedUserId,
    this.reportedUserName,
    this.orderId,
  });

  @override
  State<ReportFormScreen> createState() => _ReportFormScreenState();
}

class _ReportFormScreenState extends State<ReportFormScreen> {
  static const _maxImages = 5;
  static const _maxContentLength = 5000;

  final _service = ReportService();
  final _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();
  final _content = TextEditingController();

  final List<XFile> _images = [];

  bool _busy = false;
  bool _uncertain = false;
  String? _error;
  String _progress = '';

  bool get _isOrderComplaint => widget.reportType == 'ORDER_COMPLAINT';

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickImages() async {
    if (_busy || _uncertain || _images.length >= _maxImages) return;

    setState(() {
      _busy = true;
      _progress = 'Đang chọn ảnh...';
      _error = null;
    });

    try {
      final selected = await _picker.pickMultiImage();
      if (!mounted) return;

      for (final image in selected) {
        if (_images.length >= _maxImages) {
          _notify('Chỉ được chọn tối đa $_maxImages ảnh bằng chứng.');
          break;
        }

        final size = await image.length();
        if (!mounted) return;

        if (size <= 0 || size > 3 * 1024 * 1024) {
          _notify('Ảnh ${image.name} không hợp lệ hoặc vượt quá 3 MB.');
          continue;
        }

        setState(() {
          _images.add(image);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể chọn ảnh. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_busy || _uncertain) return;
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    final confirmed = await showConfirmDialog(
      context,
      title: _isOrderComplaint
          ? 'Gửi khiếu nại đơn hàng?'
          : 'Gửi báo cáo người dùng?',
      message: _isOrderComplaint
          ? 'Khiếu nại về đơn hàng #${widget.orderId} sẽ được gửi đến quản trị viên để xem xét.'
          : 'Báo cáo về ${widget.reportedUserName ?? 'người dùng #${widget.reportedUserId}'} '
                'sẽ được gửi đến quản trị viên để xem xét.',
      cancelText: 'Tiếp tục sửa',
      confirmText: 'Gửi phản ánh',
      destructive: true,
    );

    if (!confirmed || !mounted || _busy || _uncertain) return;

    setState(() {
      _busy = true;
      _error = null;
      _progress = _images.isEmpty
          ? 'Đang gửi phản ánh...'
          : 'Đang chuẩn bị ảnh bằng chứng...';
    });

    bool submitting = false;

    try {
      final tokens = <String>[];
      for (int i = 0; i < _images.length; i++) {
        if (!mounted) return;
        setState(() {
          _progress = 'Đang tải ảnh ${i + 1}/${_images.length}...';
        });
        final token = await _service.uploadEvidence(_images[i]);
        tokens.add(token);
      }

      if (!mounted) return;

      setState(() {
        _progress = 'Đang gửi phản ánh...';
      });

      submitting = true;

      await _service.createReport(
        type: widget.reportType,
        reportedUserId: widget.reportedUserId,
        orderId: _isOrderComplaint ? widget.orderId : null,
        content: _content.text,
        evidenceUploadTokens: tokens,
      );

      if (!mounted) return;

      _notify(
        _isOrderComplaint
            ? 'Đã gửi khiếu nại đơn hàng thành công.'
            : 'Đã gửi báo cáo người dùng thành công.',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      final status = ApiError.statusCode(e);
      final uncertain =
          submitting && (status == null || status >= 500 || status == 408);

      setState(() {
        _uncertain = uncertain;
        _error = uncertain
            ? 'Chưa xác định được kết quả gửi phản ánh. '
                  'Vui lòng kiểm tra mục "Báo cáo & khiếu nại của tôi" '
                  'trước khi gửi lại.\n\n${ApiError.message(e)}'
            : ApiError.message(e);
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

  Widget _imageTile(int index) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(_images[index].path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Center(child: Icon(Icons.broken_image)),
            ),
          ),
          Positioned(
            right: 2,
            top: 2,
            child: IconButton(
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                minimumSize: const Size(30, 30),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _busy || _uncertain
                  ? null
                  : () {
                      setState(() {
                        _images.removeAt(index);
                      });
                    },
              icon: const Icon(Icons.close, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || _uncertain;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(reportTypeLabel(widget.reportType))),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    color: Colors.white,
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: Icon(
                        _isOrderComplaint
                            ? Icons.receipt_long_outlined
                            : Icons.person_outline,
                        color: const Color(0xFF17664E),
                      ),
                      title: Text(
                        _isOrderComplaint
                            ? 'Đơn hàng #${widget.orderId}'
                            : widget.reportedUserName ??
                                  'Người dùng #${widget.reportedUserId}',
                      ),
                      subtitle: Text(
                        _isOrderComplaint
                            ? (widget.reportedUserName != null
                                  ? 'Bên liên quan: ${widget.reportedUserName}'
                                  : 'Khiếu nại giao dịch đơn hàng')
                            : 'ID người dùng: #${widget.reportedUserId}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Nội dung phản ánh',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _content,
                    enabled: !disabled,
                    maxLength: _maxContentLength,
                    maxLines: 5,
                    decoration: InputDecoration(
                      hintText: _isOrderComplaint
                          ? 'Mô tả chi tiết vấn đề phát sinh với đơn hàng...'
                          : 'Mô tả hành vi vi phạm của người dùng...',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) {
                        return 'Vui lòng nhập nội dung phản ánh.';
                      }
                      if (text.length > _maxContentLength) {
                        return 'Nội dung không vượt quá $_maxContentLength ký tự.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Ảnh bằng chứng (${_images.length}/$_maxImages · không bắt buộc)',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tối đa 5 ảnh, mỗi ảnh không vượt quá 3 MB.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF66756B)),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (int i = 0; i < _images.length; i++) _imageTile(i),
                      if (_images.length < _maxImages)
                        SizedBox(
                          width: 100,
                          height: 100,
                          child: OutlinedButton(
                            onPressed: disabled ? null : _pickImages,
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_photo_alternate_outlined),
                                SizedBox(height: 6),
                                Text('Thêm ảnh'),
                              ],
                            ),
                          ),
                        ),
                    ],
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
                    const SizedBox(height: 8),
                    Text(_progress, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB3261E),
                      ),
                      onPressed: disabled ? null : _submit,
                      child: Text(
                        _isOrderComplaint ? 'Gửi khiếu nại' : 'Gửi báo cáo',
                      ),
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
