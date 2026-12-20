import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../listing/models/listing_models.dart';
import '../../report/screens/my_reports_screen.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import 'edit_profile_screen.dart';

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

      if (!profile.isAdmin && reputation == null) {
        try {
          reputation = await _service.getUserReputation(profile.id);
        } catch (e) {
          reputationError = ApiError.message(e);
        }
      }

      if (!mounted) return;

      setState(() {
        _profile = profile;
        _reputation = profile.isAdmin ? null : reputation;
        _reputationError = profile.isAdmin ? null : reputationError;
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

  Widget _repCell(String value, String label, {bool muted = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: AppRadius.innerBorder,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: muted
                    ? Colors.white.withValues(alpha: 0.72)
                    : Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.82),
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reputationBreakdownRow(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTheme.tabularStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget? _buildReputationSection(UserProfile profile) {
    if (profile.isAdmin) return null;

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
          Expanded(
            child: Text(
              'Không thể tải chỉ số uy tín lúc này.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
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
      final fulfillmentRate = rep.seller.fulfillmentRate;
      final receiveRate = rep.buyer.receiveRate;
      final noHistoryAtAll = fulfillmentRate == null && receiveRate == null;
      final missingPartialHistory =
          !noHistoryAtAll && (fulfillmentRate == null || receiveRate == null);

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _repCell(
                  fulfillmentRate == null
                      ? '—'
                      : '${fulfillmentRate.toStringAsFixed(1)}%',
                  'Tỷ lệ giao thành công',
                  muted: fulfillmentRate == null,
                ),
                const SizedBox(width: 8),
                _repCell(
                  receiveRate == null
                      ? '—'
                      : '${receiveRate.toStringAsFixed(1)}%',
                  'Tỷ lệ nhận hàng',
                  muted: receiveRate == null,
                ),
                const SizedBox(width: 8),
                _repCell('${rep.totalCompletedOrders}', 'Đơn hoàn thành'),
              ],
            ),
          ),
          if (noHistoryAtAll) ...[
            const SizedBox(height: 8),
            const Text(
              'Chưa có lịch sử giao dịch để tính tỷ lệ uy tín.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ] else if (missingPartialHistory) ...[
            const SizedBox(height: 8),
            const Text(
              'Chưa có lịch sử giao dịch ở một số vai trò.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.dividerSoft),
            ),
            child: Column(
              children: [
                _reputationBreakdownRow(
                  'Bán thành công / Trả hàng / Hủy do người bán',
                  '${rep.seller.completedSalesCount} / '
                      '${rep.seller.returnedSalesCount} / '
                      '${rep.seller.sellerFaultCanceledCount}',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Divider(height: 1),
                ),
                _reputationBreakdownRow(
                  'Mua thành công / Giao thất bại / Hủy do người mua',
                  '${rep.buyer.completedPurchasesCount} / '
                      '${rep.buyer.deliveryFailedCount} / '
                      '${rep.buyer.buyerFaultCanceledCount}',
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel('Chỉ số uy tín'),
        RevoSectionCard(padding: const EdgeInsets.all(14), child: content),
      ],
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
              'Một số chức năng giao dịch không khả dụng.',
            ),

          if (!profile.isAdmin && !profile.hasPhone)
            _messageBox(
              'Hãy cập nhật số điện thoại để có thể '
              'sử dụng các chức năng giao dịch.',
            ),

          ?reputationSection,

          _sectionLabel('Thông tin liên hệ & Địa chỉ TP.HCM'),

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
                ),
                const Divider(height: 1),
                _infoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Địa chỉ nhận hàng',
                  value: address.isEmpty ? 'Chưa cập nhật địa chỉ' : address,
                  muted: address.isEmpty,
                ),
              ],
            ),
          ),

          _sectionLabel('Quản lý tài khoản'),

          RevoSectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _actionRow(
                  icon: Icons.edit_outlined,
                  label: 'Chỉnh sửa hồ sơ',
                  onTap: auth.isLoading
                      ? null
                      : () => _openEditProfile(profile),
                ),
                if (!profile.isAdmin) ...[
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
                ],
                const Divider(height: 1),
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
