import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../core/network/api_error.dart';
import '../../auth/providers/auth_provider.dart';
import '../../report/screens/my_reports_screen.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback onChangePassword;

  const ProfileScreen({super.key, required this.onChangePassword});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _service = ProfileService();

  UserProfile? _profile;

  bool _isLoading = true;
  bool _isEditing = false;

  String? _errorMessage;

  static const primaryColor = Color(0xFF17664E);

  @override
  void initState() {
    super.initState();

    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final profile = await _service.getMyProfile();

      if (!mounted) return;

      setState(() {
        _profile = profile;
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

  void _onProfileSaved(UserProfile profile) {
    setState(() {
      _profile = profile;
      _isEditing = false;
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

  Widget _avatar(UserProfile profile) {
    const placeholder = Icon(
      Icons.person_outline,
      size: 48,
      color: primaryColor,
    );

    return Container(
      width: 82,
      height: 82,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
      ),
      child: ClipOval(
        child: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
            ? Image.network(
                profile.avatarUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return placeholder;
                },
              )
            : placeholder,
      ),
    );
  }

  Widget _header(UserProfile profile) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: primaryColor,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          _avatar(profile),

          const SizedBox(height: 16),

          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 6),

          Text(
            profile.isAdmin ? 'Quản trị viên' : 'Thành viên Revo',
            style: const TextStyle(color: Color(0xFFDCEDE1)),
          ),

          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              profile.isRestricted
                  ? 'Tài khoản đang bị hạn chế'
                  : profile.status == 'ACTIVE'
                  ? 'Tài khoản đang hoạt động'
                  : profile.status,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactTile({
    required IconData icon,
    required String title,
    required String? value,
    required bool verified,
    bool showVerification = true,
  }) {
    return ListTile(
      leading: Icon(icon, color: primaryColor),
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),

          Text(value ?? 'Chưa cập nhật'),

          if (value != null && showVerification) ...[
            const SizedBox(height: 4),

            Text(
              verified ? 'Đã xác minh' : 'Chưa xác minh',
              style: TextStyle(
                fontSize: 12,
                color: verified ? primaryColor : Colors.grey,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _messageBox(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1D6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFF946200)),

          const SizedBox(width: 10),

          Expanded(child: Text(message)),
        ],
      ),
    );
  }

  Widget _accountActions(UserProfile profile, AuthProvider auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle('Quản lý tài khoản'),

        Card(
          margin: EdgeInsets.zero,
          color: Colors.white,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: primaryColor),
                title: const Text('Chỉnh sửa hồ sơ'),
                trailing: const Icon(Icons.chevron_right),
                enabled: !auth.isLoading,
                onTap: auth.isLoading
                    ? null
                    : () {
                        setState(() {
                          _isEditing = true;
                        });
                      },
              ),

              if (!profile.isAdmin) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.flag_outlined, color: primaryColor),
                  title: const Text('Báo cáo & khiếu nại của tôi'),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: !auth.isLoading,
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

              ListTile(
                leading: const Icon(Icons.lock_outline, color: primaryColor),
                title: const Text('Đổi mật khẩu'),
                trailing: const Icon(Icons.chevron_right),
                enabled: !auth.isLoading,
                onTap: auth.isLoading ? null : widget.onChangePassword,
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        _logoutButton(auth),

        if (auth.errorMessage != null) _messageBox(auth.errorMessage!),
      ],
    );
  }

  Widget _logoutButton(AuthProvider auth) {
    return OutlinedButton.icon(
      onPressed: auth.isLoading ? null : _logout,
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFB3261E),
        side: const BorderSide(color: Color(0xFFB3261E)),
        minimumSize: const Size.fromHeight(50),
      ),
      icon: const Icon(Icons.logout),
      label: Text(auth.isLoading ? 'Đang xử lý...' : 'Đăng xuất'),
    );
  }

  Widget _buildProfile(UserProfile profile, AuthProvider auth) {
    return RefreshIndicator(
      onRefresh: _loadProfile,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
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

          _sectionTitle('Thông tin liên hệ'),

          Card(
            margin: EdgeInsets.zero,
            color: Colors.white,
            child: Column(
              children: [
                _contactTile(
                  icon: Icons.email_outlined,
                  title: 'Email',
                  value: profile.email,
                  verified: profile.emailVerified,
                ),

                const Divider(height: 1),

                _contactTile(
                  icon: Icons.phone_outlined,
                  title: 'Số điện thoại',
                  value: profile.phone,
                  verified: profile.phoneVerified,
                  showVerification: false,
                ),
              ],
            ),
          ),

          _sectionTitle('Địa chỉ nhận hàng'),

          Card(
            margin: EdgeInsets.zero,
            color: Colors.white,
            child: ListTile(
              leading: const Icon(
                Icons.location_on_outlined,
                color: primaryColor,
              ),
              title: Text(
                profile.fullAddress.isEmpty
                    ? 'Chưa cập nhật địa chỉ'
                    : profile.fullAddress,
              ),
            ),
          ),

          _accountActions(profile, auth),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final profile = _profile;

    if (_isEditing && profile != null) {
      return EditProfileScreen(
        profile: profile,
        onSaved: _onProfileSaved,
        onBack: () {
          setState(() {
            _isEditing = false;
          });
        },
      );
    }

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
                      const Icon(Icons.cloud_off_outlined, size: 56),

                      const SizedBox(height: 16),

                      Text(_errorMessage!, textAlign: TextAlign.center),

                      const SizedBox(height: 20),

                      FilledButton(
                        onPressed: _loadProfile,
                        child: const Text('Thử lại'),
                      ),

                      const SizedBox(height: 20),

                      _logoutButton(auth),

                      if (auth.errorMessage != null)
                        _messageBox(auth.errorMessage!),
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
