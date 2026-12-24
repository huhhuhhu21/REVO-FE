import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../features/listing/models/listing_models.dart';

/// Các mục đích upload video hợp lệ theo `API_SPEC_V1.2.md` (`B06b POST /media/videos`).
/// Chat tuyệt đối KHÔNG hỗ trợ upload video.
abstract final class VideoUploadPurpose {
  static const String listingVideo = 'LISTING_VIDEO';
  static const String returnEvidenceVideo = 'RETURN_EVIDENCE_VIDEO';
  static const String reportEvidenceVideo = 'REPORT_EVIDENCE_VIDEO';
}

/// Service upload video qua `B06b POST /media/videos` (MP4/MOV/WebM, `< 30 giây`, `≤ 30 MB`).
class VideoMediaService {
  static const int maxVideoBytes = 30 * 1024 * 1024; // 30 MB
  static const Set<String> allowedExtensions = {'mp4', 'mov', 'webm'};

  final _dio = ApiClient.instance.dio;

  static String? validateLocalFile(XFile file, int byteSize) {
    if (byteSize <= 0) {
      return 'Video không hợp lệ hoặc tệp trống.';
    }
    if (byteSize > maxVideoBytes) {
      return 'Video vượt quá dung lượng cho phép (tối đa 30 MB).';
    }
    final name = file.name.trim().toLowerCase();
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex != -1 && dotIndex < name.length - 1) {
      final ext = name.substring(dotIndex + 1);
      if (!allowedExtensions.contains(ext)) {
        return 'Chỉ hỗ trợ video định dạng MP4, MOV hoặc WebM.';
      }
    }
    return null;
  }

  static String friendlyErrorMessage(Object error) {
    final code = ApiError.code(error);
    final status = ApiError.statusCode(error);
    if (code == 'VIDEO_TOO_LARGE' || status == 413) {
      return 'Video vượt quá dung lượng tối đa 30 MB.';
    }
    if (code == 'VIDEO_TOO_LONG') {
      return 'Video vượt quá thời lượng cho phép (phải dưới 30 giây).';
    }
    if (code == 'INVALID_VIDEO') {
      return 'Video không hợp lệ hoặc định dạng không được hỗ trợ (chỉ nhận MP4/MOV/WebM).';
    }
    return ApiError.message(error);
  }

  Future<UploadTicket> uploadVideo(
    XFile video, {
    required String purpose,
  }) async {
    final size = await video.length();
    final validationError = validateLocalFile(video, size);
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(video.path, filename: video.name),
    });

    final response = await _dio.post(
      '/media/videos',
      queryParameters: {'purpose': purpose},
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 90),
      ),
    );

    return UploadTicket.fromJson(response.data as Map<String, dynamic>);
  }
}

/// Dữ liệu trạng thái của một video đã chọn hoặc đang có sẵn trên server.
@immutable
class SelectedVideoData {
  final String? existingUrl;
  final XFile? localFile;
  final UploadTicket? ticket;
  final int? byteSize;

  const SelectedVideoData({
    this.existingUrl,
    this.localFile,
    this.ticket,
    this.byteSize,
  });

  bool get isExisting => existingUrl != null && localFile == null;

  bool get hasUploadToken =>
      ticket != null && !ticket!.isExpired && ticket!.uploadToken.isNotEmpty;

  String? get playableUrl => ticket?.previewUrl ?? existingUrl;

  String get displayName {
    if (localFile != null && localFile!.name.trim().isNotEmpty) {
      return localFile!.name.trim();
    }
    return 'Video đã đính kèm';
  }

  String get metaLabel {
    final parts = <String>[];
    if (localFile != null) {
      final name = localFile!.name.trim();
      final idx = name.lastIndexOf('.');
      if (idx != -1 && idx < name.length - 1) {
        parts.add(name.substring(idx + 1).toUpperCase());
      }
    }
    if (byteSize != null && byteSize! > 0) {
      final mb = byteSize! / (1024 * 1024);
      parts.add('${mb.toStringAsFixed(1)} MB');
    }
    if (parts.isEmpty) {
      return 'Chạm để xem trước · < 30 giây';
    }
    return parts.join(' · ');
  }
}

