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
import '../services/transaction_service.dart';

class ReturnFormScreen extends StatefulWidget {
  final int orderId;

  const ReturnFormScreen({super.key, required this.orderId});

  @override
  State<ReturnFormScreen> createState() => _ReturnFormScreenState();
}

class _ReturnFormScreenState extends State<ReturnFormScreen> {
  final _service = TransactionService();
  final _picker = ImagePicker();

  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  final List<XFile> _images = [];

  bool _busy = false;
  bool _uncertain = false;

  String? _error;
  String _progress = '';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickImages() async {
    if (_busy || _uncertain || _images.length >= 5) {
      return;
    }

    setState(() {
      _busy = true;
      _progress = 'Đang chọn ảnh...';
      _error = null;
    });

    try {
      final selected = await _picker.pickMultiImage();

      if (!mounted) return;

      for (final image in selected) {
        if (_images.length >= 5) {
          _notify('Chỉ được chọn tối đa 5 ảnh.');
          break;
        }

        final size = await image.length();

        if (!mounted) return;

        if (size <= 0 || size > 3 * 1024 * 1024) {
          _notify('Ảnh không hợp lệ hoặc vượt quá 3 MB.');
          continue;
        }

        setState(() {
          _images.add(image);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể chọn ảnh.';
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

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_images.isEmpty) {
      _notify('Vui lòng bổ sung ảnh bằng chứng.');
      return;
    }

    FocusScope.of(context).unfocus();

    final confirmed = await showConfirmDialog(
      context,
      title: 'Gửi yêu cầu trả hàng?',
      message:
          'Mỗi đơn hàng chỉ được gửi một yêu cầu '
          'trả hàng. Hãy kiểm tra kỹ lý do và ảnh '
          'bằng chứng trước khi xác nhận.',
      cancelText: 'Tiếp tục sửa',
      confirmText: 'Gửi yêu cầu',
    );

    if (!confirmed || !mounted || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _progress = 'Đang chuẩn bị ảnh...';
    });

    bool submitting = false;

    try {
      final tokens = <String>[];

      for (int i = 0; i < _images.length; i++) {
        if (!mounted) return;

        setState(() {
          _progress = 'Đang tải ảnh ${i + 1}/${_images.length}...';
        });

        final token = await _service.uploadReturnEvidence(_images[i]);
        tokens.add(token);
      }

      if (!mounted) return;

      setState(() {
        _progress = 'Đang gửi yêu cầu trả hàng...';
      });

      submitting = true;

      await _service.createReturnRequest(
        orderId: widget.orderId,
        reason: _reason.text,
        imageTokens: tokens,
      );

      if (!mounted) return;

      _notify('Đã gửi yêu cầu trả hàng.');

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      final uncertain = submitting && ApiError.code(e) == null;

      setState(() {
        _uncertain = uncertain;

        _error = uncertain
            ? 'Chưa xác định được kết quả. '
                  'Vui lòng quay lại chi tiết đơn hàng '
                  'để kiểm tra trước khi gửi lại.'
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
    final slotCount = _images.length + (_images.length < 5 ? 1 : 0);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Yêu cầu trả hàng')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Thẻ tóm tắt đơn hàng
                  RevoSectionCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.warningBg,
                            borderRadius: AppRadius.innerBorder,
                          ),
                          child: const Icon(
                            Icons.assignment_return_outlined,
                            color: AppColors.warningText,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Đơn hàng #${widget.orderId}',
                                style: AppTheme.tabularStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Yêu cầu trả lại sản phẩm & hoàn tiền',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const StatusBadge(
                          label: 'Trả hàng',
                          tone: StatusTone.warning,
                          showDot: false,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Lý do trả hàng
                  RevoSectionCard(
                    title: 'Lý do trả hàng',
                    icon: Icons.edit_note_outlined,
                    child: TextFormField(
                      controller: _reason,
                      enabled: !disabled,
                      maxLength: 2000,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        hintText: 'Mô tả vấn đề của sản phẩm...',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        if (value?.trim().isEmpty ?? true) {
                          return 'Vui lòng nhập lý do.';
                        }
                        return null;
                      },
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Ảnh bằng chứng 1–5 ảnh, tối đa 3 MB/ảnh
                  RevoSectionCard(
                    title: 'Ảnh bằng chứng (${_images.length}/5)',
                    icon: Icons.photo_library_outlined,
                    trailing: const Text(
                      'Tối đa 3 MB/ảnh',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Từ 1–5 ảnh chụp rõ tình trạng sản phẩm nhận được.',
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

                  const SizedBox(height: 12),

                  // Quy trình xử lý trả hàng
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.successBorder),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Yêu cầu sẽ được ADMIN xem xét. '
                            'Nếu được chấp nhận, bạn cần bàn giao '
                            'hàng trả trong vòng 48 giờ. '
                            'COD chỉ được hoàn khi người bán '
                            'đã nhận lại hàng thành công.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textPrimary,
                              height: 1.45,
                            ),
                          ),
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
                              fontWeight: FontWeight.w500,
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
                : const Icon(Icons.send_outlined, size: 18),
            label: const Text('Gửi yêu cầu trả hàng'),
          ),
        ),
      ),
    );
  }
}
