import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';

class EditProfileScreen extends StatefulWidget {
  final UserProfile profile;
  final ValueChanged<UserProfile> onSaved;
  final VoidCallback onBack;

  const EditProfileScreen({
    super.key,
    required this.profile,
    required this.onSaved,
    required this.onBack,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = ProfileService();

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _provinceController;
  late final TextEditingController _wardController;
  late final TextEditingController _addressController;

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    final profile = widget.profile;

    _nameController = TextEditingController(text: profile.fullName);

    _phoneController = TextEditingController(text: profile.phone ?? '');

    _provinceController = TextEditingController(text: profile.province ?? '');

    _wardController = TextEditingController(text: profile.ward ?? '');

    _addressController = TextEditingController(text: profile.addressLine ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _provinceController.dispose();
    _wardController.dispose();
    _addressController.dispose();

    super.dispose();
  }

  // Chuyển chuỗi rỗng thành null.
  String? _nullableText(String value) {
    final text = value.trim();

    return text.isEmpty ? null : text;
  }

  // Chỉ lấy những trường người dùng đã thay đổi.
  Map<String, dynamic> _buildChanges() {
    final profile = widget.profile;

    final values = <String, dynamic>{
      'fullName': _nameController.text.trim(),
      'phone': _nullableText(_phoneController.text),
      'province': _nullableText(_provinceController.text),
      'ward': _nullableText(_wardController.text),
      'addressLine': _nullableText(_addressController.text),
    };

    final original = <String, dynamic>{
      'fullName': profile.fullName,
      'phone': profile.phone,
      'province': profile.province,
      'ward': profile.ward,
      'addressLine': profile.addressLine,
    };

    values.removeWhere((key, value) => value == original[key]);

    return values;
  }

  Future<void> _save() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final changes = _buildChanges();

    // Backend không chấp nhận PATCH với object rỗng.
    if (changes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bạn chưa thay đổi thông tin.')),
      );

      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final updatedProfile = await _service.updateMyProfile(changes);

      if (!mounted) return;

      widget.onSaved(updatedProfile);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // Xác nhận khi rời màn hình chưa lưu.
  Future<void> _goBack() async {
    if (_isSaving) return;

    if (_buildChanges().isEmpty) {
      widget.onBack();
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hủy thay đổi?'),
          content: const Text('Thông tin chưa lưu sẽ bị mất.'),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(dialogContext, false);
                    },
                    child: const Text('Tiếp tục', maxLines: 1),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(dialogContext, true);
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Hủy thay đổi', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      widget.onBack();
    }
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required int maxLength,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextFormField(
        controller: controller,
        enabled: !_isSaving,
        keyboardType: keyboardType,
        maxLength: maxLength,
        maxLines: maxLines,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          counterText: '',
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
          _goBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Chỉnh sửa hồ sơ'),
          leading: IconButton(
            onPressed: _isSaving ? null : _goBack,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Thông tin cá nhân',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 24),

                  _field(
                    label: 'Họ và tên',
                    controller: _nameController,
                    icon: Icons.person_outline,
                    maxLength: 120,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Vui lòng nhập họ và tên.';
                      }

                      return null;
                    },
                  ),

                  // Email chỉ được xem, không chỉnh sửa.
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                      suffixIcon: Icon(Icons.lock_outline),
                    ),
                    child: Text(widget.profile.email ?? 'Chưa cập nhật email'),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Hiện chưa hỗ trợ thay đổi email.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),

                  const SizedBox(height: 24),

                  _field(
                    label: 'Số điện thoại',
                    controller: _phoneController,
                    icon: Icons.phone_outlined,
                    maxLength: 20,
                    keyboardType: TextInputType.phone,
                    validator: (value) {
                      final phone = value?.trim() ?? '';

                      if (phone.isEmpty) {
                        if (widget.profile.email == null) {
                          return 'Tài khoản cần ít nhất một liên hệ.';
                        }

                        return null;
                      }

                      final pattern = RegExp(r'^(0\d{9}|\+84\d{9})$');

                      if (!pattern.hasMatch(phone)) {
                        return 'Số điện thoại không hợp lệ.';
                      }

                      return null;
                    },
                  ),

                  const Divider(),

                  const SizedBox(height: 20),

                  const Text(
                    'Địa chỉ nhận hàng',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Thông tin này được sử dụng khi '
                    'bạn gửi yêu cầu mua sản phẩm.',
                    style: TextStyle(color: Color(0xFF66756B)),
                  ),

                  const SizedBox(height: 24),

                  _field(
                    label: 'Tỉnh / Thành phố',
                    controller: _provinceController,
                    icon: Icons.location_city_outlined,
                    maxLength: 100,
                  ),

                  _field(
                    label: 'Phường / Xã',
                    controller: _wardController,
                    icon: Icons.map_outlined,
                    maxLength: 100,
                  ),

                  _field(
                    label: 'Số nhà, tên đường',
                    controller: _addressController,
                    icon: Icons.home_outlined,
                    maxLength: 255,
                    maxLines: 2,
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFE8E8),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Color(0xFFB3261E)),
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  SizedBox(
                    height: 54,
                    child: FilledButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text(
                              'Lưu thay đổi',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
