import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bank/screens/bank_account_screen.dart';
import '../../listing/models/listing_models.dart';
import '../../report/screens/my_reports_screen.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import 'edit_profile_screen.dart';
import 'phone_otp_screen.dart';
import 'user_statistics_screen.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback onChangePassword;
  final ProfileService? service;

  const ProfileScreen({
    super.key,
    required this.onChangePassword,
    this.service,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileService _service;

  UserProfile? _profile;
  UserReputation? _reputation;

  bool _isLoading = true;
  bool _isReputationLoading = false;

  String? _errorMessage;
  String? _reputationError;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ProfileService();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _reputationError = null;
    });

    try {
      final profile = await _service.getMyProfile();

      UserReputation? reputation = profile.reputation;
      String? reputationError;

      final isStaff = profile.isAdmin || profile.isShipper;

      if (!isStaff && reputation == null) {
        try {
          reputation = await _service.getUserReputation(profile.id);
        } catch (e) {
          reputationError = ApiError.message(e);
        }
      }

      if (!mounted) return;

      context.read<AuthProvider>().updateSessionUser(
        phoneVerified: profile.phoneVerified,
        fullName: profile.fullName,
      );

      setState(() {
        _profile = profile;
        _reputation = isStaff ? null : reputation;
        _reputationError = isStaff ? null : reputationError;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _retryReputation(int userId) async {
    if (_isReputationLoading) return;

    setState(() {
      _isReputationLoading = true;
      _reputationError = null;
    });

    try {
      final reputation = await _service.getUserReputation(userId);

      if (!mounted) return;

      setState(() {
        _reputation = reputation;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _reputationError = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isReputationLoading = false;
        });
      }
    }
  }

  Future<void> _openEditProfile(UserProfile profile) async {
    final updated = await Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(
        builder: (routeContext) => EditProfileScreen(
          profile: profile,
          onSaved: (saved) => Navigator.pop(routeContext, saved),
          onBack: () => Navigator.pop(routeContext),
        ),
      ),
    );

    if (updated == null || !mounted) return;

    setState(() {
      _profile = updated;
      if (updated.reputation != null) {
        _reputation = updated.reputation;
        _reputationError = null;
      }
      _errorMessage = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Cập nhật thông tin thành công.')),
    );
  }

  Future<void> _openPhoneOtp(UserProfile profile) async {
    final updated = await Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(
        builder: (_) => PhoneOtpScreen(
          initialPhone: profile.phone,
          currentlyVerified: profile.phoneVerified,
        ),
      ),
    );
    if (updated == null || !mounted) return;

    setState(() {
      _profile = updated;
      _errorMessage = null;
    });
  }

  Future<void> _openBankAccount(UserProfile profile) async {
    final updated = await Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(
        builder: (_) => BankAccountScreen(
          initialBankAccount: profile.bankAccount,
          isRestricted: profile.isRestricted,
        ),
      ),
    );
    if (updated == null || !mounted) return;

    setState(() {
      _profile = updated;
      _errorMessage = null;
    });
  }

  Future<void> _logout() async {
    final auth = context.read<AuthProvider>();

    final confirmed = await showConfirmDialog(
      context,
      title: 'Đăng xuất?',
      message: 'Bạn có chắc chắn muốn đăng xuất?',
      cancelText: 'Hủy',
      confirmText: 'Đăng xuất',
    );

    if (!confirmed || !mounted || auth.isLoading) {
      return;
    }

    await auth.logout();
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'R';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _avatar(UserProfile profile) {
    final fallback = Center(
      child: Text(
        _initials(profile.fullName),
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return Container(
      width: 58,
      height: 58,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
      ),
      clipBehavior: Clip.antiAlias,
      child: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
          ? Image.network(
              profile.avatarUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );
  }

  Widget _header(UserProfile profile) {
    final statusLabel = profile.isRestricted
        ? 'Tài khoản đang bị hạn chế'
        : profile.status == 'ACTIVE'
        ? 'Tài khoản đang hoạt động'
        : profile.status;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: AppRadius.cardBorder,
      ),
      child: Row(
        children: [
          _avatar(profile),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  profile.isAdmin
                      ? 'Quản trị viên Revo'
                      : profile.isShipper
                      ? 'Nhân viên vận chuyển Revo'
                      : 'Thành viên Revo · TP.HCM',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: profile.isRestricted
                        ? AppColors.warningBg
                        : Colors.white.withValues(alpha: 0.2),
                    borderRadius: AppRadius.pillBorder,
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: profile.isRestricted
                          ? AppColors.warningText
                          : Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8, left: 2),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
    Widget? trailing,
    bool tabular = false,
    bool muted = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 22, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: tabular
                      ? AppTheme.tabularStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: muted
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                        )
                      : TextStyle(
                          fontSize: 13.5,
                          fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
                          color: muted
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                          height: 1.35,
                        ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );
  }

  Widget _actionRow({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 21, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageBox(String message, {StatusTone tone = StatusTone.warning}) {
    final palette = AppColors.paletteFor(tone);
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: AppRadius.innerBorder,
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            tone == StatusTone.danger
                ? Icons.error_outline
                : Icons.info_outline,
            size: 18,
            color: palette.foreground,
          ),
          const SizedBox(width: 10),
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

  Widget _logoutButton(AuthProvider auth) {
    return SizedBox(
      height: AppSpacing.buttonHeight,
      child: OutlinedButton.icon(
        onPressed: auth.isLoading ? null : _logout,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.dangerText,
          side: const BorderSide(color: AppColors.dangerBorder),
        ),
        icon: const Icon(Icons.logout, size: 19),
        label: Text(auth.isLoading ? 'Đang xử lý...' : 'Đăng xuất'),
      ),
    );
  }

  Widget? _buildReputationSection(UserProfile profile) {
    if (profile.isAdmin || profile.isShipper) return null;

    final reputation = _reputation;
    if (reputation == null &&
        _reputationError == null &&
        !_isReputationLoading) {
      return null;
    }

    Widget content;
    if (_isReputationLoading) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    } else if (_reputationError != null && reputation == null) {
      content = Row(
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Không thể tải chỉ số uy tín lúc này.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => _retryReputation(profile.id),
            child: const Text('Thử lại'),
          ),
        ],
      );
    } else {
      final rep = reputation!;
      final sellerDenom = rep.seller.denominator;
      final buyerDenom = rep.buyer.denominator;

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReputationRoleStrip(reputation: rep),
          const SizedBox(height: 10),
          ReputationMetricGrid(reputation: rep, showTopDivider: false),
          const SizedBox(height: 10),
          if (sellerDenom == 0 && buyerDenom == 0)
            const ReputationAlertBanner(
              tone: StatusTone.neutral,
              icon: Icons.info_outline,
              message:
                  'Bạn chưa có lịch sử giao dịch để tính tỷ lệ uy tín. '
                  'Hoàn thành ít nhất $kMinReputationSampleOrders đơn ở mỗi vai trò để nhận xếp hạng.',
            )
          else
            ReputationRoleDetailBox(reputation: rep),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: RevoSectionCard(
        title: 'Chỉ số uy tín của bạn',
        icon: Icons.verified_user_outlined,
        trailing: const ReputationInfoButton(),
        padding: const EdgeInsets.all(14),
        child: content,
      ),
    );
  }

  Widget _buildProfile(UserProfile profile, AuthProvider auth) {
    final address = profile.fullAddress;
    final reputationSection = _buildReputationSection(profile);

    return RefreshIndicator(
      onRefresh: _loadProfile,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _header(profile),

          if (profile.isRestricted)
            _messageBox(
              'Tài khoản của bạn đang bị hạn chế. '
              'Bạn không thể chỉnh sửa thông tin cá nhân, đăng bán hoặc thực hiện giao dịch mới.',
              tone: StatusTone.danger,
            ),

          if (!profile.isAdmin &&
              !profile.isShipper &&
              !profile.phoneVerified &&
              !profile.isRestricted)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningBg,
                  borderRadius: AppRadius.innerBorder,
                  border: Border.all(color: AppColors.warningBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.phone_locked_outlined,
                          size: 18,
                          color: AppColors.warningText,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Hãy xác minh số điện thoại qua OTP để đăng tin và mua sản phẩm.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.warningText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => _openPhoneOtp(profile),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        icon: const Icon(Icons.sms_outlined, size: 17),
                        label: const Text('Xác minh SĐT ngay'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          ?reputationSection,

          if (!profile.isAdmin && !profile.isShipper && !profile.hasBankAccount)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: AppRadius.innerBorder,
                  border: Border.all(color: AppColors.infoBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.account_balance_outlined,
                          size: 18,
                          color: AppColors.infoText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            profile.isRestricted
                                ? 'Bổ sung tài khoản ngân hàng để nhận hoàn tiền cho các đơn hàng phát sinh.'
                                : 'Cập nhật tài khoản ngân hàng để đăng bán, thanh toán VNPay và nhận tiền quyết toán hoặc hoàn tiền.',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.infoText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => _openBankAccount(profile),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        icon: const Icon(Icons.credit_card_outlined, size: 17),
                        label: const Text('Cập nhật ngân hàng'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          _sectionLabel('Thông tin liên hệ & Địa chỉ'),

          RevoSectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _infoRow(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: profile.email ?? 'Chưa cập nhật',
                  muted: profile.email == null,
                  trailing: profile.email != null
                      ? StatusBadge(
                          label: profile.emailVerified
                              ? 'Đã xác minh'
                              : 'Chưa xác minh',
                          tone: profile.emailVerified
                              ? StatusTone.success
                              : StatusTone.neutral,
                          showDot: false,
                        )
                      : null,
                ),
                const Divider(height: 1),
                _infoRow(
                  icon: Icons.phone_outlined,
                  label: 'Số điện thoại',
                  value: profile.phone ?? 'Chưa cập nhật',
                  tabular: profile.phone != null,
                  muted: profile.phone == null,
                  trailing: !profile.isAdmin && !profile.isShipper
                      ? StatusBadge(
                          label: profile.phoneVerified
                              ? 'Đã xác minh'
                              : 'Chưa xác minh',
                          tone: profile.phoneVerified
                              ? StatusTone.success
                              : StatusTone.warning,
                          showDot: false,
                        )
                      : null,
                ),
                const Divider(height: 1),
                _infoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Địa chỉ nhận hàng',
                  value: address.isEmpty ? 'Chưa cập nhật địa chỉ' : address,
                  muted: address.isEmpty,
                ),
                if (!profile.isAdmin && !profile.isShipper) ...[
                  const Divider(height: 1),
                  _infoRow(
                    icon: Icons.account_balance_outlined,
                    label: 'Tài khoản ngân hàng',
                    value: profile.bankAccount != null
                        ? '${profile.bankAccount!.shortSummary}\n${profile.bankAccount!.accountHolder}'
                        : 'Chưa cập nhật tài khoản ngân hàng',
                    muted: !profile.hasBankAccount,
                    trailing: StatusBadge(
                      label: profile.hasBankAccount
                          ? 'Đã cập nhật'
                          : 'Chưa cập nhật',
                      tone: profile.hasBankAccount
                          ? StatusTone.success
                          : StatusTone.warning,
                      showDot: false,
                    ),
                  ),
                ],
              ],
            ),
          ),

          _sectionLabel('Quản lý tài khoản'),

          RevoSectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (!profile.isRestricted) ...[
                  _actionRow(
                    icon: Icons.edit_outlined,
                    label: 'Chỉnh sửa hồ sơ',
                    onTap: auth.isLoading
                        ? null
                        : () => _openEditProfile(profile),
                  ),
                  if (!profile.isAdmin && !profile.isShipper) ...[
                    const Divider(height: 1),
                    _actionRow(
                      icon: Icons.sms_outlined,
                      label: profile.phoneVerified
                          ? 'Đổi số điện thoại'
                          : 'Xác minh số điện thoại',
                      onTap: auth.isLoading
                          ? null
                          : () => _openPhoneOtp(profile),
                    ),
                  ],
                  const Divider(height: 1),
                ],
                if (!profile.isAdmin &&
                    !profile.isShipper &&
                    (!profile.isRestricted || !profile.hasBankAccount)) ...[
                  _actionRow(
                    icon: Icons.account_balance_outlined,
                    label: profile.hasBankAccount
                        ? 'Cập nhật tài khoản ngân hàng'
                        : 'Thêm tài khoản ngân hàng',
                    onTap: auth.isLoading
                        ? null
                        : () => _openBankAccount(profile),
                  ),
                  const Divider(height: 1),
                ],
                if (!profile.isAdmin && !profile.isShipper) ...[
                  _actionRow(
                    icon: Icons.bar_chart_outlined,
                    label: 'Thống kê cá nhân',
                    onTap: auth.isLoading
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const UserStatisticsScreen(),
                              ),
                            );
                          },
                  ),
                  const Divider(height: 1),
                  _actionRow(
                    icon: Icons.flag_outlined,
                    label: 'Báo cáo & khiếu nại của tôi',
                    onTap: auth.isLoading
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const MyReportsScreen(),
                              ),
                            );
                          },
                  ),
                  const Divider(height: 1),
                ],
                _actionRow(
                  icon: Icons.lock_outline,
                  label: 'Đổi mật khẩu',
                  onTap: auth.isLoading ? null : widget.onChangePassword,
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          _logoutButton(auth),

          if (auth.errorMessage != null)
            _messageBox(auth.errorMessage!, tone: StatusTone.danger),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final profile = _profile;

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: const Text('Tài khoản'),
        actions: [
          IconButton(
            onPressed: _isLoading || auth.isLoading ? null : _loadProfile,
            icon: const Icon(Icons.refresh),
            tooltip: 'Làm mới thông tin',
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_outlined,
                        size: 52,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _loadProfile,
                        child: const Text('Thử lại'),
                      ),
                      const SizedBox(height: 16),
                      _logoutButton(auth),
                      if (auth.errorMessage != null)
                        _messageBox(
                          auth.errorMessage!,
                          tone: StatusTone.danger,
                        ),
                    ],
                  ),
                ),
              )
            : profile == null
            ? const Center(child: Text('Không có dữ liệu hồ sơ.'))
            : _buildProfile(profile, auth),
      ),
    );
  }
}
