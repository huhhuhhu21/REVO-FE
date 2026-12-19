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
  final _formKey = GlobalKey<FormState>();
  final _service = ListingService();
  final _profileService = ProfileService();
  final _locationService = LocationService();
  final _picker = ImagePicker();

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final _addressLine = TextEditingController();

  final List<_EditorImage> _images = [];
  List<ProductCategory> _categories = [];
  List<ServiceWard> _wards = [];
  List<String> _aiWarnings = [];

  Map<String, dynamic> _originalValues = {};

  int? _categoryId;
  String _condition = 'USED';
  String _selectedProvince = kHcmProvince;
  String? _selectedWard;

  bool _loading = true;
  bool _busy = false;
  bool _ready = false;
  bool _saveUncertain = false;
  bool _confirmingExit = false;

  String? _error;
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
      _selectedProvince = listing.province;
      _selectedWard = listing.ward;
      _categoryId = listing.category.id;
      _condition = listing.itemCondition;

      _images.addAll(listing.images.map(_EditorImage.existing));
    }

    _originalValues = _formValues();

    _initialize();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _addressLine.dispose();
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

      if (profile.isAdmin ||
          profile.isRestricted ||
          profile.status != 'ACTIVE') {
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

      if (!profile.hasPhone) {
        setState(() {
          _error =
              'Bạn cần cập nhật số điện thoại '
              'trong mục Tài khoản trước khi đăng bán.';
        });
        return;
      }

      if (_isEditing && widget.listing!.canEdit != true) {
        setState(() {
          _error = 'Bài đăng hiện không thể chỉnh sửa.';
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

      // Giữ danh mục cũ nếu danh mục đã ngừng sử dụng.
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
          _addressLine.text = profile.addressLine ?? '';
        } else if (_addressLine.text.trim().isEmpty &&
            profile.addressLine != null) {
          _addressLine.text = profile.addressLine!;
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

  Map<String, dynamic> _formValues() {
    return {
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'listedPrice': ThousandsDotInputFormatter.parse(_price.text),
      'categoryId': _categoryId,
      'itemCondition': _condition,
      'province': _selectedProvince,
      'ward': _selectedWard?.trim() ?? '',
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
        message: 'Thông tin chưa lưu sẽ bị mất.',
        cancelText: 'Tiếp tục',
        confirmText: 'Hủy thay đổi',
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
      _showMessage('Hãy chọn ảnh hoặc nhập mô tả trước khi dùng AI.');
      return;
    }

    FocusScope.of(context).unfocus();

    // Backend sử dụng toàn bộ ảnh cũ nếu có listingId.
    // Không gửi listingId nếu người dùng đã loại bỏ ảnh cũ.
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
                        'Vui lòng chờ trong giây lát.',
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
        _title.text = result.suggestedTitle;

        if (validCategory) {
          _categoryId = category.id;
        }

        if (validPrice) {
          _price.text = ThousandsDotInputFormatter.formatInt(suggestedPrice);
        }

        if (validCondition) {
          _condition = result.itemCondition!;
        }

        _aiWarnings = result.warnings
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      });
      _showMessage('Đã áp dụng gợi ý từ AI.');
    } catch (e, stackTrace) {
      debugPrint('[AI] Error type: ${e.runtimeType}');

      if (e is DioException) {
        debugPrint('[AI] HTTP: ${e.response?.statusCode}');
        debugPrint('[AI] Error code: ${ApiError.code(e)}');
        debugPrint('[AI] Path: ${e.requestOptions.path}');
      }

      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _error =
            '${ApiError.message(e)} '
            'Bạn vẫn có thể nhập thông tin thủ công.';
      });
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

      if (!mounted) return;

      final data = _formValues();

      if (_isEditing) {
        final locationChanged =
            data['province'] != _originalValues['province'] ||
            data['ward'] != _originalValues['ward'];

        data.removeWhere((key, value) => value == _originalValues[key]);

        if (locationChanged) {
          data['province'] = _selectedProvince;
          data['ward'] = _selectedWard?.trim() ?? '';
        }

        if (_imagesChanged) {
          data['images'] = _imagePayload();
        }
      } else {
        data['images'] = _imagePayload();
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

      // Không tự gửi lại nếu chưa biết server đã lưu hay chưa.
      final uncertain = submitting && !definitiveClientError;

      setState(() {
        _saveUncertain = uncertain;

        _error = uncertain
            ? 'Chưa xác định được kết quả lưu bài. '
                  'Hãy quay lại danh sách bài đăng để kiểm tra '
                  'trước khi thực hiện lại.'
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

              if (text.isEmpty) {
                return 'Vui lòng nhập $label.';
              }

              if (price) {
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

  Widget _conditionButton({
    required String value,
    required String label,
    required bool disabled,
  }) {
    final selected = _condition == value;

    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled
            ? null
            : () {
                setState(() {
                  _condition = value;
                });
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.textSecondary,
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
            // Khối chọn ảnh 1–8 ảnh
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
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Mô tả + Hộp Revo AI
            RevoSectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                    label: 'Mô tả sản phẩm',
                    hint: 'Mô tả tình trạng, phụ kiện đi kèm, thời gian sử dụng...',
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
                              child: const Text('Tạo gợi ý bằng AI'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tự động gợi ý tiêu đề, danh mục, giá tham khảo và tình trạng từ ảnh & mô tả.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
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
                                const Text(
                                  'Lưu ý từ AI:',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.warningText,
                                  ),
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

            // Thông tin chi tiết & Địa điểm TP.HCM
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
                    label: 'Giá niêm yết',
                    hint: 'Nhập giá bán',
                    controller: _price,
                    maxLength: 19,
                    price: true,
                  ),
                  _fieldLabel('Tình trạng sản phẩm'),
                  Row(
                    children: [
                      Expanded(
                        child: _conditionButton(
                          value: 'USED',
                          label: 'Đã qua sử dụng',
                          disabled: disabled,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _conditionButton(
                          value: 'NEW',
                          label: 'Mới',
                          disabled: disabled,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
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
                  _fieldLabel('Phường / Xã bán hàng (TP.HCM)'),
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
                  _fieldLabel('Địa chỉ chi tiết (số nhà, tên đường)'),
                  TextFormField(
                    controller: _addressLine,
                    enabled: !disabled,
                    maxLength: 255,
                    maxLines: 1,
                    textAlignVertical: TextAlignVertical.center,
                    decoration: const InputDecoration(
                      hintText: 'VD: 142 Điện Biên Phủ',
                      prefixIcon: Icon(Icons.home_outlined),
                      counterText: '',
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
