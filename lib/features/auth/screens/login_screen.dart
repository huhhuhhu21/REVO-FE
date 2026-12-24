import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../providers/auth_provider.dart';
import 'auth_flow_screen.dart';

class LoginScreen extends StatefulWidget {
  final bool allowBack;

  const LoginScreen({super.key, this.allowBack = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  AuthMode? _authMode;

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final ok = await context.read<AuthProvider>().login(
      login: _loginController.text,
      password: _passwordController.text,
    );

    if (ok && mounted && widget.allowBack && Navigator.canPop(context)) {
      Navigator.pop(context, true);
    }
  }

  void _openAuthFlow(AuthMode mode) {
    setState(() {
      _authMode = mode;
    });
  }

  void _closeAuthFlow(String? message) {
    setState(() {
      _authMode = null;
    });

    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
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

  Widget _banner({
    required String message,
    required Color background,
    required Color border,
    required Color foreground,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.innerBorder,
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: foreground,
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
    final auth = context.watch<AuthProvider>();

    if (_authMode != null) {
      return AuthFlowScreen(
        key: ValueKey(_authMode),
        mode: _authMode!,
        onBack: _closeAuthFlow,
      );
    }

    return Scaffold(
      appBar: widget.allowBack
          ? AppBar(
              backgroundColor: Colors.transparent,
              shape: const Border(),
              leading: IconButton(
                onPressed: auth.isLoading ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Logo thương hiệu Revo
                    const Text.rich(
                      TextSpan(
                        text: 'revo',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 38,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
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
                    const SizedBox(height: 6),
                    const Text(
                      'Mua bán đồ dùng cá nhân tại TP.HCM',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 28),

                    // Thẻ biểu mẫu đăng nhập
                    RevoSectionCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Đăng nhập',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 20),

                          _fieldLabel('Email hoặc SĐT đã xác minh'),
                          TextFormField(
                            controller: _loginController,
                            enabled: !auth.isLoading,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            decoration: const InputDecoration(
                              hintText: 'Nhập email hoặc SĐT đã xác minh',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Vui lòng nhập email hoặc số điện thoại.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Đăng nhập bằng SĐT yêu cầu số điện thoại đã xác minh OTP.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),

                          const SizedBox(height: 14),

                          _fieldLabel('Mật khẩu'),
                          TextFormField(
                            controller: _passwordController,
                            enabled: !auth.isLoading,
                            obscureText: _obscurePassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) {
                              if (!auth.isLoading) {
                                _submit();
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'Nhập mật khẩu',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Hiện mật khẩu'
                                    : 'Ẩn mật khẩu',
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Vui lòng nhập mật khẩu.';
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 6),

                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: auth.isLoading
                                  ? null
                                  : () => _openAuthFlow(AuthMode.forgot),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Quên mật khẩu?',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),

                          if (auth.notice != null) ...[
                            const SizedBox(height: 12),
                            _banner(
                              message: auth.notice!,
                              background: AppColors.successBg,
                              border: AppColors.successBorder,
                              foreground: AppColors.successText,
                              icon: Icons.check_circle_outline,
                            ),
                          ],

                          if (auth.errorMessage != null) ...[
                            const SizedBox(height: 12),
                            _banner(
                              message: auth.errorMessage!,
                              background: AppColors.dangerBg,
                              border: AppColors.dangerBorder,
                              foreground: AppColors.dangerText,
                              icon: Icons.error_outline,
                            ),
                          ],

                          const SizedBox(height: 18),

                          SizedBox(
                            height: AppSpacing.buttonHeight,
                            child: FilledButton(
                              onPressed: auth.isLoading ? null : _submit,
                              child: auth.isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Đăng nhập'),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Chuyển sang đăng ký
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Chưa có tài khoản?',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: auth.isLoading
                              ? null
                              : () => _openAuthFlow(AuthMode.register),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Đăng ký ngay',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Tiếp tục xác minh OTP nếu có phiên đăng ký dang dở
                    if (auth.pendingRegistration != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => _openAuthFlow(AuthMode.verify),
                        icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                        label: const Text('Tiếp tục xác minh tài khoản'),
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