/// Widget chọn, upload (tùy chọn ngay lập tức qua `B06b`), xem trước, thay và gỡ video.
class VideoUploadTile extends StatefulWidget {
  final String purpose;
  final SelectedVideoData? value;
  final ValueChanged<SelectedVideoData?> onChanged;
  final bool enabled;
  final bool uploadImmediately;
  final String emptyLabel;
  final String? helperText;

  const VideoUploadTile({
    super.key,
    required this.purpose,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.uploadImmediately = true,
    this.emptyLabel = 'Thêm video ngắn (MP4/MOV/WebM · < 30s)',
    this.helperText,
  });

  @override
  State<VideoUploadTile> createState() => _VideoUploadTileState();
}

class _VideoUploadTileState extends State<VideoUploadTile> {
  final _picker = ImagePicker();
  final _service = VideoMediaService();

  bool _uploading = false;
  String? _error;

  Future<void> _pickAndMaybeUpload() async {
    if (!widget.enabled || _uploading) return;

    setState(() {
      _error = null;
    });

    try {
      final picked = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 30),
      );
      if (picked == null || !mounted) return;

      final size = await picked.length();
      if (!mounted) return;

      final localError = VideoMediaService.validateLocalFile(picked, size);
      if (localError != null) {
        setState(() {
          _error = localError;
        });
        return;
      }

      if (!widget.uploadImmediately) {
        widget.onChanged(SelectedVideoData(localFile: picked, byteSize: size));
        return;
      }

      setState(() {
        _uploading = true;
      });

      final ticket = await _service.uploadVideo(
        picked,
        purpose: widget.purpose,
      );

      if (!mounted) return;

