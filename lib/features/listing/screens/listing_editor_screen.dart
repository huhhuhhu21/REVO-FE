import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/thousands_dot_formatter.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../../location/models/location_models.dart';
import '../../location/services/location_service.dart';
import '../../location/widgets/ward_picker_field.dart';
import '../../profile/services/profile_service.dart';
import '../models/listing_models.dart';
import '../services/listing_service.dart';
import '../widgets/listing_card.dart';

class _EditorImage {
  final ListingImage? existing;
  final XFile? local;
  UploadTicket? ticket;

  _EditorImage.existing(ListingImage image) : existing = image, local = null;

  _EditorImage.local(XFile file) : existing = null, local = file;
}

class ListingEditorScreen extends StatefulWidget {
  final Listing? listing;

  const ListingEditorScreen({super.key, this.listing});

  @override
  State<ListingEditorScreen> createState() => _ListingEditorScreenState();
}

class _ListingEditorScreenState extends State<ListingEditorScreen> {
  static const List<(String, String)> _usedGrades = [
    ('LIKE_NEW', 'Như mới'),
    ('GOOD', 'Tốt'),
    ('FAIR', 'Khá'),
    ('HEAVILY_USED', 'Đã dùng nhiều'),
  ];

  final _formKey = GlobalKey<FormState>();
  final _service = ListingService();
  final _videoService = VideoMediaService();
  final _profileService = ProfileService();
  final _locationService = LocationService();
  final _picker = ImagePicker();

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _brand = TextEditingController();
  final _includedAccessories = TextEditingController();
  final _knownDefects = TextEditingController();
  final _pickupAddressLine = TextEditingController();

  final List<_EditorImage> _images = [];
  SelectedVideoData? _video;
  bool _hadOriginalVideo = false;
  bool _videoChanged = false;

  List<ProductCategory> _categories = [];
  List<ServiceWard> _wards = [];
  List<String> _aiWarnings = [];

  Map<String, dynamic> _originalValues = {};

  int? _categoryId;
  String _condition = 'USED';
  String _conditionGrade = 'GOOD';
  String _warrantyType = 'NONE';
  String? _warrantyUntil; // yyyy-MM-dd
  bool _hasDefects = false;
  bool _allowNegotiation = true;

  String _selectedProvince = kHcmProvince;
  String? _selectedWard;

  bool _loading = true;
  bool _busy = false;
  bool _ready = false;
  bool _saveUncertain = false;
  bool _confirmingExit = false;

  String? _error;
  String? _aiError;
  String _progress = '';

  bool get _isEditing => widget.listing != null;

