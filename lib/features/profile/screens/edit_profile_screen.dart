import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../location/models/location_models.dart';
import '../../location/widgets/ward_picker_field.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import 'phone_otp_screen.dart';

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

  late UserProfile _currentProfile;
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;

  String? _selectedProvince;
  String? _selectedWard;

  bool _isSaving = false;
  String? _errorMessage;
  bool _confirmingExit = false;

  @override
  void initState() {
    super.initState();

    _currentProfile = widget.profile;

    _nameController = TextEditingController(text: _currentProfile.fullName);

    _selectedProvince = _currentProfile.province;
    _selectedWard = _currentProfile.ward;

    _addressController = TextEditingController(
      text: _currentProfile.addressLine ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // Chuyển chuỗi rỗng thành null.
  String? _nullableText(String value) {
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  // Chỉ lấy những trường được phép ở A11 (`fullName`, `avatarUrl`, `addressLine`, `province`, `ward`).
  // SĐT đã bị loại khỏi A11, chỉ đổi/xác minh qua luồng OTP A12–A13.
  Map<String, dynamic> _buildChanges() {
    final profile = _currentProfile;

    final values = <String, dynamic>{
      'fullName': _nameController.text.trim(),
      'addressLine': _nullableText(_addressController.text),
    };

    final original = <String, dynamic>{
      'fullName': profile.fullName,
      'addressLine': profile.addressLine,
    };

    values.removeWhere((key, value) => value == original[key]);

    final nextWard = _selectedWard?.trim().isEmpty ?? true
        ? null
        : _selectedWard!.trim();
    final nextProvince = nextWard == null
        ? null
        : (_selectedProvince ?? kHcmProvince);

    if (nextProvince != profile.province || nextWard != profile.ward) {
      values['province'] = nextProvince;
      values['ward'] = nextWard;
    }

    return values;
  }

  bool get _isRestricted => _currentProfile.isRestricted;

  Future<void> _openPhoneOtp() async {
    if (_isSaving || _isRestricted) return;
    final updated = await Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(
        builder: (_) => PhoneOtpScreen(
          initialPhone: _currentProfile.phone,
          currentlyVerified: _currentProfile.phoneVerified,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _currentProfile = updated;
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving || _isRestricted) return;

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

      context.read<AuthProvider>().updateSessionUser(
        fullName: updatedProfile.fullName,
        phoneVerified: updatedProfile.phoneVerified,
      );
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
    if (_isSaving || _confirmingExit) return;

    if (_buildChanges().isEmpty) {
      widget.onBack();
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
        widget.onBack();
      }
    } finally {
      _confirmingExit = false;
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
    required IconData icon,
    required int maxLength,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    int maxLines = 1,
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
            enabled: !_isSaving && !_isRestricted,
            keyboardType: keyboardType,
            maxLength: maxLength,
            maxLines: maxLines,
            textAlignVertical: maxLines == 1 ? TextAlignVertical.center : null,
            validator: validator,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: Icon(icon),
              counterText: '',
            ),
          ),
        ],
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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isRestricted) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.dangerBg,
                        borderRadius: AppRadius.innerBorder,
                        border: Border.all(color: AppColors.dangerBorder),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.block_outlined,
                            size: 18,
                            color: AppColors.dangerText,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Tài khoản của bạn đang bị hạn chế nên không thể chỉnh sửa thông tin cá nhân.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.dangerText,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  RevoSectionCard(
                    title: 'Thông tin cá nhân',
                    icon: Icons.person_outline,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          label: 'Họ và tên',
                          hint: 'Nhập họ và tên',
                          controller: _nameController,
                          icon: Icons.badge_outlined,
                          maxLength: 120,
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Vui lòng nhập họ và tên.';
                            }
                            return null;
                          },
                        ),

                        // Email chỉ được xem, không chỉnh sửa.
                        _fieldLabel('Email'),
                        InputDecorator(
                          textAlignVertical: TextAlignVertical.center,
                          decoration: const InputDecoration(
                            fillColor: AppColors.lockedFill,
                            prefixIcon: Icon(Icons.email_outlined),
                            suffixIcon: Icon(Icons.lock_outline, size: 18),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              widget.profile.email ?? 'Chưa cập nhật email',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Hiện chưa hỗ trợ thay đổi email.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // SĐT bị khóa chỉnh sửa trực tiếp theo A11 — chỉ xác minh/đổi qua OTP A12–A13.
                        Row(
                          children: [
                            const Text(
                              'Số điện thoại',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            StatusBadge(
                              label: _currentProfile.phoneVerified
                                  ? 'Đã xác minh OTP'
                                  : 'Chưa xác minh',
                              tone: _currentProfile.phoneVerified
                                  ? StatusTone.success
                                  : StatusTone.warning,
                              showDot: false,
                              fontSize: 10.5,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        InputDecorator(
                          textAlignVertical: TextAlignVertical.center,
                          decoration: const InputDecoration(
                            fillColor: AppColors.lockedFill,
                            prefixIcon: Icon(Icons.phone_outlined),
                            suffixIcon: Icon(Icons.lock_outline, size: 18),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _currentProfile.phone ??
                                  'Chưa cập nhật số điện thoại',
                              style: AppTheme.tabularStyle(
                                fontSize: 14,
                                color: _currentProfile.phone != null
                                    ? AppColors.textSecondary
                                    : AppColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                        if (!_currentProfile.isAdmin &&
                            !_currentProfile.isShipper &&
                            !_isRestricted) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _isSaving ? null : _openPhoneOtp,
                            icon: const Icon(Icons.sms_outlined, size: 17),
                            label: Text(
                              _currentProfile.phoneVerified
                                  ? 'Đổi số điện thoại'
                                  : 'Xác minh số điện thoại qua OTP',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  RevoSectionCard(
                    title: 'Địa chỉ nhận hàng',
                    icon: Icons.location_on_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Thông tin này được sử dụng khi bạn đặt mua sản phẩm.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),

                        _fieldLabel('Tỉnh / Thành phố'),
                        InputDecorator(
                          textAlignVertical: TextAlignVertical.center,
                          decoration: const InputDecoration(
                            fillColor: AppColors.lockedFill,
                            prefixIcon: Icon(Icons.location_city_outlined),
                            suffixIcon: Icon(Icons.lock_outline, size: 18),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _selectedWard != null
                                  ? (_selectedProvince ?? kHcmProvince)
                                  : 'Chưa chọn (chỉ hỗ trợ $kHcmProvince)',
                              style: TextStyle(
                                fontSize: 14,
                                color: _selectedWard != null
                                    ? AppColors.textSecondary
                                    : AppColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        _fieldLabel('Phường / Xã (TP.HCM)'),
                        WardPickerField(
                          value: _selectedWard,
                          label: 'Phường / Xã',
                          hintText: 'Chọn phường / xã tại TP.HCM',
                          enabled: !_isSaving && !_isRestricted,
                          allowClear: true,
                          onChanged: (ward) {
                            setState(() {
                              if (ward == null || ward.trim().isEmpty) {
                                _selectedWard = null;
                                _selectedProvince = null;
                              } else {
                                _selectedWard = ward.trim();
                                _selectedProvince = kHcmProvince;
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 14),

                        _field(
                          label: 'Số nhà, tên đường',
                          hint: 'Nhập số nhà, tên đường',
                          controller: _addressController,
                          icon: Icons.home_outlined,
                          maxLength: 255,
                          maxLines: 1,
                          bottomSpacing: 0,
                        ),
                      ],
                    ),
                  ),

                  if (_errorMessage != null) ...[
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
                              _errorMessage!,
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
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: _isRestricted
            ? null
            : StickyBottomBar(
                primary: FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Lưu thay đổi'),
                ),
              ),
      ),
    );
  }
}