      widget.onChanged(
        SelectedVideoData(
          localFile: picked,
          ticket: ticket,
          byteSize: size,
        ),
      );
    } on ArgumentError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message?.toString() ?? 'Video không hợp lệ.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = VideoMediaService.friendlyErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
        });
      }
    }
  }

  void _openPreview() {
    final data = widget.value;
    if (data == null) return;
    VideoPlayerDialog.show(
      context,
      title: data.displayName,
      localFile: data.localFile != null ? File(data.localFile!.path) : null,
      videoUrl: data.playableUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_uploading)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: AppRadius.innerBorder,
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Đang tải lên và kiểm tra video (< 30 giây, ≤ 30 MB)...',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (data != null)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: AppRadius.innerBorder,
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _openPreview,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.successBorder),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.play_circle_fill,
                          size: 26,
                          color: AppColors.primary,
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Xem',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.metaLabel,
                        style: AppTheme.tabularStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 32,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: Size.zero,
                      textStyle: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: widget.enabled ? _pickAndMaybeUpload : null,
                    child: const Text('Thay'),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 32,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.dangerText,
                      side: const BorderSide(color: AppColors.dangerBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: Size.zero,
                      textStyle: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: widget.enabled
                        ? () {
                            setState(() {
                              _error = null;
                            });
                            widget.onChanged(null);
                          }
                        : null,
                    child: const Text('Gỡ'),
                  ),
                ),
              ],
            ),
          )
        else
          Material(
            color: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.innerBorder,
              side: const BorderSide(color: AppColors.borderStrong, width: 1.1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.enabled ? _pickAndMaybeUpload : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 13,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.video_call_outlined,
                      size: 20,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.emptyLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (widget.helperText != null && widget.helperText!.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            widget.helperText!,
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.dangerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.dangerBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 16,
                  color: AppColors.dangerText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.dangerText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Thẻ gọn hiển thị video từ Presigned URL (bấm mở [VideoPlayerDialog]).
class VideoPreviewCard extends StatelessWidget {
  final String videoUrl;
  final String label;
  final String? subtitle;
  final bool compact;

  const VideoPreviewCard({
    super.key,
    required this.videoUrl,
    this.label = 'Video bằng chứng',
    this.subtitle,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Material(
        color: AppColors.primarySoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.successBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => VideoPlayerDialog.show(
            context,
            title: label,
            videoUrl: videoUrl,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.play_circle_fill,
                  size: 17,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: AppColors.primarySoft,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.innerBorder,
        side: const BorderSide(color: AppColors.successBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => VideoPlayerDialog.show(
          context,
          title: label,
          videoUrl: videoUrl,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    Text(
                      subtitle ?? 'Chạm để phát video (Presigned URL)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.open_in_new,
                size: 17,
                color: AppColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog phát video từ tệp cục bộ hoặc Presigned URL 30 phút bằng `video_player`.
class VideoPlayerDialog extends StatefulWidget {
  final String title;
  final File? localFile;
  final String? videoUrl;

  const VideoPlayerDialog({
    super.key,
    required this.title,
    this.localFile,
    this.videoUrl,
  });

  static Future<void> show(
    BuildContext context, {
    required String title,
    File? localFile,
    String? videoUrl,
  }) {
    return showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => VideoPlayerDialog(
        title: title,
        localFile: localFile,
        videoUrl: videoUrl,
      ),
    );
  }

  @override
  State<VideoPlayerDialog> createState() => _VideoPlayerDialogState();
}

class _VideoPlayerDialogState extends State<VideoPlayerDialog> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    await _controller?.dispose();
    _controller = null;

    try {
      final VideoPlayerController controller;
      if (widget.localFile != null) {
        controller = VideoPlayerController.file(widget.localFile!);
      } else if (widget.videoUrl != null && widget.videoUrl!.trim().isNotEmpty) {
        controller = VideoPlayerController.networkUrl(
          Uri.parse(widget.videoUrl!.trim()),
        );
      } else {
        throw StateError('Không có nguồn video hợp lệ.');
      }

      _controller = controller;
      await controller.initialize();
      controller.addListener(_onPlayerUpdate);
      await controller.play();

      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Không thể phát video. Liên kết có thể đã hết hạn hoặc định dạng không tương thích.';
      });
    }
  }

  void _onPlayerUpdate() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onPlayerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  String _fmtDuration(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 3599);
    final mins = totalSec ~/ 60;
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final initialized = controller?.value.isInitialized == true;
    final isPlaying = controller?.value.isPlaying == true;
    final pos = controller?.value.position ?? Duration.zero;
    final dur = controller?.value.duration ?? Duration.zero;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.dialog),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.videocam_outlined,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Container(
              color: Colors.black,
              constraints: const BoxConstraints(minHeight: 220, maxHeight: 420),
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_off_outlined,
                              size: 40,
                              color: Colors.white70,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                              ),
                              onPressed: _initPlayer,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      )
                    : initialized
                    ? AspectRatio(
                        aspectRatio: controller!.value.aspectRatio > 0
                            ? controller.value.aspectRatio
                            : 16 / 9,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(controller),
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (isPlaying) {
                                    controller.pause();
                                  } else {
                                    if (pos >= dur && dur > Duration.zero) {
                                      controller.seekTo(Duration.zero);
                                    }
                                    controller.play();
                                  }
                                },
                                child: AnimatedOpacity(
                                  opacity: isPlaying ? 0.0 : 1.0,
                                  duration: const Duration(milliseconds: 150),
                                  child: Center(
                                    child: Container(
                                      width: 54,
                                      height: 54,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.6,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 34,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            if (initialized && controller != null)
              Container(
                color: AppColors.surface,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    VideoProgressIndicator(
                      controller,
                      allowScrubbing: true,
                      colors: const VideoProgressColors(
                        playedColor: AppColors.primary,
                        bufferedColor: AppColors.borderStrong,
                        backgroundColor: AppColors.border,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            if (isPlaying) {
                              controller.pause();
                            } else {
                              if (pos >= dur && dur > Duration.zero) {
                                controller.seekTo(Duration.zero);
                              }
                              controller.play();
                            }
                          },
                          icon: Icon(
                            isPlaying ? Icons.pause : Icons.play_arrow,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          '${_fmtDuration(pos)} / ${_fmtDuration(dur)}',
                          style: AppTheme.tabularStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Đóng'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