  @override
  void initState() {
    super.initState();

    final listing = widget.listing;

    if (listing != null) {
      _title.text = listing.title;
      _description.text = listing.description ?? '';
      _price.text = ThousandsDotInputFormatter.formatInt(listing.listedPrice);
      _brand.text = listing.brand ?? '';
      _includedAccessories.text = listing.includedAccessories ?? '';
      _knownDefects.text = listing.knownDefects ?? '';
      _pickupAddressLine.text = listing.pickupAddressLine ?? '';
      _selectedProvince = listing.province;
      _selectedWard = listing.ward;
      _categoryId = listing.category.id;
      _condition = listing.itemCondition;
      _conditionGrade =
          listing.conditionGrade ??
          (listing.itemCondition == 'NEW' ? 'UNOPENED' : 'GOOD');
      _warrantyType = listing.warrantyType;
      _warrantyUntil = listing.warrantyType == 'NONE'
          ? null
          : listing.warrantyUntil;
      _hasDefects = listing.hasDefects;
      _allowNegotiation = listing.allowNegotiation;

      _images.addAll(listing.images.map(_EditorImage.existing));
      if (listing.videoUrl != null && listing.videoUrl!.trim().isNotEmpty) {
        _video = SelectedVideoData(existingUrl: listing.videoUrl!.trim());
        _hadOriginalVideo = true;
      }
    }

    _originalValues = _formValues();

    _initialize();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _brand.dispose();
    _includedAccessories.dispose();
    _knownDefects.dispose();
    _pickupAddressLine.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
      _ready = false;
    });

    try {
      final profile = await _profileService.getMyProfile();

      if (!mounted) return;

      if (profile.isRestricted) {
        setState(() {
          _error =
              'Tài khoản của bạn đã bị hạn chế nên không thể đăng hoặc chỉnh sửa bài đăng.';
        });
        return;
      }

      if (profile.isAdmin || profile.status != 'ACTIVE') {
        setState(() {
          _error = 'Tài khoản không đủ quyền đăng hoặc sửa bài.';
        });
        return;
      }

      if (!profile.emailVerified) {
        setState(() {
          _error = 'Bạn cần xác minh email trước khi đăng bán.';
        });
        return;
      }

      if (!profile.phoneVerified || !profile.hasPhone) {
        setState(() {
          _error =
              'Vui lòng xác minh số điện thoại trước khi đăng bán.';
        });
        return;
      }

      if (_isEditing && widget.listing!.canEdit != true) {
        setState(() {
          _error =
              widget.listing!.lockReason ??
              'Bài đăng hiện không thể chỉnh sửa.';
        });
        return;
      }

      final categories = await _service.getCategories();

      List<ServiceWard> wards = [];
      try {
        final wardList = await _locationService.getWards();
        wards = wardList.items;
      } catch (_) {
        // Cho phép tải lại danh sách phường/xã khi mở bộ chọn.
      }

      if (!mounted) return;

      final oldCategory = widget.listing?.category;

      if (oldCategory != null &&
          !categories.any((c) => c.id == oldCategory.id)) {
        categories.add(oldCategory);
      }

      setState(() {
        _categories = categories;
        _wards = wards;

        if (!_isEditing) {
          _selectedProvince = kHcmProvince;
          final profileAddress = profile.addressLine?.trim();
          if (profileAddress != null && profileAddress.isNotEmpty) {
            _pickupAddressLine.text = profileAddress;
          }
          final profileWard = profile.ward?.trim();
          if (profileWard != null && profileWard.isNotEmpty) {
            final matched = wards.where(
              (w) => w.name.toLowerCase() == profileWard.toLowerCase(),
            );
            if (matched.isNotEmpty) {
              _selectedWard = matched.first.name;
            } else if (wards.isEmpty && profile.province == kHcmProvince) {
              _selectedWard = profileWard;
            }
          }
        }

        _originalValues = _formValues();
        _ready = true;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  String? _nullable(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Map<String, dynamic> _formValues() {
    final effectiveGrade = _condition == 'NEW' ? 'UNOPENED' : _conditionGrade;
    final effectiveWarrantyUntil = _warrantyType == 'NONE'
        ? null
        : _warrantyUntil;
    final effectiveKnownDefects = _hasDefects
        ? _nullable(_knownDefects.text)
        : null;

    return {
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'listedPrice': ThousandsDotInputFormatter.parse(_price.text),
      'categoryId': _categoryId,
      'itemCondition': _condition,
      'conditionGrade': effectiveGrade,
      'brand': _nullable(_brand.text),
      'warrantyType': _warrantyType,
      'warrantyUntil': effectiveWarrantyUntil,
      'includedAccessories': _nullable(_includedAccessories.text),
      'hasDefects': _hasDefects,
      'knownDefects': effectiveKnownDefects,
      'allowNegotiation': _allowNegotiation,
      'province': _selectedProvince,
      'ward': _selectedWard?.trim() ?? '',
      'pickupAddressLine': _pickupAddressLine.text.trim(),
    };
  }

  bool get _imagesChanged {
    final original = widget.listing?.images ?? [];

    if (original.length != _images.length) {
      return true;
    }

    for (int i = 0; i < original.length; i++) {
      if (_images[i].existing?.id != original[i].id) {
        return true;
      }
    }

    return false;
  }

  bool get _hasChanges {
    final values = _formValues();

    return _imagesChanged ||
        _videoChanged ||
        values.entries.any(
          (entry) => _originalValues[entry.key] != entry.value,
        );
  }

  Future<void> _leave() async {
    if (_busy || _confirmingExit) return;

    if (!_hasChanges) {
      Navigator.pop(context, false);
      return;
    }

    _confirmingExit = true;

    try {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Hủy thay đổi?',
        message: 'Bạn có chắc chắn muốn rời khỏi mà không lưu thay đổi không?',
        cancelText: 'Ở lại',
        confirmText: 'Rời khỏi',
      );

      if (confirmed && mounted) {
        Navigator.pop(context, false);
      }
    } finally {
      _confirmingExit = false;
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _setCondition(String next) {
    setState(() {
      _condition = next;
      if (next == 'NEW') {
        _conditionGrade = 'UNOPENED';
      } else if (_conditionGrade == 'UNOPENED') {
        _conditionGrade = 'GOOD';
      }
    });
  }

  void _setWarrantyType(String next) {
    setState(() {
      _warrantyType = next;
      if (next == 'NONE') {
        _warrantyUntil = null;
      }
    });
  }

  Future<void> _pickWarrantyDate() async {
    final utcToday = DateTime.now().toUtc();
    final minDate = DateTime(utcToday.year, utcToday.month, utcToday.day);
    final existing = _warrantyUntil != null
        ? DateTime.tryParse(_warrantyUntil!)
        : null;
    final initial = (existing != null && !existing.isBefore(minDate))
        ? existing
        : minDate.add(const Duration(days: 180));

    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: initial,
      firstDate: minDate,
      lastDate: DateTime(minDate.year + 10, 12, 31),
    );

    if (picked == null || !mounted) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() {
      _warrantyUntil = '${picked.year}-${two(picked.month)}-${two(picked.day)}';
    });
  }

  Future<void> _pickImages() async {
    if (_busy || _images.length >= 8) return;

    setState(() {
      _busy = true;
      _progress = 'Đang chọn ảnh...';
      _error = null;
    });

    try {
      final selected = await _picker.pickMultiImage();

      if (!mounted) return;

      final accepted = <_EditorImage>[];

      for (final image in selected) {
        if (_images.length + accepted.length >= 8) {
          _showMessage('Chỉ được chọn tối đa 8 ảnh.');
          break;
        }

        final size = await image.length();

        if (!mounted) return;

        if (size <= 0 || size > 3 * 1024 * 1024) {
          _showMessage('Ảnh ${image.name} không hợp lệ hoặc vượt quá 3 MB.');
          continue;
        }

        accepted.add(_EditorImage.local(image));
      }

      if (!mounted) return;

      setState(() {
        _images.addAll(accepted);
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Không thể chọn ảnh. Vui lòng thử lại.';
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

  Future<void> _uploadNewImages() async {
    final pending = _images
        .where(
          (image) =>
              image.local != null &&
              (image.ticket == null || image.ticket!.isExpired),
        )
        .toList();

    for (int i = 0; i < pending.length; i++) {
      if (!mounted) return;

      setState(() {
        _progress = 'Đang tải ảnh ${i + 1}/${pending.length}...';
      });

      pending[i].ticket = await _service.uploadImage(pending[i].local!);
    }
  }

  Future<String?> _ensureVideoTokenIfChanged() async {
    final video = _video;
    if (video == null) return null;
    if (video.isExisting) return null;
    if (video.hasUploadToken) return video.ticket!.uploadToken;
    if (video.localFile == null) return null;

    if (!mounted) return null;
    setState(() {
      _progress = 'Đang tải video sản phẩm...';
    });

    final ticket = await _videoService.uploadVideo(
      video.localFile!,
      purpose: VideoUploadPurpose.listingVideo,
    );

    if (mounted) {
      _video = SelectedVideoData(
        localFile: video.localFile,
        ticket: ticket,
        byteSize: video.byteSize,
      );
    }
    return ticket.uploadToken;
  }

  List<Map<String, dynamic>> _imagePayload() {
    return List.generate(_images.length, (index) {
      final image = _images[index];

      return {
        if (image.existing != null)
          'imageId': image.existing!.id
        else
          'uploadToken': image.ticket!.uploadToken,
        'sortOrder': index + 1,
      };
    });
  }

  Future<void> _suggest() async {
    if (_busy || _saveUncertain) return;

    final description = _description.text.trim();

    if (description.isEmpty && _images.isEmpty) {
      _showMessage('Hãy chọn ảnh hoặc nhập mô tả trước khi dùng Revo AI.');
      return;
    }

    FocusScope.of(context).unfocus();

    final oldIds =
        widget.listing?.images.map((image) => image.id).toSet() ?? <int>{};

    final retainedIds = _images
        .where((image) => image.existing != null)
        .map((image) => image.existing!.id)
        .toSet();

    final allOldRetained =
        oldIds.length == retainedIds.length && oldIds.containsAll(retainedIds);

    final includeOldImages = _isEditing && allOldRetained;

    final hasLocalImages = _images.any((image) => image.local != null);

    if (!includeOldImages && !hasLocalImages && description.isEmpty) {
      _showMessage('Hãy nhập mô tả hoặc thêm ảnh mới để AI gợi ý.');
      return;
    }

    setState(() {
      _busy = true;
      _progress = 'Đang chuẩn bị dữ liệu cho AI...';
      _error = null;
      _aiError = null;
      _aiWarnings = [];
    });

    bool dialogOpen = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: AppColors.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.dialog),
            side: const BorderSide(color: AppColors.border),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Revo AI đang phân tích...',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Vui lòng đợi một chút',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      dialogOpen = false;
    });

    try {
      await _uploadNewImages();

      if (!mounted) return;

      setState(() {
        _progress = 'AI đang phân tích sản phẩm...';
      });

      // Lưu ý: KHÔNG gửi video lên B13 AI.
      final tokens = _images
          .where((image) => image.local != null)
          .map((image) => image.ticket!.uploadToken)
          .toList();

      final result = await _service.suggest(
        description: description,
        imageTokens: tokens,
        listingId: includeOldImages ? widget.listing!.id : null,
      );

      if (!mounted) return;

      final category = result.suggestedCategory;
      final validCategory =
          category != null &&
          _categories.any(
            (item) => item.id == category.id && item.status != 'INACTIVE',
          );

      final suggestedPrice = result.listedPrice;
      final validPrice = suggestedPrice != null && suggestedPrice > 0;
      final validCondition =
          result.itemCondition == 'NEW' || result.itemCondition == 'USED';

      setState(() {
        // 1. Tiêu đề
        if (result.suggestedTitle.trim().isNotEmpty) {
          _title.text = result.suggestedTitle.trim();
        }
        // 2. Danh mục
        if (validCategory) {
          _categoryId = category.id;
        }
        // 3. Giá niêm yết
        if (validPrice) {
          _price.text = ThousandsDotInputFormatter.formatInt(suggestedPrice);
        }
        // 4. Phân loại tình trạng (NEW / USED)
        if (validCondition) {
          _condition = result.itemCondition!;
          if (_condition == 'NEW') {
            _conditionGrade = 'UNOPENED';
          } else if (_conditionGrade == 'UNOPENED') {
            _conditionGrade = 'GOOD';
          }
        }
        // 5. Mức độ mới (ràng buộc chéo với itemCondition)
        final grade = result.conditionGrade?.trim().toUpperCase();
        if (grade != null && grade.isNotEmpty) {
          if (_condition == 'NEW' && grade == 'UNOPENED') {
            _conditionGrade = 'UNOPENED';
          } else if (_condition == 'USED' &&
              const {
                'LIKE_NEW',
                'GOOD',
                'FAIR',
                'HEAVILY_USED',
              }.contains(grade)) {
            _conditionGrade = grade;
          }
        }
        // 6. Thương hiệu
        if (result.brand != null && result.brand!.trim().isNotEmpty) {
          _brand.text = result.brand!.trim();
        }
        // 7 & 8. Bảo hành & Hạn bảo hành
        final wType = result.warrantyType?.trim().toUpperCase();
        if (wType != null &&
            const {'NONE', 'MANUFACTURER', 'SHOP'}.contains(wType)) {
          _warrantyType = wType;
          if (wType == 'NONE') {
            _warrantyUntil = null;
          }
        }
        if (_warrantyType != 'NONE' &&
            result.warrantyUntil != null &&
            result.warrantyUntil!.trim().isNotEmpty) {
          _warrantyUntil = result.warrantyUntil!.trim();
        }
        // 9. Phụ kiện đi kèm
        if (result.includedAccessories != null &&
            result.includedAccessories!.trim().isNotEmpty) {
          _includedAccessories.text = result.includedAccessories!.trim();
        }
        // 10 & 11. Có lỗi & Mô tả lỗi
        if (result.hasDefects != null) {
          _hasDefects = result.hasDefects!;
          if (!_hasDefects) {
            _knownDefects.clear();
          }
        }
        if (_hasDefects &&
            result.knownDefects != null &&
            result.knownDefects!.trim().isNotEmpty) {
          _knownDefects.text = result.knownDefects!.trim();
        }
        // 12. Cho phép trả giá
        if (result.allowNegotiation != null) {
          _allowNegotiation = result.allowNegotiation!;
        }

        _aiWarnings = result.warnings
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      });
      _showMessage('Đã áp dụng gợi ý từ Revo AI.');
    } catch (e) {
      if (!mounted) return;

      final isTimeout =
          e is DioException &&
          (e.type == DioExceptionType.receiveTimeout ||
              e.type == DioExceptionType.connectionTimeout ||
              e.type == DioExceptionType.sendTimeout);
      final errorText = isTimeout
          ? 'Revo AI phản hồi quá thời gian. Vui lòng thử lại hoặc nhập thông tin thủ công.'
          : '${ApiError.message(e)} Bạn vẫn có thể nhập thông tin thủ công.';

      setState(() {
        _aiError = errorText;
      });

      if (dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: false).pop();
        dialogOpen = false;
      }

      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(errorText),
              duration: const Duration(seconds: 4),
            ),
          );
      }
    } finally {
      if (dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: false).pop();
        dialogOpen = false;
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Future<void> _save() async {
    if (_busy || _saveUncertain) return;

    if (!_formKey.currentState!.validate()) return;

    if (_images.isEmpty) {
      _showMessage('Vui lòng chọn ít nhất một ảnh.');
      return;
    }

    if (_hasDefects && _knownDefects.text.trim().isEmpty) {
      _showMessage('Vui lòng mô tả rõ lỗi / trầy xước của sản phẩm.');
      return;
    }

    if (_isEditing && !_hasChanges) {
      _showMessage('Bạn chưa thay đổi thông tin.');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
      _progress = 'Đang chuẩn bị bài đăng...';
    });

    bool submitting = false;

    try {
      await _uploadNewImages();
      final videoToken = await _ensureVideoTokenIfChanged();

      if (!mounted) return;

      final data = _formValues();

      if (_isEditing) {
        final locationChanged =
            data['province'] != _originalValues['province'] ||
            data['ward'] != _originalValues['ward'] ||
            data['pickupAddressLine'] != _originalValues['pickupAddressLine'];
        final conditionChanged =
            data['itemCondition'] != _originalValues['itemCondition'] ||
            data['conditionGrade'] != _originalValues['conditionGrade'];
        final warrantyChanged =
            data['warrantyType'] != _originalValues['warrantyType'] ||
            data['warrantyUntil'] != _originalValues['warrantyUntil'];
        final defectsChanged =
            data['hasDefects'] != _originalValues['hasDefects'] ||
            data['knownDefects'] != _originalValues['knownDefects'];

        data.removeWhere((key, value) => value == _originalValues[key]);

        if (locationChanged) {
          data['province'] = _selectedProvince;
          data['ward'] = _selectedWard?.trim() ?? '';
          data['pickupAddressLine'] = _pickupAddressLine.text.trim();
        }
        if (conditionChanged) {
          data['itemCondition'] = _condition;
          data['conditionGrade'] = _condition == 'NEW'
              ? 'UNOPENED'
              : _conditionGrade;
        }
        if (warrantyChanged) {
          data['warrantyType'] = _warrantyType;
          data['warrantyUntil'] = _warrantyType == 'NONE'
              ? null
              : _warrantyUntil;
        }
        if (defectsChanged) {
          data['hasDefects'] = _hasDefects;
          data['knownDefects'] = _hasDefects
              ? _nullable(_knownDefects.text)
              : null;
        }

        if (_imagesChanged) {
          data['images'] = _imagePayload();
        }

        // B08 quy ước videoUploadToken: bỏ qua để giữ nguyên, gửi null để gỡ, gửi token để thay.
        if (_videoChanged) {
          if (_video == null && _hadOriginalVideo) {
            data['videoUploadToken'] = null;
          } else if (videoToken != null && videoToken.isNotEmpty) {
            data['videoUploadToken'] = videoToken;
          }
        }
      } else {
        data['images'] = _imagePayload();
        if (videoToken != null && videoToken.isNotEmpty) {
          data['videoUploadToken'] = videoToken;
        }
      }

      setState(() {
        _progress = 'Đang lưu bài đăng...';
      });

      submitting = true;

      if (_isEditing) {
        await _service.updateListing(widget.listing!.id, data);
      } else {
        await _service.createListing(data);
      }

      if (!mounted) return;

      _showMessage(
        _isEditing ? 'Cập nhật bài đăng thành công.' : 'Đăng bán thành công.',
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      final status = e is DioException ? e.response?.statusCode : null;

      final definitiveClientError =
          status != null && status >= 400 && status < 500 && status != 408;

      final uncertain = submitting && !definitiveClientError;

      setState(() {
        _saveUncertain = uncertain;

        _error = uncertain
            ? 'Chưa xác định được kết quả lưu bài. '
                  'Hãy quay lại danh sách bài đăng để kiểm tra '
                  'trước khi thực hiện lại.'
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

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required String hint,
    required TextEditingController controller,
    required int maxLength,
    bool price = false,
    bool requiredField = true,
    int lines = 1,
    double bottomSpacing = 14,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          TextFormField(
            controller: controller,
            enabled: !_busy && !_saveUncertain,
            maxLength: price ? 23 : maxLength,
            maxLines: lines,
            keyboardType: price ? TextInputType.number : TextInputType.text,
            inputFormatters: price ? [ThousandsDotInputFormatter()] : null,
            style: price
                ? AppTheme.tabularStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  )
                : const TextStyle(fontSize: 14, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: hint,
              suffixText: price ? 'đ' : null,
              suffixStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
              counterText: lines > 1 ? null : '',
              alignLabelWithHint: lines > 1,
            ),
            validator: (value) {
              final text = value?.trim() ?? '';

              if (requiredField && text.isEmpty) {
                return 'Vui lòng nhập $label.';
              }

              if (price && text.isNotEmpty) {
                final amount = ThousandsDotInputFormatter.parse(text);
                if (amount == null || amount <= 0) {
                  return 'Giá phải là số nguyên dương.';
                }
              }

              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _imageSlot(int index, bool disabled) {
    final image = _images[index];
    final isCover = index == 0;

    return GestureDetector(
      onTap: disabled || isCover
          ? null
          : () {
              setState(() {
                final item = _images.removeAt(index);
                _images.insert(0, item);
              });
              _showMessage('Đã đặt làm ảnh bìa.');
            },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: AppRadius.innerBorder,
          border: Border.all(
            color: isCover ? AppColors.primary : AppColors.border,
            width: isCover ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image.local != null
                ? Image.file(
                    File(image.local!.path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.textMuted,
                      ),
                    ),
                  )
                : ListingPhoto(url: image.existing!.url),
            if (isCover)
              Positioned(
                left: 4,
                right: 4,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text(
                    'Ảnh bìa',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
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

  Widget _optionButton({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: selected ? AppColors.primarySoft : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _editor() {
    final disabled = _busy || _saveUncertain;
    final slotCount = _images.length + (_images.length < 8 ? 1 : 0);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Khối 1: Ảnh (1–8) + Video (0–1)
            RevoSectionCard(
              title: 'Hình ảnh (${_images.length}/8)',
              icon: Icons.photo_library_outlined,
              trailing: const Text(
                'Tối đa 3 MB/ảnh',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Ảnh đầu tiên là ảnh bìa. Chạm vào ảnh khác để đổi làm ảnh bìa.',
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
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1),
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.videocam_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Video sản phẩm (${_video != null ? 1 : 0}/1)',
                        style: const TextStyle(
                          fontSize: 13.5,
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
                    purpose: VideoUploadPurpose.listingVideo,
                    value: _video,
                    enabled: !disabled,
                    uploadImmediately: true,
                    onChanged: (next) {
                      setState(() {
                        _video = next;
                        _videoChanged = true;
                      });
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Khối 2: Mô tả + Revo AI (12 trường, không gửi video)
            RevoSectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                    label: 'Mô tả sản phẩm',
                    hint:
                        'Mô tả tình trạng, thương hiệu, bảo hành, phụ kiện, vết trầy xước...',
                    controller: _description,
                    maxLength: 2000,
                    lines: 4,
                    bottomSpacing: 12,
                  ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.successBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  size: 19,
                                  color: AppColors.primary,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Revo AI',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                            OutlinedButton(
                              onPressed: disabled ? null : _suggest,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: AppColors.surface,
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: const Text('Gợi ý'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Phân tích ảnh & mô tả để gợi ý tiêu đề và tự động điền các thông tin liên quan.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        if (_aiError != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: AppColors.dangerBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppColors.dangerBorder,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  size: 16,
                                  color: AppColors.dangerText,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _aiError!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.dangerText,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_aiWarnings.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: AppColors.warningBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppColors.warningBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Lưu ý từ Revo AI',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.warningText,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          _aiWarnings = [];
                                        });
                                      },
                                      child: const Text(
                                        'Ẩn',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.warningText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                for (final warning in _aiWarnings)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '• $warning',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.warningText,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Khối 3: Thông tin cơ bản & Thương lượng giá
            RevoSectionCard(
              title: 'Thông tin sản phẩm',
              icon: Icons.inventory_2_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                    label: 'Tiêu đề sản phẩm',
                    hint: 'VD: MacBook Air M1 8GB/256GB Xám',
                    controller: _title,
                    maxLength: 100,
                  ),
                  _fieldLabel('Danh mục'),
                  DropdownButtonFormField<int>(
                    key: ValueKey('category-$_categoryId'),
                    initialValue: _categoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      hintText: 'Chọn danh mục sản phẩm',
                    ),
                    items: _categories.map((category) {
                      final inactive = category.status == 'INACTIVE';

                      return DropdownMenuItem(
                        value: category.id,
                        enabled: !inactive,
                        child: Text(
                          inactive
                              ? '${category.name} (Ngừng sử dụng)'
                              : category.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: disabled
                        ? null
                        : (value) {
                            setState(() {
                              _categoryId = value;
                            });
                          },
                    validator: (value) {
                      return value == null ? 'Vui lòng chọn danh mục.' : null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _field(
                    label: 'Thương hiệu (tùy chọn)',
                    hint: 'VD: Apple, Sony, Dell...',
                    controller: _brand,
                    maxLength: 80,
                    requiredField: false,
                  ),
                  _field(
                    label: 'Giá niêm yết',
                    hint: 'Nhập giá bán',
                    controller: _price,
                    maxLength: 19,
                    price: true,
                    bottomSpacing: 8,
                  ),
                  const Divider(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Cho phép trả giá',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              _allowNegotiation
                                  ? 'Người mua có thể đề xuất giá thấp hơn'
                                  : 'Chỉ bán đúng giá niêm yết',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _allowNegotiation,
                        onChanged: disabled
                            ? null
                            : (val) {
                                setState(() {
                                  _allowNegotiation = val;
                                });
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Khối 4: Chi tiết tình trạng (đủ 8 trường với ràng buộc chéo)
            RevoSectionCard(
              title: 'Chi tiết tình trạng',
              icon: Icons.tune,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel('Phân loại tình trạng'),
                  Row(
                    children: [
                      Expanded(
                        child: _optionButton(
                          label: 'Đã qua sử dụng',
                          selected: _condition == 'USED',
                          onTap: disabled ? null : () => _setCondition('USED'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _optionButton(
                          label: 'Mới',
                          selected: _condition == 'NEW',
                          onTap: disabled ? null : () => _setCondition('NEW'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel('Mức độ mới'),
                  if (_condition == 'NEW')
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.primary,
                          width: 1.25,
                        ),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Nguyên seal · Chưa khui hộp',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.check_circle,
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    )
                  else
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 3.4,
                      children: [
                        for (final (code, label) in _usedGrades)
                          _optionButton(
                            label: label,
                            selected: _conditionGrade == code,
                            onTap: disabled
                                ? null
                                : () {
                                    setState(() {
                                      _conditionGrade = code;
                                    });
                                  },
                          ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  _fieldLabel('Bảo hành'),
                  Row(
                    children: [
                      Expanded(
                        child: _optionButton(
                          label: 'Không',
                          selected: _warrantyType == 'NONE',
                          onTap: disabled
                              ? null
                              : () => _setWarrantyType('NONE'),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: _optionButton(
                          label: 'Hãng',
                          selected: _warrantyType == 'MANUFACTURER',
                          onTap: disabled
                              ? null
                              : () => _setWarrantyType('MANUFACTURER'),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: _optionButton(
                          label: 'Cửa hàng',
                          selected: _warrantyType == 'SHOP',
                          onTap: disabled
                              ? null
                              : () => _setWarrantyType('SHOP'),
                        ),
                      ),
                    ],
                  ),
                  if (_warrantyType != 'NONE') ...[
                    const SizedBox(height: 14),
                    _fieldLabel('Bảo hành đến ngày (tùy chọn)'),
                    InkWell(
                      onTap: disabled ? null : _pickWarrantyDate,
                      borderRadius: AppRadius.inputBorder,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.calendar_today_outlined),
                          suffixIcon: _warrantyUntil != null && !disabled
                              ? IconButton(
                                  tooltip: 'Xóa ngày',
                                  onPressed: () {
                                    setState(() {
                                      _warrantyUntil = null;
                                    });
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                )
                              : const Icon(Icons.expand_more),
                        ),
                        child: Text(
                          _warrantyUntil != null
                              ? formatIsoDateOnly(_warrantyUntil)
                              : 'Chọn ngày hết hạn bảo hành',
                          style: AppTheme.tabularStyle(
                            fontSize: 14,
                            fontWeight: _warrantyUntil != null
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: _warrantyUntil != null
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1),
                  ),
                  _field(
                    label: 'Phụ kiện đi kèm (tùy chọn)',
                    hint: 'VD: Củ sạc, cáp, hộp... (để trống nếu không có)',
                    controller: _includedAccessories,
                    maxLength: 500,
                    requiredField: false,
                    bottomSpacing: 8,
                  ),
                  const Divider(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sản phẩm có lỗi / trầy xước',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'Mô tả trung thực giúp hạn chế trả hàng',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _hasDefects,
                        onChanged: disabled
                            ? null
                            : (val) {
                                setState(() {
                                  _hasDefects = val;
                                  if (!val) {
                                    _knownDefects.clear();
                                  }
                                });
                              },
                      ),
                    ],
                  ),
                  if (_hasDefects) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _knownDefects,
                      enabled: !disabled,
                      maxLength: 500,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Nêu rõ vết trầy xước hoặc lỗi chức năng...',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        if (_hasDefects && (value?.trim().isEmpty ?? true)) {
                          return 'Vui lòng mô tả lỗi / trầy xước của sản phẩm.';
                        }
                        return null;
                      },
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Khối 5: Địa điểm lấy hàng TP.HCM
            RevoSectionCard(
              title: 'Địa điểm lấy hàng',
              icon: Icons.location_on_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel('Tỉnh / Thành phố'),
                  InputDecorator(
                    decoration: const InputDecoration(
                      fillColor: AppColors.lockedFill,
                      prefixIcon: Icon(Icons.location_city_outlined),
                      suffixIcon: Icon(Icons.lock_outline, size: 18),
                    ),
                    child: Text(
                      _selectedProvince,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _fieldLabel('Phường / Xã (TP.HCM)'),
                  WardPickerField(
                    value: _selectedWard,
                    wards: _wards.isEmpty ? null : _wards,
                    label: 'Phường / Xã',
                    hintText: 'Chọn phường / xã tại TP.HCM',
                    enabled: !disabled,
                    onChanged: (ward) {
                      setState(() {
                        _selectedWard = ward;
                        if (ward != null && ward.trim().isNotEmpty) {
                          _selectedProvince = kHcmProvince;
                        }
                      });
                    },
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Vui lòng chọn Phường / Xã.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _field(
                    label: 'Địa chỉ chi tiết (số nhà, tên đường)',
                    hint: 'VD: 123 Nguyễn Huệ, tòa nhà A',
                    controller: _pickupAddressLine,
                    maxLength: 255,
                    bottomSpacing: 6,
                  ),
                  const Text(
                    'Địa chỉ chi tiết dùng để đơn vị vận chuyển đến lấy hàng và không hiển thị công khai trên bài đăng.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                      height: 1.4,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || _saveUncertain;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _leave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'Chỉnh sửa bài đăng' : 'Đăng bán sản phẩm'),
          leading: IconButton(
            onPressed: _busy ? null : _leave,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : !_ready
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: RevoSectionCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 48,
                            color: AppColors.warningText,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error ?? 'Không thể mở biểu mẫu.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: _initialize,
                            child: const Text('Kiểm tra lại'),
                          ),
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: _leave,
                            child: const Text('Quay lại'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : _editor(),
        ),
        bottomNavigationBar: _ready
            ? StickyBottomBar(
                primary: FilledButton.icon(
                  onPressed: disabled ? null : _save,
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          _isEditing
                              ? Icons.save_outlined
                              : Icons.publish_outlined,
                          size: 19,
                        ),
                  label: Text(_isEditing ? 'Lưu thay đổi' : 'Đăng bán'),
                ),
              )
            : null,
      ),
    );
  }
}
