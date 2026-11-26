import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'auth_flow_screen.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  static const primaryColor = Color(0xFF17664E);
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

    await context.read<AuthProvider>().login(
      login: _loginController.text,
      password: _passwordController.text,
    );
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
      backgroundColor: const Color(0xFFF7F8F5),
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
                    // Center(
                    //   child: Container(
                    //     width: 72,
                    //     height: 72,
                    //     decoration: BoxDecoration(
                    //       color: primaryColor,
                    //       borderRadius: BorderRadius.circular(22),
                    //     ),
                    //     alignment: Alignment.center,
                    //     child: const Text(
                    //       'R',
                    //       style: TextStyle(
                    //         color: Colors.white,
                    //         fontSize: 42,
                    //         fontWeight: FontWeight.bold,
                    //       ),
                    //     ),
                    //   ),
                    // ),

                    const SizedBox(height: 16),

                    const Text(
                      'revo',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: primaryColor,
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const Text(
                      'Mua bán đồ dùng cá nhân',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF66756B), fontSize: 14),
                    ),

                    const SizedBox(height: 48),

                    const Text(
                      'Đăng nhập',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Chào mừng bạn trở lại với Revo!',
                      style: TextStyle(color: Color(0xFF66756B)),
                    ),

                    const SizedBox(height: 32),

                    const Text(
                      'Email hoặc số điện thoại',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),

                    const SizedBox(height: 8),

                    TextFormField(
                      controller: _loginController,
                      enabled: !auth.isLoading,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        hintText: 'Nhập email hoặc số điện thoại',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Vui lòng nhập thông tin đăng nhập.';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    const Text(
                      'Mật khẩu',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),

                    const SizedBox(height: 8),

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

                    if (auth.notice != null) ...[
                      const SizedBox(height: 16),

                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE9F2E9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          auth.notice!,
                          style: const TextStyle(color: primaryColor),
                        ),
                      ),
                    ],

                    if (auth.errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE8E8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          auth.errorMessage!,
                          style: const TextStyle(color: Color(0xFFB3261E)),
                        ),
                      ),
                    ],

                    const SizedBox(height: 28),

                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: auth.isLoading ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: auth.isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: primaryColor,
                                ),
                              )
                            : const Text(
                                'Đăng nhập',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),

                    // Quên mật khẩu
                    const SizedBox(height: 12),

                    TextButton(
                      onPressed: auth.isLoading
                          ? null
                          : () => _openAuthFlow(AuthMode.forgot),
                      child: const Text('Quên mật khẩu?'),
                    ),

                    const SizedBox(height: 16),

                    const Divider(),

                    // Đăng ký tài khoản
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Chưa có tài khoản?'),

                        TextButton(
                          onPressed: auth.isLoading
                              ? null
                              : () => _openAuthFlow(AuthMode.register),
                          child: const Text('Đăng ký'),
                        ),
                      ],
                    ),

                    // Tiếp tục xác minh OTP
                    if (auth.pendingRegistration != null)
                      OutlinedButton(
                        onPressed: auth.isLoading
                            ? null
                            : () => _openAuthFlow(AuthMode.verify),
                        child: const Text('Tiếp tục xác minh tài khoản'),
                      ),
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
