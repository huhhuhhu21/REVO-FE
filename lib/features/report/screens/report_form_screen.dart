import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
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

  Widget _imageSlot(int index, bool disabled) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: AppRadius.innerBorder,
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            File(_images[index].path),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: AppColors.textMuted,
              ),
            ),
          ),
          Positioned(
            right: 3,
            top: 3,
            child: Material(
              color: AppColors.textPrimary.withValues(alpha: 0.7),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: disabled
                    ? null
                    : () {
                        setState(() {
                          _images.removeAt(index);
                        });
                      },
                child: const SizedBox(
                  width: 22,
                  height: 22,
                  child: Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _addPhotoSlot(bool disabled) {
    return Material(
      color: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.innerBorder,
        side: const BorderSide(color: AppColors.borderStrong, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : _pickImages,
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: 22,
              color: AppColors.primary,
            ),
            SizedBox(height: 3),
            Text(
              'Thêm ảnh',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || _uncertain;
    final slotCount = _images.length + (_images.length < _maxImages ? 1 : 0);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(reportTypeLabel(widget.reportType))),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RevoSectionCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.dangerBg,
                            borderRadius: AppRadius.innerBorder,
                          ),
                          child: Icon(
                            _isOrderComplaint
                                ? Icons.receipt_long_outlined
                                : Icons.person_outline,
                            color: AppColors.dangerText,
                            size: 23,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isOrderComplaint
                                    ? 'Đơn hàng #${widget.orderId}'
                                    : widget.reportedUserName ??
                                          'Người dùng #${widget.reportedUserId}',
                                style: AppTheme.tabularStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isOrderComplaint
                                    ? (widget.reportedUserName != null
                                          ? 'Bên liên quan: ${widget.reportedUserName}'
                                          : 'Khiếu nại giao dịch đơn hàng')
                                    : 'ID người dùng: #${widget.reportedUserId}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(
                          label: _isOrderComplaint ? 'Khiếu nại' : 'Báo cáo',
                          tone: StatusTone.danger,
                          showDot: false,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  RevoSectionCard(
                    title: 'Nội dung phản ánh',
                    icon: Icons.edit_note_outlined,
                    child: TextFormField(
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
                  ),

                  const SizedBox(height: 12),

                  RevoSectionCard(
                    title: 'Ảnh bằng chứng (${_images.length}/$_maxImages)',
                    icon: Icons.photo_library_outlined,
                    trailing: const Text(
                      'Không bắt buộc',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Tối đa 5 ảnh, mỗi ảnh không vượt quá 3 MB.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: slotCount,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 4,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                childAspectRatio: 1,
                              ),
                          itemBuilder: (_, index) {
                            if (index < _images.length) {
                              return _imageSlot(index, disabled);
                            }
                            return _addPhotoSlot(disabled);
                          },
                        ),
                      ],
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
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 18,
                            color: AppColors.dangerText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: AppColors.dangerText,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_busy) ...[
                    const SizedBox(height: 12),
                    RevoSectionCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          const LinearProgressIndicator(),
                          const SizedBox(height: 8),
                          Text(
                            _progress,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: StickyBottomBar(
          primary: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerText,
              foregroundColor: Colors.white,
            ),
            onPressed: disabled ? null : _submit,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.flag_outlined, size: 18),
            label: Text(_isOrderComplaint ? 'Gửi khiếu nại' : 'Gửi báo cáo'),
          ),
        ),
      ),
    );
  }
}
