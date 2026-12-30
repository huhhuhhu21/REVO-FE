import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../models/registration_verification.dart';
import '../providers/auth_provider.dart';
import '../services/auth_service.dart';

enum AuthMode { register, verify, forgot, reset, change }

class AuthFlowScreen extends StatefulWidget {
  final AuthMode mode;
  final void Function(String? message) onBack;

  const AuthFlowScreen({super.key, required this.mode, required this.onBack});

  @override
  State<AuthFlowScreen> createState() => _AuthFlowScreenState();
}

class _AuthFlowScreenState extends State<AuthFlowScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = AuthService();

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _currentPassword = TextEditingController();
  final _otp = TextEditingController();

  late AuthMode _mode;

  RegistrationVerification? _verification;

  DateTime? _resendAt;
  DateTime? _expiresAt;

  Timer? _timer;

  bool _busy = false;
  bool _showPassword = false;

  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();

    _mode = widget.mode;

    if (_mode == AuthMode.verify) {
      _verification = context.read<AuthProvider>().pendingRegistration;

      _resendAt = _verification?.resendAt;
      _expiresAt = _verification?.expiresAt;
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (_mode == AuthMode.verify || _mode == AuthMode.reset)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();

    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _currentPassword.dispose();
    _otp.dispose();

    super.dispose();
  }

  String get _title {
    switch (_mode) {
      case AuthMode.register:
        return 'Tạo tài khoản';
      case AuthMode.verify:
        return 'Xác minh OTP';
      case AuthMode.forgot:
        return 'Quên mật khẩu';
      case AuthMode.reset:
        return 'Đặt lại mật khẩu';
      case AuthMode.change:
        return 'Đổi mật khẩu';
    }
  }

  String get _cardHeading {
    switch (_mode) {
      case AuthMode.register:
        return 'Đăng ký tài khoản';
      case AuthMode.verify:
        return 'Nhập mã xác minh';
      case AuthMode.forgot:
        return 'Khôi phục mật khẩu';
      case AuthMode.reset:
        return 'Đặt lại mật khẩu mới';
      case AuthMode.change:
        return 'Cập nhật mật khẩu';
    }
  }

  String get _buttonTitle {
    switch (_mode) {
      case AuthMode.register:
        return 'Đăng ký';
      case AuthMode.verify:
        return 'Xác minh';
      case AuthMode.forgot:
        return 'Gửi mã xác minh';
      case AuthMode.reset:
        return 'Đặt lại mật khẩu';
      case AuthMode.change:
        return 'Đổi mật khẩu';
    }
  }

  int _remaining(DateTime? date) {
    if (date == null) return 0;

    final milliseconds = date.difference(DateTime.now()).inMilliseconds;

    if (milliseconds <= 0) return 0;

    return (milliseconds + 999) ~/ 1000;
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$remainder';
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    final pattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

    if (!pattern.hasMatch(email) || email.length > 254) {
      return 'Email không hợp lệ.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập mật khẩu.';
    }

    if (value.length < 8) {
      return 'Mật khẩu phải có ít nhất 8 ký tự.';
    }

    if (utf8.encode(value).length > 72) {
      return 'Mật khẩu không được vượt quá 72 byte.';
    }

    return null;
  }

  String? _validateOtp(String? value) {
    if (!RegExp(r'^\d{6}$').hasMatch(value ?? '')) {
      return 'OTP phải gồm đúng 6 chữ số.';
    }

    return null;
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ApiError.message(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final auth = context.read<AuthProvider>();

    await _perform(() async {
      switch (_mode) {
        case AuthMode.register:
          final result = await _service.register(
            fullName: _name.text,
            email: _email.text,
            password: _password.text,
          );

          if (mounted) {
            setState(() {
              _verification = result;
              _resendAt = result.resendAt;
              _expiresAt = result.expiresAt;

              _password.clear();
              _confirmPassword.clear();
              _otp.clear();

              _mode = AuthMode.verify;
            });
          }

          await auth.rememberRegistration(result);
          break;

        case AuthMode.verify:
          final verification = _verification;

          if (verification == null) {
            if (mounted) {
              setState(() {
                _error = 'Không tìm thấy thông tin đăng ký.';
              });
            }
            return;
          }

          try {
            await _service.verifyRegistration(
              userId: verification.userId,
              otp: _otp.text,
            );
          } catch (e) {
            if (ApiError.code(e) != 'ACCOUNT_ALREADY_VERIFIED') {
              rethrow;
            }
          }

          await auth.clearRegistration();

          if (mounted) {
            widget.onBack('Xác minh thành công. Vui lòng đăng nhập.');
          }

          break;

        case AuthMode.forgot:
          final message = await _service.forgotPassword(_email.text);

          if (!mounted) return;

          setState(() {
            _info = message;
            _resendAt = DateTime.now().add(const Duration(seconds: 60));
            _expiresAt = DateTime.now().add(const Duration(minutes: 5));
            _mode = AuthMode.reset;
          });

          break;

        case AuthMode.reset:
          await _service.resetPassword(
            email: _email.text,
            otp: _otp.text,
            newPassword: _password.text,
          );

          if (mounted) {
            widget.onBack('Đặt lại mật khẩu thành công.');
          }

          break;

        case AuthMode.change:
          final success = await auth.changePassword(
            currentPassword: _currentPassword.text,
            newPassword: _password.text,
          );

          if (!success && mounted) {
            setState(() {
              _error = auth.errorMessage;
            });
          }

          // AuthGate tự chuyển về màn hình đăng nhập khi đổi mật khẩu thành công.
          break;
      }
    });
  }

  Future<void> _resendOtp() async {
    if (_busy || _remaining(_resendAt) > 0) {
      return;
    }

    final auth = context.read<AuthProvider>();

    await _perform(() async {
      if (_mode == AuthMode.verify) {
        final verification = _verification;

        if (verification == null) return;

        final result = await _service.resendRegistration(verification.userId);

        if (mounted) {
          setState(() {
            _verification = result;
            _resendAt = result.resendAt;
            _expiresAt = result.expiresAt;
            _otp.clear();
            _info = 'Đã gửi lại mã xác minh.';
          });
        }

        await auth.rememberRegistration(result);
      } else if (_mode == AuthMode.reset) {
        final message = await _service.forgotPassword(_email.text);

        if (!mounted) return;

        setState(() {
          _info = message;
          _resendAt = DateTime.now().add(const Duration(seconds: 60));
          _expiresAt = DateTime.now().add(const Duration(minutes: 5));
          _otp.clear();
        });
      }
    });
  }

  Widget _field({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    String? Function(String?)? validator,
    bool password = false,
    bool otp = false,
    bool readOnly = false,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          TextFormField(
            key: ValueKey(label),
            controller: controller,
            enabled: !_busy,
            readOnly: readOnly,
            obscureText: password && !_showPassword,
            obscuringCharacter: '*',
            keyboardType: keyboardType,
            autocorrect: false,
            enableSuggestions: !password,
            validator: validator,
            style: otp
                ? AppTheme.tabularStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ).copyWith(letterSpacing: 4)
                : TextStyle(
                    fontSize: 14,
                    color: readOnly
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
            inputFormatters: otp
                ? [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ]
                : null,
            decoration: InputDecoration(
              hintText: hint,
              fillColor: readOnly ? AppColors.lockedFill : AppColors.surface,
              prefixIcon: Icon(icon),
              suffixIcon: password
                  ? IconButton(
                      onPressed: _busy
                          ? null
                          : () {
                              setState(() {
                                _showPassword = !_showPassword;
                              });
                            },
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    )
                  : readOnly
                  ? const Icon(Icons.lock_outline, size: 18)
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _passwordFields() {
    return Column(
      children: [
        _field(
          label: _mode == AuthMode.register
              ? 'Mật khẩu (tối thiểu 8 ký tự)'
              : 'Mật khẩu mới (tối thiểu 8 ký tự)',
          hint: 'Nhập mật khẩu',
          controller: _password,
          icon: Icons.lock_outline,
          password: true,
          validator: _validatePassword,
        ),
        _field(
          label: 'Xác nhận mật khẩu',
          hint: 'Nhập lại mật khẩu',
          controller: _confirmPassword,
          icon: Icons.lock_reset_outlined,
          password: true,
          validator: (value) {
            if (value != _password.text) {
              return 'Mật khẩu nhập lại không khớp.';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _otpField() {
    return _field(
      label: 'Mã OTP gồm 6 chữ số',
      hint: '000000',
      controller: _otp,
      icon: Icons.pin_outlined,
      otp: true,
      keyboardType: TextInputType.number,
      validator: _validateOtp,
    );
  }

  Widget _messageBox(
    String message, {
    StatusTone tone = StatusTone.success,
    IconData? icon,
  }) {
    final palette = AppColors.paletteFor(tone);
    final resolvedIcon =
        icon ??
        switch (tone) {
          StatusTone.danger => Icons.error_outline,
          StatusTone.warning => Icons.info_outline,
          _ => Icons.check_circle_outline,
        };

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: AppRadius.innerBorder,
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(resolvedIcon, size: 18, color: palette.foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: palette.foreground,
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasOtp = _mode == AuthMode.verify || _mode == AuthMode.reset;

    final resendSeconds = _remaining(_resendAt);
    final expiresSeconds = _remaining(_expiresAt);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _busy ? null : () => widget.onBack(null),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(_title),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_mode != AuthMode.change) ...[
                      const Text.rich(
                        TextSpan(
                          text: 'revo',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            height: 1.05,
                          ),
                          children: [
                            TextSpan(
                              text: '.',
                              style: TextStyle(color: Color(0xFF2D9C78)),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Mua bán đồ dùng cá nhân tại TP.HCM',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    RevoSectionCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _cardHeading,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (_mode == AuthMode.register)
                            _field(
                              label: 'Họ và tên',
                              hint: 'Nhập họ và tên',
                              controller: _name,
                              icon: Icons.badge_outlined,
                              validator: (value) {
                                final name = value?.trim() ?? '';
                                if (name.isEmpty || name.length > 120) {
                                  return 'Họ tên không hợp lệ.';
                                }
                                return null;
                              },
                            ),

                          if (_mode == AuthMode.register ||
                              _mode == AuthMode.forgot ||
                              _mode == AuthMode.reset)
                            _field(
                              label: 'Email',
                              hint: 'Nhập địa chỉ email',
                              controller: _email,
                              icon: Icons.email_outlined,
                              keyboardType: TextInputType.emailAddress,
                              readOnly: _mode == AuthMode.reset,
                              validator: _validateEmail,
                            ),

                          if (_mode == AuthMode.verify)
                            _messageBox(
                              'Nhập mã xác minh 6 chữ số gửi tới '
                              '${_verification?.maskedTarget ?? 'email đăng ký'}.',
                              tone: StatusTone.info,
                              icon: Icons.mark_email_unread_outlined,
                            ),

                          if (_info != null) _messageBox(_info!),

                          if (hasOtp) ...[
                            _otpField(),
                            Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: expiresSeconds > 0
                                    ? AppColors.background
                                    : AppColors.warningBg,
                                borderRadius: AppRadius.innerBorder,
                                border: Border.all(
                                  color: expiresSeconds > 0
                                      ? AppColors.border
                                      : AppColors.warningBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.timer_outlined,
                                    size: 16,
                                    color: expiresSeconds > 0
                                        ? AppColors.primary
                                        : AppColors.warningText,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      expiresSeconds > 0
                                          ? 'Thời gian còn lại: ${_formatTime(expiresSeconds)}'
                                          : 'Mã có thể đã hết hạn. Vui lòng yêu cầu mã mới.',
                                      textAlign: TextAlign.center,
                                      style: AppTheme.tabularStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: expiresSeconds > 0
                                            ? AppColors.textPrimary
                                            : AppColors.warningText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          if (_mode == AuthMode.change)
                            _field(
                              label: 'Mật khẩu hiện tại',
                              hint: 'Nhập mật khẩu hiện tại',
                              controller: _currentPassword,
                              icon: Icons.lock_outline,
                              password: true,
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Vui lòng nhập mật khẩu hiện tại.';
                                }
                                return null;
                              },
                            ),

                          if (_mode == AuthMode.register ||
                              _mode == AuthMode.reset ||
                              _mode == AuthMode.change)
                            _passwordFields(),

                          if (_mode == AuthMode.change)
                            _messageBox(
                              'Sau khi đổi mật khẩu, bạn sẽ phải đăng nhập lại trên các thiết bị.',
                              tone: StatusTone.warning,
                            ),

                          if (_error != null)
                            _messageBox(_error!, tone: StatusTone.danger),

                          const SizedBox(height: 4),

                          SizedBox(
                            height: AppSpacing.buttonHeight,
                            child: FilledButton(
                              onPressed: _busy ? null : _submit,
                              child: _busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(_buttonTitle),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_mode == AuthMode.register) ...[
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Đã có tài khoản?',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          TextButton(
                            onPressed: _busy ? null : () => widget.onBack(null),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Đăng nhập',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    if (hasOtp) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _busy || resendSeconds > 0
                            ? null
                            : _resendOtp,
                        child: Text(
                          resendSeconds > 0
                              ? 'Gửi lại mã sau ${resendSeconds}s'
                              : 'Gửi lại mã xác minh',
                          style: AppTheme.tabularStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Text(
                        'Nếu chưa nhận được mã, hãy kiểm tra hộp thư và thư rác.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
