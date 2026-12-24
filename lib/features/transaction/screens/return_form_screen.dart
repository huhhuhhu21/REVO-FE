import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../services/transaction_service.dart';

class ReturnFormScreen extends StatefulWidget {
  final int orderId;

  const ReturnFormScreen({super.key, required this.orderId});

  @override
  State<ReturnFormScreen> createState() => _ReturnFormScreenState();
}

class _ReturnFormScreenState extends State<ReturnFormScreen> {
  static const _maxImages = 5;

  final _service = TransactionService();
  final _videoService = VideoMediaService();
  final _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  final List<XFile> _images = [];
  SelectedVideoData? _video;

  bool _busy = false;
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
    if (_busy || _images.length >= _maxImages) return;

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
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;

    if (_images.isEmpty && _video == null) {
      setState(() {
        _error = 'Vui lòng đính kèm ít nhất 1 ảnh hoặc 1 video bằng chứng.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
      _progress = 'Đang chuẩn bị bằng chứng...';
    });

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

      String? videoUploadToken;
      if (_video != null) {
        if (_video!.hasUploadToken) {
          videoUploadToken = _video!.ticket!.uploadToken;
        } else if (_video!.localFile != null) {
          if (!mounted) return;
          setState(() {
            _progress = 'Đang tải video bằng chứng...';
          });
          final ticket = await _videoService.uploadVideo(
            _video!.localFile!,
            purpose: VideoUploadPurpose.returnEvidenceVideo,
          );
          videoUploadToken = ticket.uploadToken;
        }
      }

      if (!mounted) return;

      setState(() {
        _progress = 'Đang gửi yêu cầu trả hàng...';
      });

      await _service.createReturnRequest(
        orderId: widget.orderId,
        reason: _reason.text,
        imageTokens: tokens,
        evidenceVideoUploadToken: videoUploadToken,
      );

      if (!mounted) return;

      _notify(
        'Đã gửi yêu cầu trả hàng. Người bán có 24 giờ để phản hồi trước khi chuyển quản trị viên.',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = VideoMediaService.friendlyErrorMessage(e);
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

  Widget _imageSlot(int index) {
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
                onTap: _busy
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

  Widget _addPhotoSlot() {
    return Material(
      color: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.innerBorder,
        side: const BorderSide(color: AppColors.borderStrong, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _busy ? null : _pickImages,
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
    final slotCount = _images.length + (_images.length < _maxImages ? 1 : 0);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text('Trả hàng đơn #${widget.orderId}')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.infoBg,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.infoBorder),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AppColors.infoText,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Bắt buộc đính kèm ít nhất 1 ảnh (tối đa 5 ảnh) hoặc 1 video ngắn (< 30 giây, ≤ 30 MB). Sau khi gửi, người bán có 24 giờ đồng ý hoặc phản biện trước khi quản trị viên xét duyệt.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.infoText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  RevoSectionCard(
                    title: 'Lý do trả hàng *',
                    icon: Icons.edit_note_outlined,
                    child: TextFormField(
                      controller: _reason,
                      enabled: !_busy,
                      maxLength: 2000,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        hintText:
                            'Mô tả rõ lỗi sản phẩm, tình trạng khi nhận hoặc sự sai khác so với bài đăng...',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        if (value?.trim().isEmpty ?? true) {
                          return 'Vui lòng nhập lý do trả hàng.';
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
                      '0–5 ảnh',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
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
                              return _imageSlot(index);
                            }
                            return _addPhotoSlot();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  RevoSectionCard(
                    title: 'Video mở hộp / bằng chứng (0–1 video)',
                    icon: Icons.videocam_outlined,
                    trailing: const Text(
                      '< 30s · ≤ 30 MB',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                    child: VideoUploadTile(
                      purpose: VideoUploadPurpose.returnEvidenceVideo,
                      value: _video,
                      enabled: !_busy,
                      emptyLabel: 'Chọn video bằng chứng (MP4/MOV/WebM)',
                      helperText:
                          'Có thể gửi chỉ video (không cần ảnh) nếu video thể hiện rõ lỗi sản phẩm.',
                      onChanged: (video) {
                        setState(() {
                          _video = video;
                          _error = null;
                        });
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
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_busy) ...[
                    const SizedBox(height: 14),
                    const LinearProgressIndicator(),
                    if (_progress.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        _progress,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: StickyBottomBar(
          primary: FilledButton.icon(
            onPressed: _busy ? null : _submit,
            icon: const Icon(Icons.send_outlined, size: 18),
            label: Text(_busy ? 'Đang gửi...' : 'Gửi yêu cầu trả hàng'),
          ),
        ),
      ),
    );
  }
}
