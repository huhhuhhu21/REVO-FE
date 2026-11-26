import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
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

  static const primaryColor = Color(0xFF17664E);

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

          // AuthGate tự chuyển về màn hình đăng nhập
          // khi đổi mật khẩu thành công.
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
    required TextEditingController controller,
    required IconData icon,
    String? Function(String?)? validator,
    bool password = false,
    bool otp = false,
    bool readOnly = false,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextFormField(
        key: ValueKey(label),
        controller: controller,
        enabled: !_busy,
        readOnly: readOnly,
        obscureText: password && !_showPassword,
        keyboardType: keyboardType,
        autocorrect: false,
        enableSuggestions: !password,
        validator: validator,
        inputFormatters: otp
            ? [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ]
            : null,
        decoration: InputDecoration(
          labelText: label,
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
              : null,
        ),
      ),
    );
  }

  Widget _passwordFields() {
    return Column(
      children: [
        _field(
          label: _mode == AuthMode.register ? 'Mật khẩu' : 'Mật khẩu mới',
          controller: _password,
          icon: Icons.lock_outline,
          password: true,
          validator: _validatePassword,
        ),

        _field(
          label: 'Nhập lại mật khẩu',
          controller: _confirmPassword,
          icon: Icons.lock_outline,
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
      controller: _otp,
      icon: Icons.pin_outlined,
      otp: true,
      keyboardType: TextInputType.number,
      validator: _validateOtp,
    );
  }

  Widget _messageBox(String message, {bool isError = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFE8E8) : const Color(0xFFE9F2E9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isError ? const Color(0xFFB3261E) : primaryColor,
        ),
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
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 64,
                      color: primaryColor,
                    ),

                    const SizedBox(height: 24),

                    Text(
                      _title,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 24),

                    if (_mode == AuthMode.register)
                      _field(
                        label: 'Họ và tên',
                        controller: _name,
                        icon: Icons.person_outline,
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
                        label: 'Địa chỉ email',
                        controller: _email,
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        readOnly: _mode == AuthMode.reset,
                        validator: _validateEmail,
                      ),

                    if (_mode == AuthMode.verify)
                      _messageBox(
                        'Nhập mã xác minh gửi tới '
                        '${_verification?.maskedTarget ?? 'email đăng ký'}.',
                      ),

                    if (_info != null) _messageBox(_info!),

                    if (hasOtp) ...[
                      _otpField(),

                      Text(
                        expiresSeconds > 0
                            ? 'Thời gian dự kiến còn lại: '
                                  '${_formatTime(expiresSeconds)}'
                            : 'Mã có thể đã hết hạn. '
                                  'Vui lòng yêu cầu mã mới.',
                        textAlign: TextAlign.center,
                      ),

                      const SizedBox(height: 18),
                    ],

                    if (_mode == AuthMode.change)
                      _field(
                        label: 'Mật khẩu hiện tại',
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
                        'Sau khi đổi mật khẩu, bạn sẽ '
                        'phải đăng nhập lại trên các thiết bị.',
                      ),

                    if (_error != null) _messageBox(_error!, isError: true),

                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(_buttonTitle),
                      ),
                    ),

                    if (hasOtp) ...[
                      const SizedBox(height: 12),

                      TextButton(
                        onPressed: _busy || resendSeconds > 0
                            ? null
                            : _resendOtp,
                        child: Text(
                          resendSeconds > 0
                              ? 'Gửi lại mã sau '
                                    '${resendSeconds}s'
                              : 'Gửi lại mã xác minh',
                        ),
                      ),

                      const Text(
                        'Nếu chưa nhận được mã, hãy kiểm tra '
                        'hộp thư và thư rác.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12),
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
