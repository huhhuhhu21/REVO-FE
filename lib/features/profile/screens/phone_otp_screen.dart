import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/user_profile.dart';
import '../models/user_statistics.dart';
import '../services/profile_service.dart';

/// Màn xác minh / đổi số điện thoại qua OTP 6 chữ số (`A12–A13`).
class PhoneOtpScreen extends StatefulWidget {
  final String? initialPhone;
  final bool currentlyVerified;

  const PhoneOtpScreen({
    super.key,
    this.initialPhone,
    this.currentlyVerified = false,
  });

  @override
  State<PhoneOtpScreen> createState() => _PhoneOtpScreenState();
}

class _PhoneOtpScreenState extends State<PhoneOtpScreen> {
  static final RegExp _phonePattern = RegExp(r'^(0\d{9}|\+84\d{9})$');

  final _service = ProfileService();
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();

  PhoneOtpChallenge? _challenge;
  String? _sentPhone;
  int _resendSeconds = 0;
  int _expiresSeconds = 0;
  Timer? _timer;

  bool _sending = false;
  bool _verifying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialPhone != null && widget.initialPhone!.trim().isNotEmpty) {
      _phoneController.text = widget.initialPhone!.trim();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startCountdown({required int resendAfter, required int expiresIn}) {
    _timer?.cancel();
    setState(() {
      _resendSeconds = resendAfter;
      _expiresSeconds = expiresIn;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 0 && _expiresSeconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_resendSeconds > 0) _resendSeconds--;
        if (_expiresSeconds > 0) _expiresSeconds--;
      });
    });
  }

  String _formatClock(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final mins = safe ~/ 60;
    final secs = safe % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _formatPhoneOtpError(Object error) {
    final raw = ApiError.message(error);
    return raw.replaceAll(
      RegExp(r'email\s+hoặc\s+số\s+điện\s+thoại', caseSensitive: false),
      'Số điện thoại',
    );
  }

  Future<void> _sendOtp() async {
    if (_sending || _verifying || _resendSeconds > 0) return;
    if (context.read<AuthProvider>().user?.isRestricted == true) {
      setState(() {
        _error =
            'Tài khoản của bạn đang bị hạn chế nên không thể cập nhật số điện thoại.';
      });
      return;
    }

    final phone = _phoneController.text.trim();
    if (!_phonePattern.hasMatch(phone)) {
      setState(() {
        _error =
            'Số điện thoại không hợp lệ (định dạng 0xxxxxxxxx hoặc +84xxxxxxxxx).';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final challenge = await _service.sendPhoneOtp(phone);
      if (!mounted) return;

      setState(() {
        _challenge = challenge;
        _sentPhone = phone;
        _otpController.clear();
      });

      _startCountdown(
        resendAfter: challenge.resendAfterSeconds,
        expiresIn: challenge.expiresInSeconds,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã gửi mã OTP 6 chữ số tới ${challenge.maskedTarget.isEmpty ? phone : challenge.maskedTarget}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _formatPhoneOtpError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    if (_sending || _verifying) return;
    if (context.read<AuthProvider>().user?.isRestricted == true) {
      setState(() {
        _error =
            'Tài khoản của bạn đang bị hạn chế nên không thể xác minh số điện thoại.';
      });
      return;
    }
    final phone = (_sentPhone ?? _phoneController.text).trim();
    final otp = _otpController.text.trim();

    if (!_phonePattern.hasMatch(phone)) {
      setState(() {
        _error = 'Số điện thoại không hợp lệ.';
      });
      return;
    }

    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() {
        _error = 'Vui lòng nhập đủ 6 chữ số mã OTP.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _verifying = true;
      _error = null;
    });

    try {
      final updatedProfile = await _service.verifyPhoneOtp(
        phone: phone,
        otp: otp,
      );
      if (!mounted) return;

      context.read<AuthProvider>().updateSessionUser(
        phoneVerified: updatedProfile.phoneVerified,
        fullName: updatedProfile.fullName,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Xác minh số điện thoại thành công.')),
      );
      Navigator.pop<UserProfile>(context, updatedProfile);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _formatPhoneOtpError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _verifying = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRestricted =
        context.watch<AuthProvider>().user?.isRestricted == true;
    final busy = _sending || _verifying;
    final controlsDisabled = busy || isRestricted;
    final hasSent = _challenge != null && _sentPhone != null;

    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Xác minh số điện thoại')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isRestricted) ...[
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
                            'Tài khoản của bạn đang bị hạn chế nên không thể chỉnh sửa hoặc xác minh số điện thoại.',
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
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.infoBg,
                    borderRadius: AppRadius.innerBorder,
                    border: Border.all(color: AppColors.infoBorder),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: AppColors.infoText,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hãy xác minh số điện thoại để đăng bài và mua hàng',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.infoText,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                RevoSectionCard(
                  title: 'Nhập số điện thoại',
                  icon: Icons.phone_android_outlined,
                  trailing: StatusBadge(
                    label: widget.currentlyVerified
                        ? 'Đang xác minh'
                        : 'Chưa xác minh',
                    tone: widget.currentlyVerified
                        ? StatusTone.success
                        : StatusTone.warning,
                    showDot: false,
                    fontSize: 10.5,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _phoneController,
                        enabled: !controlsDisabled,
                        keyboardType: TextInputType.phone,
                        maxLength: 12,
                        style: AppTheme.tabularStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Số điện thoại',
                          hintText: 'VD: 0912345678 hoặc +84912345678',
                          prefixIcon: Icon(Icons.phone_outlined),
                          counterText: '',
                        ),
                        onChanged: (_) {
                          if (_error != null) {
                            setState(() => _error = null);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: (controlsDisabled || _resendSeconds > 0)
                            ? null
                            : _sendOtp,
                        icon: _sending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.sms_outlined, size: 18),
                        label: Text(
                          _sending
                              ? 'Đang gửi mã...'
                              : _resendSeconds > 0
                              ? 'Gửi lại sau ${_resendSeconds}s'
                              : (hasSent ? 'Gửi lại mã OTP' : 'Gửi mã OTP'),
                        ),
                      ),
                    ],
                  ),
                ),

                if (hasSent) ...[
                  const SizedBox(height: 12),
                  RevoSectionCard(
                    title: 'Nhập mã OTP 6 chữ số',
                    icon: Icons.pin_outlined,
                    trailing: Text(
                      _expiresSeconds > 0
                          ? 'Hết hạn ${_formatClock(_expiresSeconds)}'
                          : 'Đã hết hạn',
                      style: AppTheme.tabularStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _expiresSeconds > 0
                            ? AppColors.warningText
                            : AppColors.dangerText,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Mã đã gửi tới ${_challenge!.maskedTarget.isEmpty ? _sentPhone : _challenge!.maskedTarget}.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _otpController,
                          enabled: !controlsDisabled,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: AppTheme.tabularStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 8,
                            color: AppColors.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            hintText: '••••••',
                            counterText: '',
                          ),
                          onChanged: (_) {
                            if (_error != null) {
                              setState(() => _error = null);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: controlsDisabled ? null : _verifyOtp,
                          icon: _verifying
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                ),
                          label: Text(
                            _verifying
                                ? 'Đang xác minh...'
                                : 'Xác minh số điện thoại',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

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
                              fontSize: 12.5,
                              color: AppColors.dangerText,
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
        ),
      ),
    );
  }
}
