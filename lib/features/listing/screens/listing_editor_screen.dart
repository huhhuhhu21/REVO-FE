import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_error.dart';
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
      _price.text = listing.listedPrice.toString();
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
      'listedPrice': int.tryParse(_price.text.trim()),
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
          _price.text = suggestedPrice.toString();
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

  Widget _field({
    required String label,
    required TextEditingController controller,
    required int maxLength,
    bool price = false,
    int lines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextFormField(
        controller: controller,
        enabled: !_busy && !_saveUncertain,
        maxLength: maxLength,
        maxLines: lines,
        keyboardType: price ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          suffixText: price ? 'đ' : null,
          alignLabelWithHint: lines > 1,
        ),
        validator: (value) {
          final text = value?.trim() ?? '';

          if (text.isEmpty) {
            return 'Vui lòng nhập $label.';
          }

          if (price) {
            final amount = int.tryParse(text);

            if (amount == null || amount <= 0) {
              return 'Giá phải là số nguyên dương.';
            }
          }

          return null;
        },
      ),
    );
  }

  Widget _imageTile(int index) {
    final image = _images[index];

    return SizedBox(
      width: 110,
      height: 110,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: image.local != null
                ? Image.file(
                    File(image.local!.path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) {
                      return const Center(child: Icon(Icons.broken_image));
                    },
                  )
                : ListingPhoto(url: image.existing!.url),
          ),

          if (index == 0)
            Positioned(
              left: 5,
              bottom: 5,
              child: Container(
                padding: const EdgeInsets.all(5),
                color: const Color(0xFF17664E),
                child: const Text(
                  'Ảnh bìa',
                  style: TextStyle(color: Colors.white, fontSize: 10),
                ),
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
              onPressed: _busy || _saveUncertain
                  ? null
                  : () {
                      setState(() {
                        _images.removeAt(index);
                      });
                    },
              icon: const Icon(Icons.close, size: 18),
            ),
          ),

          if (index > 0)
            Positioned(
              right: 2,
              bottom: 2,
              child: IconButton(
                tooltip: 'Đặt làm ảnh bìa',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(30, 30),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy || _saveUncertain
                    ? null
                    : () {
                        setState(() {
                          final item = _images.removeAt(index);
                          _images.insert(0, item);
                        });
                      },
                icon: const Icon(Icons.star_outline, size: 18),
              ),
            ),
        ],
      ),
    );
  }

  Widget _imageSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hình ảnh sản phẩm (${_images.length}/8)',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 8),

        const Text(
          'Từ 1–8 ảnh, tối đa 3 MB mỗi ảnh. '
          'Ảnh đầu tiên được sử dụng làm ảnh bìa.',
        ),

        const SizedBox(height: 16),

        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (int i = 0; i < _images.length; i++) _imageTile(i),

            if (_images.length < 8)
              SizedBox(
                width: 110,
                height: 110,
                child: OutlinedButton(
                  onPressed: _busy || _saveUncertain ? null : _pickImages,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.all(8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined),
                      SizedBox(height: 8),
                      Text('Thêm ảnh'),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _editor() {
    final disabled = _busy || _saveUncertain;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _imageSection(),

            const SizedBox(height: 24),

            _field(
              label: 'Mô tả sản phẩm',
              controller: _description,
              maxLength: 2000,
              lines: 5,
            ),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFE9F2E9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome, color: Color(0xFF17664E)),

                      SizedBox(width: 8),

                      Text(
                        'Revo AI',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF17664E),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  const Text('Gợi ý thông tin sản phẩm từ ảnh và mô tả.'),

                  const SizedBox(height: 12),

                  OutlinedButton.icon(
                    onPressed: disabled ? null : _suggest,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Tạo gợi ý bằng AI'),
                  ),

                  if (_aiWarnings.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFFE082)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Lưu ý từ AI:',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF946200),
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final warning in _aiWarnings)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '• $warning',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF795500),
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

            const SizedBox(height: 24),

            _field(
              label: 'Tiêu đề sản phẩm',
              controller: _title,
              maxLength: 100,
            ),

            DropdownButtonFormField<int>(
              key: ValueKey('category-$_categoryId'),
              initialValue: _categoryId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Danh mục'),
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

            const SizedBox(height: 20),

            _field(
              label: 'Giá niêm yết',
              controller: _price,
              maxLength: 19,
              price: true,
            ),

            DropdownButtonFormField<String>(
              key: ValueKey('condition-$_condition'),
              initialValue: _condition,
              decoration: const InputDecoration(
                labelText: 'Tình trạng sản phẩm',
              ),
              items: const [
                DropdownMenuItem(value: 'NEW', child: Text('Mới')),
                DropdownMenuItem(value: 'USED', child: Text('Đã qua sử dụng')),
              ],
              onChanged: disabled
                  ? null
                  : (value) {
                      setState(() {
                        _condition = value!;
                      });
                    },
            ),

            const SizedBox(height: 24),

            const Text(
              'Địa điểm sản phẩm',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Tỉnh / Thành phố',
                prefixIcon: Icon(Icons.location_city_outlined),
                suffixIcon: Icon(Icons.lock_outline),
              ),
              child: Text(_selectedProvince),
            ),

            const SizedBox(height: 18),

            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: WardPickerField(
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
            ),

            if (_error != null)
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

            if (_busy) ...[
              const SizedBox(height: 18),

              const LinearProgressIndicator(),

              const SizedBox(height: 8),

              Text(_progress, textAlign: TextAlign.center),
            ],

            const SizedBox(height: 24),

            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: disabled ? null : _save,
                child: Text(_isEditing ? 'Lưu thay đổi' : 'Đăng bán'),
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.info_outline, size: 56),

                        const SizedBox(height: 16),

                        Text(
                          _error ?? 'Không thể mở biểu mẫu.',
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 16),

                        OutlinedButton(
                          onPressed: _initialize,
                          child: const Text('Kiểm tra lại'),
                        ),

                        TextButton(
                          onPressed: _leave,
                          child: const Text('Quay lại'),
                        ),
                      ],
                    ),
                  ),
                )
              : _editor(),
        ),
      ),
    );
  }
}
