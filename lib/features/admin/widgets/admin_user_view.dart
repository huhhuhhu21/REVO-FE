import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/status_filter_bottom_sheet.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/admin_models.dart';
import '../screens/admin_action_screen.dart';
import '../services/admin_service.dart';

/// Danh sách người dùng cho ADMIN (`E13 GET /admin/users`, hỗ trợ `E07–E08`).
class AdminUserView extends StatefulWidget {
  const AdminUserView({super.key});

  @override
  State<AdminUserView> createState() => AdminUserViewState();
}

class AdminUserViewState extends State<AdminUserView> {
  static const List<StatusFilterOption> _statusOptions = [
    StatusFilterOption(
      value: 'ALL',
      label: 'Tất cả trạng thái',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'ACTIVE',
      label: 'Đang hoạt động',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'RESTRICTED',
      label: 'Đang bị hạn chế',
      tone: StatusTone.danger,
    ),
    StatusFilterOption(
      value: 'PENDING_VERIFICATION',
      label: 'Chưa xác minh email',
      tone: StatusTone.warning,
    ),
  ];

  final _service = AdminService();
  final _searchController = TextEditingController();
  final List<AdminUserItem> _items = [];

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _error;

  String _query = '';
  String _status = 'ALL';
  String _role = 'ALL';
  bool? _phoneVerified;
  bool _hasPendingReports = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> reload() => _load(reset: true);

