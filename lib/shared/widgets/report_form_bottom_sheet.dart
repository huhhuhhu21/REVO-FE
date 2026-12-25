import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/status_badge.dart';
import '../../features/report/models/report_models.dart';
import '../../features/report/services/report_service.dart';
import 'video_media_widgets.dart';

/// Biểu mẫu Bottom Sheet `E01 POST /reports` dùng chung cho:
/// - `ORDER_COMPLAINT`: bắt buộc `content`, tùy chọn `0–5` ảnh `REPORT_EVIDENCE` và `0–1` video `REPORT_EVIDENCE_VIDEO`.
/// - `USER_REPORT`: chấp nhận chỉ nội dung, HOẶC ≥1 ảnh, HOẶC chỉ 1 video (chỉ chặn khi trống cả ba).
class ReportFormBottomSheet extends StatefulWidget {
  final String reportType; // 'USER_REPORT' | 'ORDER_COMPLAINT'
  final int? reportedUserId;
  final String? reportedUserName;
  final int? orderId;

  const ReportFormBottomSheet({
    super.key,
    required this.reportType,
    this.reportedUserId,
    this.reportedUserName,
    this.orderId,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String reportType,
    int? reportedUserId,
    String? reportedUserName,
    int? orderId,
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
      builder: (_) => ReportFormBottomSheet(
        reportType: reportType,
        reportedUserId: reportedUserId,
        reportedUserName: reportedUserName,
        orderId: orderId,
      ),
    );
  }

  @override
  State<ReportFormBottomSheet> createState() => _ReportFormBottomSheetState();
}

class _ReportFormBottomSheetState extends State<ReportFormBottomSheet> {
  static const int _maxImages = 5;
  static const int _maxContentLength = 5000;

  final _service = ReportService();
  final _videoService = VideoMediaService();
  final _picker = ImagePicker();
  final _contentController = TextEditingController();

  final List<XFile> _images = [];
  SelectedVideoData? _video;

  bool _busy = false;
  bool _uncertain = false;
  String? _error;
  String _progress = '';

  bool get _isOrderComplaint => widget.reportType == 'ORDER_COMPLAINT';

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_busy || _uncertain || _images.length >= _maxImages) return;

    setState(() {
      _error = null;
    });

    try {
      final selected = await _picker.pickMultiImage();
      if (!mounted) return;

      for (final image in selected) {
        if (_images.length >= _maxImages) {
          setState(() {
            _error = 'Chỉ được đính kèm tối đa $_maxImages ảnh bằng chứng.';
          });
          break;
        }
        final size = await image.length();
        if (!mounted) return;
        if (size <= 0 || size > 3 * 1024 * 1024) {
          setState(() {
            _error = 'Ảnh ${image.name} không hợp lệ hoặc vượt quá 3 MB.';
          });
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
    }
  }

  Future<void> _submit() async {
    if (_busy || _uncertain) return;

    final text = _contentController.text.trim();
    if (text.length > _maxContentLength) {
      setState(() {
        _error = 'Nội dung không vượt quá $_maxContentLength ký tự.';
      });
      return;
    }

    if (_isOrderComplaint) {
      if (text.isEmpty) {
        setState(() {
          _error = 'Khiếu nại đơn hàng bắt buộc phải có nội dung mô tả.';
        });
        return;
      }
    } else {
      if (text.isEmpty && _images.isEmpty && _video == null) {
        setState(() {
          _error =
              'Báo cáo người dùng cần có nội dung mô tả, hoặc ít nhất 1 ảnh, hoặc 1 video bằng chứng.';
        });
        return;
      }
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
      _progress = 'Đang chuẩn bị dữ liệu...';
    });

    bool submitting = false;

    try {
      final imageTokens = <String>[];
      for (int i = 0; i < _images.length; i++) {
        if (!mounted) return;
        setState(() {
          _progress = 'Đang tải ảnh ${i + 1}/${_images.length}...';
        });
        final token = await _service.uploadEvidence(_images[i]);
        imageTokens.add(token);
      }

      String? videoToken;
      if (_video != null) {
        if (_video!.hasUploadToken) {
          videoToken = _video!.ticket!.uploadToken;
        } else if (_video!.localFile != null) {
          if (!mounted) return;
          setState(() {
            _progress = 'Đang tải video bằng chứng...';
          });
          final ticket = await _videoService.uploadVideo(
            _video!.localFile!,
            purpose: VideoUploadPurpose.reportEvidenceVideo,
          );
          videoToken = ticket.uploadToken;
          if (mounted) {
            _video = SelectedVideoData(
              localFile: _video!.localFile,
              ticket: ticket,
              byteSize: _video!.byteSize,
            );
          }
        }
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
        content: text,
        evidenceUploadTokens: imageTokens,
        evidenceVideoUploadToken: videoToken,
      );

      if (!mounted) return;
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
                  'Vui lòng kiểm tra mục "Báo cáo & khiếu nại của tôi" trước khi gửi lại.'
            : VideoMediaService.friendlyErrorMessage(e);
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

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || _uncertain;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
    final slotCount = _images.length + (_images.length < _maxImages ? 1 : 0);

    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _isOrderComplaint
                            ? Icons.receipt_long_outlined
                            : Icons.flag_outlined,
                        color: AppColors.dangerText,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reportTypeLabel(widget.reportType),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            _isOrderComplaint
                                ? 'Đơn hàng #${widget.orderId}${widget.reportedUserName != null ? ' · ${widget.reportedUserName}' : ''}'
                                : (widget.reportedUserName ??
                                      'Người dùng #${widget.reportedUserId}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.tabularStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: _isOrderComplaint ? 'Khiếu nại' : 'Báo cáo',
                      tone: StatusTone.danger,
                      showDot: false,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _isOrderComplaint
                            ? 'Nội dung khiếu nại (bắt buộc)'
                            : 'Nội dung báo cáo (tùy chọn nếu có ảnh/video)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _contentController,
                        enabled: !disabled,
                        maxLength: _maxContentLength,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: _isOrderComplaint
                              ? 'Mô tả chi tiết vấn đề phát sinh với đơn hàng...'
                              : 'Mô tả hành vi vi phạm hoặc đính kèm ảnh/video chứng cứ...',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            'Ảnh bằng chứng (${_images.length}/$_maxImages)',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Tối đa 3 MB/ảnh',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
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
                                  ),
                                  Positioned(
                                    right: 3,
                                    top: 3,
                                    child: Material(
                                      color: AppColors.textPrimary.withValues(
                                        alpha: 0.72,
                                      ),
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
                                          child: Icon(
                                            Icons.close,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          return Material(
                            color: AppColors.background,
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.innerBorder,
                              side: const BorderSide(
                                color: AppColors.borderStrong,
                                width: 1.1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: disabled ? null : _pickImages,
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 20,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(height: 2),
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
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            'Video bằng chứng (${_video != null ? 1 : 0}/1)',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Tối đa 30s và 30 MB',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      VideoUploadTile(
                        purpose: VideoUploadPurpose.reportEvidenceVideo,
                        value: _video,
                        enabled: !disabled,
                        uploadImmediately: true,
                        onChanged: (next) {
                          setState(() {
                            _video = next;
                          });
                        },
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(11),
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
                                size: 17,
                                color: AppColors.dangerText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.dangerText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_busy) ...[
                        const SizedBox(height: 12),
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
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => Navigator.pop(context),
                          child: const Text('Hủy'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.dangerText,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: disabled ? null : _submit,
                          icon: _busy
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.flag_outlined, size: 18),
                          label: Text(
                            _isOrderComplaint ? 'Gửi khiếu nại' : 'Gửi báo cáo',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