  Future<void> _load({required bool reset}) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _page = 0;
        _total = 0;
        _hasNext = false;
      }
    });

    try {
      final nextPage = reset ? 0 : _page + 1;
      final result = await _service.getAdminUsers(
        page: nextPage,
        query: _query,
        status: _status,
        role: _role,
        phoneVerified: _phoneVerified,
        hasPendingReports: _hasPendingReports ? true : null,
      );

      if (!mounted) return;

      setState(() {
        _items.addAll(result.items);
        _page = result.page;
        _total = result.totalElements;
        _hasNext = result.hasNext;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _applySearch() async {
    FocusScope.of(context).unfocus();
    final trimmed = _searchController.text.trim();
    if (trimmed.length > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Từ khóa tìm kiếm tối đa 100 ký tự.')),
      );
      return;
    }
    _query = trimmed;
    await _load(reset: true);
  }

  Future<void> _openFilterSheet() async {
    if (_loading) return;

    String tempStatus = _status;
    String tempRole = _role;
    bool? tempPhoneVerified = _phoneVerified;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Bộ lọc người dùng',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              tempStatus = 'ALL';
                              tempRole = 'ALL';
                              tempPhoneVerified = null;
                            });
                          },
                          child: const Text('Đặt lại'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Trạng thái tài khoản',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final opt in _statusOptions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: tempStatus == opt.value
                              ? AppColors.primarySoft
                              : AppColors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                            side: BorderSide(
                              color: tempStatus == opt.value
                                  ? AppColors.primary
                                  : AppColors.border,
                              width: tempStatus == opt.value ? 1.4 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () =>
                                setModalState(() => tempStatus = opt.value),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: opt.value == 'ALL'
                                          ? AppColors.textMuted
                                          : AppColors.paletteFor(
                                              opt.tone,
                                            ).foreground,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      opt.label,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: tempStatus == opt.value
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: tempStatus == opt.value
                                            ? AppColors.primary
                                            : AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (tempStatus == opt.value)
                                    const Icon(
                                      Icons.check_circle,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    const Text(
                      'Xác minh số điện thoại',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'ALL', label: Text('Tất cả')),
                        ButtonSegment(value: 'TRUE', label: Text('Đã xác minh')),
                        ButtonSegment(value: 'FALSE', label: Text('Chưa XM')),
                      ],
                      selected: {
                        tempPhoneVerified == null
                            ? 'ALL'
                            : (tempPhoneVerified! ? 'TRUE' : 'FALSE'),
                      },
                      showSelectedIcon: false,
                      onSelectionChanged: (values) {
                        final v = values.first;
                        setModalState(() {
                          tempPhoneVerified = v == 'ALL' ? null : (v == 'TRUE');
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Vai trò',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'ALL', label: Text('Tất cả')),
                        ButtonSegment(value: 'USER', label: Text('Thành viên')),
                        ButtonSegment(value: 'SHIPPER', label: Text('Vận chuyển')),
                        ButtonSegment(value: 'ADMIN', label: Text('Quản trị')),
                      ],
                      selected: {tempRole},
                      showSelectedIcon: false,
                      onSelectionChanged: (values) {
                        setModalState(() => tempRole = values.first);
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('Áp dụng bộ lọc'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (applied == true && mounted) {
      setState(() {
        _status = tempStatus;
        _role = tempRole;
        _phoneVerified = tempPhoneVerified;
      });
      await _load(reset: true);
    }
  }

  Future<void> _runAction(AdminAction action, int targetId) async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => AdminActionScreen(action: action, targetId: targetId),
      ),
    );
    if (!mounted) return;
    if (result != null && result.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result)));
    }
    await reload();
  }

  Future<void> _openCreateShipperDialog() async {
    if (_loading) return;
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    bool submitting = false;
    String? dialogError;

    final created = await showDialog<AdminUserItem>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Tạo tài khoản Shipper'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: nameCtrl,
                        enabled: !submitting,
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên',
                          prefixIcon: Icon(Icons.badge_outlined, size: 19),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Vui lòng nhập họ tên.'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: emailCtrl,
                        enabled: !submitting,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email đăng nhập',
                          prefixIcon: Icon(Icons.email_outlined, size: 19),
                        ),
                        validator: (v) {
                          final value = v?.trim() ?? '';
                          if (value.isEmpty || !value.contains('@')) {
                            return 'Email không hợp lệ.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: phoneCtrl,
                        enabled: !submitting,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Số điện thoại',
                          hintText: '09xxxxxxxx',
                          prefixIcon: Icon(Icons.phone_outlined, size: 19),
                        ),
                        validator: (v) {
                          final value = v?.trim() ?? '';
                          if (!RegExp(r'^(?:0[0-9]{9}|\+84[0-9]{9})$')
                              .hasMatch(value)) {
                            return 'Số điện thoại không hợp lệ.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: passwordCtrl,
                        enabled: !submitting,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Mật khẩu',
                          hintText: 'Tối thiểu 8 ký tự',
                          prefixIcon: Icon(Icons.lock_outline, size: 19),
                        ),
                        validator: (v) => (v == null || v.length < 8)
                            ? 'Mật khẩu phải từ 8 ký tự trở lên.'
                            : null,
                      ),
                      if (dialogError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          dialogError!,
                          style: const TextStyle(
                            color: AppColors.dangerText,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() {
                            submitting = true;
                            dialogError = null;
                          });
                          try {
                            final item = await _service.createShipper(
                              fullName: nameCtrl.text,
                              email: emailCtrl.text,
                              phone: phoneCtrl.text,
                              password: passwordCtrl.text,
                            );
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext, item);
                            }
                          } catch (e) {
                            setDialogState(() {
                              submitting = false;
                              dialogError = ApiError.message(e);
                            });
                          }
                        },
                  child: Text(submitting ? 'Đang tạo...' : 'Tạo Shipper'),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
    passwordCtrl.dispose();

    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã tạo tài khoản Shipper ${created.fullName} · #${created.id}.'),
        ),
      );
      await reload();
    }
  }

  Future<void> _toggleShipperStatus(AdminUserItem shipper) async {
    if (_loading) return;
    final locking = !shipper.isRestricted;
    final nextStatus = locking ? 'RESTRICTED' : 'ACTIVE';

    final confirmed = await showConfirmDialog(
      context,
      title: locking ? 'Khóa tài khoản Shipper?' : 'Mở khóa tài khoản Shipper?',
      message: locking
          ? 'Khóa tài khoản ${shipper.fullName} và thu hồi toàn bộ phiên đăng nhập. '
                'Hệ thống sẽ từ chối nếu shipper đang giữ đơn đang giao hoặc đơn trả đang chuyển hoàn.'
          : 'Kích hoạt lại tài khoản vận chuyển ${shipper.fullName}.',
      cancelText: 'Hủy',
      confirmText: locking ? 'Khóa tài khoản' : 'Mở khóa',
      destructive: locking,
    );

    if (!confirmed || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await _service.updateShipperStatus(shipper.id, nextStatus);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            locking
                ? 'Đã khóa tài khoản Shipper #${shipper.id}.'
                : 'Đã mở khóa tài khoản Shipper #${shipper.id}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ApiError.message(e))));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
        await reload();
      }
    }
  }

  String _dropdownLabel() {
    final parts = <String>[];
    if (_status != 'ALL') {
      final opt = _statusOptions.firstWhere(
        (e) => e.value == _status,
        orElse: () => _statusOptions.first,
      );
      parts.add(opt.label.split(' (').first);
    }
    if (_phoneVerified != null) {
      parts.add(_phoneVerified! ? 'SĐT đã XM' : 'SĐT chưa XM');
    }
    if (_role != 'ALL') {
      parts.add(switch (_role) {
        'USER' => 'Thành viên',
        'SHIPPER' => 'Vận chuyển',
        'ADMIN' => 'Quản trị',
        _ => _role,
      });
    }
    return parts.isEmpty ? 'Trạng thái & SĐT' : parts.join(' · ');
  }

  bool get _hasDropdownFilters =>
      _status != 'ALL' || _phoneVerified != null || _role != 'ALL';

  StatusTone? _dropdownDotTone() {
    if (!_hasDropdownFilters) return null;
    if (_status != 'ALL') {
      return AppColors.toneForStatus(_status);
    }
    return StatusTone.info;
  }

  Widget _filters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: TextField(
            controller: _searchController,
            enabled: !_loading,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _applySearch(),
            decoration: InputDecoration(
              hintText: 'Tìm tên, email, SĐT hoặc ID...',
              prefixIcon: const Icon(Icons.person_search_outlined, size: 20),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_searchController.text.isNotEmpty || _query.isNotEmpty)
                    IconButton(
                      tooltip: 'Xóa',
                      onPressed: _loading
                          ? null
                          : () {
                              _searchController.clear();
                              _query = '';
                              _load(reset: true);
                            },
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  IconButton(
                    tooltip: 'Tìm kiếm',
                    onPressed: _loading ? null : _applySearch,
                    icon: const Icon(Icons.arrow_forward, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: StatusFilterDropdownButton(
                  label: _dropdownLabel(),
                  active: _hasDropdownFilters,
                  dotTone: _dropdownDotTone(),
                  onTap: _loading ? null : _openFilterSheet,
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: _hasPendingReports
                    ? AppColors.dangerBg
                    : AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.inputBorder,
                  side: BorderSide(
                    color: _hasPendingReports
                        ? AppColors.dangerText
                        : AppColors.borderStrong,
                    width: _hasPendingReports ? 1.25 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _loading
                      ? null
                      : () {
                          setState(() {
                            _hasPendingReports = !_hasPendingReports;
                          });
                          _load(reset: true);
                        },
                  child: SizedBox(
                    height: 38,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.flag_outlined,
                            size: 15,
                            color: _hasPendingReports
                                ? AppColors.dangerText
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Có báo cáo chờ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _hasPendingReports
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: _hasPendingReports
                                  ? AppColors.dangerText
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$_total người dùng',
                  style: AppTheme.tabularStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: _loading ? null : _openCreateShipperDialog,
                icon: const Icon(Icons.local_shipping_outlined, size: 16),
                label: const Text('+ Tạo Shipper'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _userCard(AdminUserItem user) {
    final mod = user.moderation;
    final restriction = user.activeRestriction;
    final locationText = [
      user.ward,
      user.province,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(', ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.fullName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'ID #${user.id} · ${user.roleLabel}',
                        style: AppTheme.tabularStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge.fromStatus(user.status),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: user.emailVerified ? 'Email đã XM' : 'Email chưa XM',
                  tone: user.emailVerified
                      ? StatusTone.success
                      : StatusTone.neutral,
                  showDot: false,
                  fontSize: 10.5,
                ),
                StatusBadge(
                  label: user.phoneVerified ? 'SĐT đã XM' : 'SĐT chưa XM',
                  tone: user.phoneVerified
                      ? StatusTone.success
                      : StatusTone.warning,
                  showDot: false,
                  fontSize: 10.5,
                ),
                if (mod.pendingReportsCount > 0)
                  StatusBadge(
                    label: '${mod.pendingReportsCount} báo cáo chờ',
                    tone: StatusTone.danger,
                    showDot: false,
                    fontSize: 10.5,
                  ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            if (user.email != null && user.email!.isNotEmpty)
              _kv('Email', user.email!),
            if (user.phone != null && user.phone!.isNotEmpty)
              _kv('Số điện thoại', user.phone!, tabular: true),
            if (locationText.isNotEmpty) _kv('Khu vực', locationText),
            if (!user.isShipper && !user.isAdmin) ...[
              _kv(
                'Tin đăng',
                '${mod.totalListingsCount} tổng · ${mod.activeListingsCount} mở bán · ${mod.adminHiddenListingsCount} ẩn',
                tabular: true,
              ),
              _kv(
                'Báo cáo & Hạn chế',
                '${mod.totalReportsAgainstCount} báo cáo · ${mod.totalRestrictionsCount} lần hạn chế',
                tabular: true,
              ),
            ],
            _kv(
              'Ngày tham gia',
              formatTransactionDate(user.createdAt),
              tabular: true,
            ),
            if (restriction != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.dangerBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hạn chế đang hiệu lực · #${restriction.restrictionId}',
                      style: AppTheme.tabularStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.dangerText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      restriction.reason,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.dangerText,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (user.isShipper) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: user.isRestricted
                    ? FilledButton.icon(
                        onPressed: _loading
                            ? null
                            : () => _toggleShipperStatus(user),
                        icon: const Icon(Icons.lock_open_outlined, size: 17),
                        label: const Text('Mở khóa tài khoản Shipper'),
                      )
                    : OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.dangerText,
                          side: const BorderSide(color: AppColors.dangerBorder),
                        ),
                        onPressed: _loading
                            ? null
                            : () => _toggleShipperStatus(user),
                        icon: const Icon(Icons.block_outlined, size: 17),
                        label: const Text('Khóa tài khoản Shipper'),
                      ),
              ),
            ],
            if (user.canRestrict ||
                (user.canReleaseRestriction && restriction != null)) ...[
              const SizedBox(height: 10),
              if (user.canRestrict)
                SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.dangerText,
                      side: const BorderSide(color: AppColors.dangerBorder),
                    ),
                    onPressed: _loading
                        ? null
                        : () => _runAction(AdminAction.restrictUser, user.id),
                    icon: const Icon(Icons.person_off_outlined, size: 17),
                    label: const Text('Hạn chế tài khoản'),
                  ),
                ),
              if (user.canReleaseRestriction && restriction != null)
                SizedBox(
                  height: 40,
                  child: FilledButton.icon(
                    onPressed: _loading
                        ? null
                        : () => _runAction(
                            AdminAction.releaseRestriction,
                            restriction.restrictionId,
                          ),
                    icon: const Icon(Icons.lock_open_outlined, size: 17),
                    label: const Text('Gỡ hạn chế'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kv(String label, String value, {bool tabular = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: tabular
                  ? AppTheme.tabularStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    )
                  : const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return RevoSectionCard(
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _load(reset: _items.isEmpty),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return const RevoSectionCard(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Column(
          children: [
            Icon(Icons.people_outline, size: 44, color: AppColors.textMuted),
            SizedBox(height: 10),
            Text(
              'Không có người dùng phù hợp.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    if (_hasNext) {
      return Center(
        child: OutlinedButton(
          onPressed: () => _load(reset: false),
          child: const Text('Xem thêm'),
        ),
      );
    }
    return const SizedBox(height: 20);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: reload,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _filters()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _userCard(_items[index]),
                childCount: _items.length,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            sliver: SliverToBoxAdapter(child: _footer()),
          ),
        ],
      ),
    );
  }
}
