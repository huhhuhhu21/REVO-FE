import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/status_filter_bottom_sheet.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../../bank/models/bank_models.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../notification/widgets/notification_bell_button.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';
import '../widgets/admin_category_view.dart';
import '../widgets/admin_dashboard_view.dart';
import '../widgets/admin_moderation_view.dart';
import '../widgets/admin_report_view.dart';
import '../widgets/admin_transfer_sheet.dart';
import '../widgets/admin_user_view.dart';
import 'admin_action_screen.dart';
import 'admin_late_payment_refund_screen.dart';

class AdminScreen extends StatefulWidget {
  final Future<void> Function() onOpenProfile;

  const AdminScreen({super.key, required this.onOpenProfile});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _service = AdminService();
  final _searchController = TextEditingController();

  final _dashboardKey = GlobalKey<AdminDashboardViewState>();
  final _moderationKey = GlobalKey<AdminModerationViewState>();
  final _reportKey = GlobalKey<AdminReportViewState>();
  final _userKey = GlobalKey<AdminUserViewState>();
  final _categoryKey = GlobalKey<AdminCategoryViewState>();
  final _bellKey = GlobalKey<NotificationBellButtonState>();

  final List<TransactionRecord> _items = [];

  int _tab =
      0; // 0: Tổng quan, 1: Đơn hàng, 2: Trả hàng, 3: Kiểm duyệt, 4: Quản trị
  int _moderationSubTab = 0; // 0: Báo cáo, 1: Người dùng, 2: Bài đăng
  int _manageSubTab = 0; // 0: Hạn chế, 1: Danh mục
  int _page = 0;
  int _total = 0;

  bool _loading = false;
  bool _hasNext = false;
  bool _activeOnly = true;
  bool _onlySettleable = false;

  String _status = 'ALL';
  String _codStatus = 'ALL';

  String? _idFilter;
  String? _error;

  static const List<StatusFilterOption> _orderStatusOptions = [
    StatusFilterOption(
      value: 'ALL',
      label: 'Tất cả trạng thái',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'PENDING_PAYMENT',
      label: 'Chờ thanh toán',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'PENDING_PICKUP',
      label: 'Chờ lấy hàng',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'IN_TRANSIT',
      label: 'Đang giao hàng',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'CANCEL_PENDING',
      label: 'Chờ chuyển hoàn',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'DELIVERED',
      label: 'Đã giao hàng',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'COMPLETED',
      label: 'Hoàn thành',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'CANCELED',
      label: 'Đã hủy',
      tone: StatusTone.danger,
    ),
    StatusFilterOption(
      value: 'RETURNED',
      label: 'Đã trả hàng',
      tone: StatusTone.warning,
    ),
  ];

  static const List<StatusFilterOption> _codStatusOptions = [
    StatusFilterOption(
      value: 'ALL',
      label: 'Tất cả trạng thái tiền',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'NOT_COLLECTED',
      label: 'Chưa thanh toán',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'HELD',
      label: 'Đang tạm giữ',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'SETTLED',
      label: 'Đã quyết toán',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'REFUND_PENDING',
      label: 'Chờ hoàn tiền',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'REFUNDED',
      label: 'Đã hoàn tiền',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'NO_COLLECTION',
      label: 'Không thu tiền',
      tone: StatusTone.neutral,
    ),
  ];

  static const List<StatusFilterOption> _returnStatusOptions = [
    StatusFilterOption(
      value: 'ALL',
      label: 'Tất cả trạng thái',
      tone: StatusTone.neutral,
    ),
    StatusFilterOption(
      value: 'PENDING_SELLER_RESPONSE',
      label: 'Chờ người bán phản hồi',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'PENDING',
      label: 'Chờ duyệt',
      tone: StatusTone.warning,
    ),
    StatusFilterOption(
      value: 'AWAITING_HANDOVER',
      label: 'Chờ bàn giao hàng trả',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'RETURNING',
      label: 'Đang chuyển hoàn',
      tone: StatusTone.info,
    ),
    StatusFilterOption(
      value: 'RETURNED',
      label: 'Đã hoàn tất trả hàng',
      tone: StatusTone.success,
    ),
    StatusFilterOption(
      value: 'REJECTED',
      label: 'Đã từ chối',
      tone: StatusTone.danger,
    ),
    StatusFilterOption(
      value: 'HANDOVER_EXPIRED',
      label: 'Quá hạn bàn giao trả',
      tone: StatusTone.neutral,
    ),
  ];

  List<TransactionRecord> get _visibleItems {
    if (_tab == 1 && _onlySettleable) {
      return _items.where((o) => o.flag('canSettleCod')).toList();
    }
    return _items;
  }

  bool get _usesRecordsList =>
      _tab == 1 || _tab == 2 || (_tab == 4 && _manageSubTab == 0);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refreshCurrentTab() async {
    _bellKey.currentState?.reload();

    switch (_tab) {
      case 0:
        await _dashboardKey.currentState?.reload();
      case 3 when _moderationSubTab == 0:
        await _reportKey.currentState?.reload();
      case 3 when _moderationSubTab == 1:
        await _userKey.currentState?.reload();
      case 3:
        await _moderationKey.currentState?.reload();
      case 4 when _manageSubTab == 1:
        await _categoryKey.currentState?.reload();
      default:
        await _load(reset: true);
    }
  }

  Future<void> _load({required bool reset}) async {
    if (_loading || !_usesRecordsList) return;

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

      final result = await (switch (_tab) {
        1 => _service.getOrders(
          page: nextPage,
          status: _onlySettleable ? 'COMPLETED' : _status,
          codStatus: _onlySettleable ? 'HELD' : _codStatus,
          orderId: _idFilter,
        ),
        2 => _service.getReturns(
          page: nextPage,
          status: _status,
          orderId: _idFilter,
        ),
        _ => _service.getRestrictions(
          page: nextPage,
          activeOnly: _activeOnly,
          userId: _idFilter,
        ),
      });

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

  void _resetRecordFilters() {
    _items.clear();
    _page = 0;
    _total = 0;
    _hasNext = false;
    _status = 'ALL';
    _codStatus = 'ALL';
    _activeOnly = true;
    _onlySettleable = false;
    _searchController.clear();
    _idFilter = null;
    _error = null;
  }

  void _changeTab(int index) {
    if (_loading || index == _tab) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _tab = index;
      _resetRecordFilters();
    });

    if (_usesRecordsList) {
      _load(reset: true);
    }
  }

  void _changeManageSubTab(int subTab) {
    if (_loading || subTab == _manageSubTab) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _manageSubTab = subTab;
      if (subTab == 0) {
        _resetRecordFilters();
      }
    });

    if (subTab == 0) {
      _load(reset: true);
    }
  }

  Future<void> _search() async {
    if (_loading) return;

    final value = _searchController.text.trim();
    final id = int.tryParse(value);

    if (value.isNotEmpty && (id == null || id <= 0)) {
      _notify('Vui lòng nhập ID hợp lệ.');
      return;
    }

    FocusScope.of(context).unfocus();

    _idFilter = id?.toString();
    await _load(reset: true);
  }

  Future<void> _openAction(AdminAction action, {int? targetId}) async {
    if (_loading) return;

    final quickAction =
        action.requiresTime || action == AdminAction.approveReturn;

    // Các thao tác chỉ cần xác nhận.
    if (quickAction) {
      if (targetId == null) {
        _notify('Không xác định được ID.');
        return;
      }

      final confirmed = await showConfirmDialog(
        context,
        title: '${action.label}?',
        message:
            '${action.idLabel}: #$targetId\n\n'
            '${action.description}',
        cancelText: 'Hủy',
        confirmText: 'Xác nhận',
        destructive: action.destructive,
      );

      if (!confirmed || !mounted || _loading) return;

      setState(() {
        _loading = true;
        _error = null;
      });

      try {
        final result = await _service.execute(
          action,
          id: targetId.toString(),
          text: '',
          actualAt: action.requiresTime ? DateTime.now() : null,
        );

        if (!mounted) return;

        _notify(result);
      } catch (e) {
        if (!mounted) return;

        final status = e is DioException ? e.response?.statusCode : null;
        final uncertain = status == null || status >= 500 || status == 408;

        _notify(
          uncertain
              ? 'Chưa xác định được kết quả. '
                    'Vui lòng kiểm tra lại trạng thái.'
              : ApiError.message(e),
        );
      } finally {
        if (mounted) {
          setState(() {
            _loading = false;
          });

          await _load(reset: true);
        }
      }

      return;
    }

    // Các thao tác cần nhập ID hoặc lý do.
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => AdminActionScreen(action: action, targetId: targetId),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      _notify(result);
    }

    await _load(reset: true);
  }

  Widget _chip({
    required String label,
    required bool selected,
    bool soft = false,
    required VoidCallback? onTap,
  }) {
    final bg = selected
        ? (soft ? AppColors.primarySoft : AppColors.primary)
        : AppColors.surface;
    final fg = selected
        ? (soft ? AppColors.primary : Colors.white)
        : AppColors.textSecondary;
    final border = selected ? AppColors.primary : AppColors.border;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.pillBorder,
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openStatusDropdown(
    List<StatusFilterOption> options,
    String title,
  ) async {
    if (_loading) return;
    final chosen = await StatusFilterBottomSheet.show(
      context,
      title: title,
      options: options,
      selectedValue: _status,
    );
    if (chosen == null || !mounted) return;
    if (chosen == _status && !_onlySettleable) return;
    setState(() {
      _status = chosen;
      _onlySettleable = false;
    });
    _load(reset: true);
  }

  Future<void> _openCodDropdown() async {
    if (_loading) return;
    final chosen = await StatusFilterBottomSheet.show(
      context,
      title: 'Lọc trạng thái thanh toán',
      options: _codStatusOptions,
      selectedValue: _codStatus,
    );
    if (chosen == null || !mounted) return;
    if (chosen == _codStatus && !_onlySettleable) return;
    setState(() {
      _codStatus = chosen;
      _onlySettleable = false;
    });
    _load(reset: true);
  }

  Future<void> _settleCodManually(TransactionRecord order) async {
    if (_loading) return;
    final payoutBank = BankAccountInfo.tryParse(order.object('payoutBankAccount'));
    final sellerId = order.number('sellerId');
    final amount = order.number('sellerPayoutAmount') ?? 0;

    final completed = await AdminTransferSheet.show(
      context,
      transferType: 'SELLER_PAYOUT',
      orderId: order.id,
      amount: amount,
      recipientTitle: 'Người bán #${sellerId ?? '—'}',
      bankAccount: payoutBank,
      onConfirm: ({
        required String transferReference,
        String? proofImageUploadToken,
        String? note,
      }) async {
        await _service.settleCod(
          order.id,
          transferReference: transferReference,
          proofImageUploadToken: proofImageUploadToken,
          note: note,
        );
      },
    );

    if (completed == true && mounted) {
      _notify('Đã xác nhận quyết toán chuyển khoản cho đơn #${order.id}.');
      await _load(reset: true);
    }
  }

  Future<void> _refundOrderManually(TransactionRecord order) async {
    if (_loading) return;
    final refundBank = BankAccountInfo.tryParse(order.object('refundBankAccount'));
    final buyerId = order.number('buyerId');
    final amount = order.number('codAmount') ?? 0;

    final completed = await AdminTransferSheet.show(
      context,
      transferType: 'BUYER_REFUND',
      orderId: order.id,
      amount: amount,
      recipientTitle: 'Người mua #${buyerId ?? '—'}',
      bankAccount: refundBank,
      onConfirm: ({
        required String transferReference,
        String? proofImageUploadToken,
        String? note,
      }) async {
        await _service.refundOrder(
          order.id,
          transferReference: transferReference,
          proofImageUploadToken: proofImageUploadToken,
          note: note,
        );
      },
    );

    if (completed == true && mounted) {
      _notify('Đã xác nhận hoàn tiền cho đơn #${order.id}.');
      await _load(reset: true);
    }
  }

  Future<void> _openLatePaymentRefunds() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AdminLatePaymentRefundScreen(),
      ),
    );
    if (mounted) {
      await _refreshCurrentTab();
    }
  }

  StatusFilterOption _optionFor(
    List<StatusFilterOption> options,
    String value,
  ) {
    for (final opt in options) {
      if (opt.value == value) return opt;
    }
    return options.first;
  }

  Widget _quickToggleButton({
    required String label,
    required bool active,
    required IconData icon,
    StatusTone tone = StatusTone.warning,
    required VoidCallback? onTap,
  }) {
    final palette = AppColors.paletteFor(tone);
    return Material(
      color: active ? palette.background : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.inputBorder,
        side: BorderSide(
          color: active ? palette.foreground : AppColors.borderStrong,
          width: active ? 1.25 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 38,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active ? palette.foreground : AppColors.textSecondary,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? palette.foreground : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    final orderOpt = _optionFor(_orderStatusOptions, _status);
    final codOpt = _optionFor(_codStatusOptions, _codStatus);
    final returnOpt = _optionFor(_returnStatusOptions, _status);
    final visibleCount = _onlySettleable ? _visibleItems.length : _total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tìm theo ID + nút Hạn chế (ở tab Quản trị -> Hạn chế)
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  enabled: !_loading,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  style: AppTheme.tabularStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: _tab == 4
                        ? 'Tìm theo ID người dùng...'
                        : 'Tìm theo mã đơn hàng...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    suffixIcon: IconButton(
                      onPressed: _loading ? null : _search,
                      icon: const Icon(Icons.arrow_forward, size: 19),
                    ),
                  ),
                ),
              ),
              if (_tab == 4) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.dangerText,
                      side: const BorderSide(color: AppColors.dangerBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: _loading
                        ? null
                        : () => _openAction(AdminAction.restrictUser),
                    icon: const Icon(Icons.person_off_outlined, size: 17),
                    label: const Text('Hạn chế'),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Thanh Dropdown trạng thái + lọc nhanh (D03, D07, Hạn chế)
        Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              bottom: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_tab == 1) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: StatusFilterDropdownButton(
                          label: _onlySettleable
                              ? 'Hoàn thành · Chờ quyết toán'
                              : (_status == 'ALL'
                                    ? 'Trạng thái: Tất cả'
                                    : orderOpt.label),
                          active: _onlySettleable || _status != 'ALL',
                          dotTone: _onlySettleable
                              ? StatusTone.success
                              : (_status == 'ALL' ? null : orderOpt.tone),
                          onTap: _loading
                              ? null
                              : () => _openStatusDropdown(
                                  _orderStatusOptions,
                                  'Lọc trạng thái đơn hàng',
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _quickToggleButton(
                        label: 'Chờ quyết toán',
                        active: _onlySettleable,
                        icon: Icons.payments_outlined,
                        tone: StatusTone.success,
                        onTap: _loading
                            ? null
                            : () {
                                setState(() {
                                  _onlySettleable = !_onlySettleable;
                                  if (_onlySettleable) {
                                    _status = 'COMPLETED';
                                    _codStatus = 'HELD';
                                  } else {
                                    _status = 'ALL';
                                    _codStatus = 'ALL';
                                  }
                                });
                                _load(reset: true);
                              },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: StatusFilterDropdownButton(
                          label: _codStatus == 'ALL'
                              ? 'Thanh toán: Tất cả'
                              : 'Thanh toán: ${codOpt.label}',
                          active: _codStatus != 'ALL',
                          dotTone: _codStatus == 'ALL' ? null : codOpt.tone,
                          onTap: _loading ? null : _openCodDropdown,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _quickToggleButton(
                        label: 'Chờ hoàn tiền',
                        active:
                            !_onlySettleable && _codStatus == 'REFUND_PENDING',
                        icon: Icons.currency_exchange_outlined,
                        tone: StatusTone.warning,
                        onTap: _loading
                            ? null
                            : () {
                                setState(() {
                                  final turningOn =
                                      _onlySettleable ||
                                      _codStatus != 'REFUND_PENDING';
                                  _onlySettleable = false;
                                  if (turningOn) {
                                    _status = 'ALL';
                                    _codStatus = 'REFUND_PENDING';
                                  } else {
                                    _codStatus = 'ALL';
                                  }
                                });
                                _load(reset: true);
                              },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: _quickToggleButton(
                          label: 'Chờ chuyển hoàn',
                          active:
                              !_onlySettleable && _status == 'CANCEL_PENDING',
                          icon: Icons.undo_outlined,
                          tone: StatusTone.warning,
                          onTap: _loading
                              ? null
                              : () {
                                  setState(() {
                                    final turningOn =
                                        _onlySettleable ||
                                        _status != 'CANCEL_PENDING';
                                    _onlySettleable = false;
                                    if (turningOn) {
                                      _status = 'CANCEL_PENDING';
                                      _codStatus = 'ALL';
                                    } else {
                                      _status = 'ALL';
                                    }
                                  });
                                  _load(reset: true);
                                },
                        ),
                      ),
                      const SizedBox(width: 8),
                      _quickToggleButton(
                        label: 'VNPay muộn',
                        active: false,
                        icon: Icons.warning_amber_outlined,
                        tone: StatusTone.danger,
                        onTap: _loading ? null : _openLatePaymentRefunds,
                      ),
                    ],
                  ),
                ),
              ],
              if (_tab == 2)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: StatusFilterDropdownButton(
                          label: _status == 'ALL'
                              ? 'Trạng thái: Tất cả'
                              : returnOpt.label,
                          active: _status != 'ALL',
                          dotTone: _status == 'ALL' ? null : returnOpt.tone,
                          onTap: _loading
                              ? null
                              : () => _openStatusDropdown(
                                  _returnStatusOptions,
                                  'Lọc trạng thái trả hàng',
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _quickToggleButton(
                        label: 'Cần duyệt',
                        active: _status == 'PENDING',
                        icon: Icons.gavel_outlined,
                        tone: StatusTone.warning,
                        onTap: _loading
                            ? null
                            : () {
                                setState(() {
                                  _status = _status == 'PENDING'
                                      ? 'ALL'
                                      : 'PENDING';
                                });
                                _load(reset: true);
                              },
                      ),
                    ],
                  ),
                ),
              if (_tab == 4)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      _chip(
                        label: 'Đang hiệu lực',
                        selected: _activeOnly,
                        onTap: _loading || _activeOnly
                            ? null
                            : () {
                                setState(() {
                                  _activeOnly = true;
                                });
                                _load(reset: true);
                              },
                      ),
                      const SizedBox(width: 8),
                      _chip(
                        label: 'Tất cả lịch sử',
                        selected: !_activeOnly,
                        onTap: _loading || !_activeOnly
                            ? null
                            : () {
                                setState(() {
                                  _activeOnly = false;
                                });
                                _load(reset: true);
                              },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            '$visibleCount kết quả',
            style: AppTheme.tabularStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _line(String label, Object? value, {bool tabular = false}) {
    if (value == null || value.toString().isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Text(
              value.toString(),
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

  Widget _date(TransactionRecord record, String field, String label) {
    final value = record.text(field);
    return value == null
        ? const SizedBox.shrink()
        : _line(label, formatTransactionDate(value), tabular: true);
  }

  Widget _actionButton(
    TransactionRecord record,
    AdminAction action, {
    bool outlined = false,
  }) {
    final onPressed = _loading
        ? null
        : () => _openAction(action, targetId: record.id);

    if (action.destructive) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          height: 42,
          child: OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.dangerText,
              side: const BorderSide(color: AppColors.dangerBorder),
            ),
            child: Text(action.label, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    if (outlined) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          height: 42,
          child: OutlinedButton(
            onPressed: onPressed,
            child: Text(action.label, textAlign: TextAlign.center),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 42,
        child: FilledButton(
          onPressed: onPressed,
          child: Text(action.label, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  Widget _orderCard(TransactionRecord order) {
    final pendingCancellation = order.flag('hasCancellationPending');
    final pendingException = order.flag('hasPendingException');

    final paymentMethod = order.text('paymentMethod') ?? 'COD';
    final isOnline = paymentMethod == 'ONLINE';

    final price = order.number('transactionPrice');
    final shippingFee = order.number('shippingFee');
    final codAmount = order.number('codAmount');
    final platformFee = order.number('platformFeeAmount');
    final feeRate = order.decimal('platformFeeRate');
    final sellerPayout = order.number('sellerPayoutAmount');
    final shipperId = order.number('shipperId');

    final canSettleCod = order.flag('canSettleCod');
    final canRefund = order.flag('canRefund');
    final payoutBank = BankAccountInfo.tryParse(
      order.object('payoutBankAccount'),
    );
    final refundBank = BankAccountInfo.tryParse(
      order.object('refundBankAccount'),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Đơn #${order.id}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 6),
                StatusBadge(
                  label: paymentMethodShortLabel(paymentMethod),
                  tone: isOnline ? StatusTone.info : StatusTone.neutral,
                  showDot: false,
                  fontSize: 10.5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                ),
                const Spacer(),
                const SizedBox(width: 8),
                Flexible(
                  child: StatusBadge.fromStatus(
                    pendingCancellation ? 'CANCEL_PENDING' : order.status,
                    label: pendingCancellation
                        ? 'Chờ chuyển hoàn'
                        : order.statusLabel,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Người mua #${order.number('buyerId') ?? '—'} · '
              'Người bán #${order.number('sellerId') ?? '—'}'
              '${shipperId != null ? ' · Vận chuyển #$shipperId' : ''}'
              ' · ${order.codLabel}',
              style: AppTheme.tabularStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),

            // Tóm tắt tài chính gọn
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  if (price != null)
                    ReceiptRow(
                      label: 'Giá giao dịch',
                      value: formatPrice(price),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                  if (shippingFee != null)
                    ReceiptRow(
                      label: 'Phí giao hàng',
                      value: formatPrice(shippingFee),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                  if (codAmount != null)
                    ReceiptRow(
                      label: 'Tổng thanh toán',
                      value: formatPrice(codAmount),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                  if (platformFee != null)
                    ReceiptRow(
                      label: feeRate == null
                          ? 'Phí sàn'
                          : 'Phí sàn (${formatRatePercent(feeRate)})',
                      value: formatPrice(platformFee),
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                  if (sellerPayout != null)
                    ReceiptRow(
                      label: 'Thực nhận người bán',
                      value: formatPrice(sellerPayout),
                      valueColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _date(order, 'createdAt', 'Ngày tạo'),
            _date(order, 'pickedUpAt', 'Đã lấy hàng'),
            _date(order, 'deliveredAt', 'Đã giao hàng'),

            if (pendingException)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.dangerBorder),
                ),
                child: const Text(
                  'Đơn hàng đang có ngoại lệ chưa xử lý.',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dangerText,
                  ),
                ),
              ),

            if (canSettleCod) ...[
              if (payoutBank != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'TK nhận quyết toán: ${payoutBank.shortSummary} · ${payoutBank.accountHolder}',
                    style: AppTheme.tabularStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  height: 42,
                  child: FilledButton.icon(
                    onPressed: _loading
                        ? null
                        : () => _settleCodManually(order),
                    icon: const Icon(Icons.qr_code_2_outlined, size: 18),
                    label: const Text('Quyết toán VietQR'),
                  ),
                ),
              ),
            ],

            if (canRefund) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  refundBank != null
                      ? 'TK nhận hoàn tiền: ${refundBank.shortSummary} · ${refundBank.accountHolder}'
                      : 'Người mua chưa cập nhật tài khoản ngân hàng.',
                  style: AppTheme.tabularStyle(
                    fontSize: 11.5,
                    color: refundBank != null
                        ? AppColors.textSecondary
                        : AppColors.dangerText,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  height: 42,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.warningBanner,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _loading
                        ? null
                        : () => _refundOrderManually(order),
                    icon: const Icon(Icons.qr_code_2_outlined, size: 18),
                    label: const Text('Hoàn tiền VietQR'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _viewEvidence(String url) {
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        return Dialog(
          child: SizedBox(
            height: 400,
            width: double.infinity,
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ),
                Expanded(
                  child: InteractiveViewer(
                    child: ListingPhoto(url: url, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _evidenceGrid(List<String> images) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final url in images)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _viewEvidence(url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 78,
                height: 78,
                child: ListingPhoto(url: url),
              ),
            ),
          ),
      ],
    );
  }

  Widget _returnCard(TransactionRecord request) {
    final orderId = request.number('orderId');
    final buyerImages = request.strings('evidenceImages');
    final buyerVideoUrl = request.text('evidenceVideoUrl');
    final sellerAction = request.text('sellerResponseAction');
    final sellerResponse = request.text('sellerResponse');
    final sellerImages = request.strings('sellerEvidenceImages');
    final sellerVideoUrl = request.text('sellerEvidenceVideoUrl');
    final waitingSeller =
        request.status == 'PENDING_SELLER_RESPONSE' &&
        !request.flag('canApprove') &&
        !request.flag('canReject');

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Trả hàng #${request.id}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: StatusBadge.fromStatus(
                    request.status,
                    label: returnStatusLabel(
                      request.status,
                      roleInOrder: 'ADMIN',
                    ),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            _line(
              'Mã đơn hàng',
              orderId != null ? '#$orderId' : null,
              tabular: true,
            ),
            _line(
              'ID người mua',
              request.number('buyerId') != null
                  ? '#${request.number('buyerId')}'
                  : null,
              tabular: true,
            ),
            _date(request, 'createdAt', 'Ngày yêu cầu'),
            if (request.status == 'PENDING_SELLER_RESPONSE')
              _date(
                request,
                'sellerResponseDeadline',
                'Hạn người bán phản hồi',
              ),

            // Bằng chứng phía người mua
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '1. Khiếu nại & bằng chứng người mua',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    request.text('reason') ?? '—',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                  if (buyerImages.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _evidenceGrid(buyerImages),
                  ],
                  if (buyerVideoUrl != null && buyerVideoUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    VideoPreviewCard(
                      videoUrl: buyerVideoUrl,
                      label: 'Video bằng chứng người mua',
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),

            // Phản hồi / phản biện phía người bán
            if (sellerAction != null && sellerAction.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: sellerAction == 'DISPUTE'
                      ? AppColors.warningBg
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: sellerAction == 'DISPUTE'
                        ? AppColors.warningBorder
                        : AppColors.successBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '2. Phản hồi người bán',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: sellerAction == 'AGREE'
                              ? 'Đồng ý'
                              : 'Phản biện',
                          tone: sellerAction == 'AGREE'
                              ? StatusTone.success
                              : StatusTone.warning,
                          showDot: false,
                          fontSize: 10.5,
                        ),
                      ],
                    ),
                    if (request.text('sellerRespondedAt') != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Phản hồi lúc: ${formatTransactionDate(request.text('sellerRespondedAt'))}',
                        style: AppTheme.tabularStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (sellerResponse != null &&
                        sellerResponse.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        sellerResponse,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (sellerImages.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _evidenceGrid(sellerImages),
                    ],
                    if (sellerVideoUrl != null &&
                        sellerVideoUrl.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      VideoPreviewCard(
                        videoUrl: sellerVideoUrl,
                        label: 'Video phản biện người bán',
                        compact: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],

            if (waitingSeller) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.infoBorder),
                ),
                child: const Text(
                  'Đang chờ người bán phản hồi. Quản trị viên xử lý sau khi người bán phản biện hoặc hết thời hạn.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.infoText,
                    height: 1.35,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 8),
            _line('Người xử lý', request.number('processedBy'), tabular: true),
            _line(
              'Vận chuyển phụ trách',
              request.number('returnShipperId') != null
                  ? '#${request.number('returnShipperId')}'
                  : null,
              tabular: true,
            ),
            _line('Ghi chú xử lý', request.text('adminReason')),
            _date(request, 'processedAt', 'Ngày xử lý'),
            _date(request, 'returnDeadline', 'Hạn bàn giao'),
            _date(request, 'handedOverAt', 'Đã bàn giao'),
            _date(request, 'returnedAt', 'Đã nhận lại hàng'),

            if (request.flag('canApprove') && request.flag('canReject')) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.dangerText,
                          side: const BorderSide(color: AppColors.dangerBorder),
                        ),
                        onPressed: _loading
                            ? null
                            : () => _openAction(
                                AdminAction.rejectReturn,
                                targetId: request.id,
                              ),
                        child: const Text('Từ chối'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: FilledButton(
                        onPressed: _loading
                            ? null
                            : () => _openAction(
                                AdminAction.approveReturn,
                                targetId: request.id,
                              ),
                        child: const Text('Chấp nhận'),
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              if (request.flag('canApprove'))
                _actionButton(request, AdminAction.approveReturn),
              if (request.flag('canReject'))
                _actionButton(request, AdminAction.rejectReturn),
            ],
          ],
        ),
      ),
    );
  }

  Widget _restrictionCard(TransactionRecord restriction) {
    final active = restriction.flag('active');

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Hạn chế #${restriction.id}',
                  style: AppTheme.tabularStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                StatusBadge(
                  label: active ? 'Đang hiệu lực' : 'Đã gỡ hạn chế',
                  tone: active ? StatusTone.danger : StatusTone.neutral,
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            _line(
              'ID người dùng',
              restriction.number('userId') != null
                  ? '#${restriction.number('userId')}'
                  : null,
              tabular: true,
            ),
            _line(
              'Người thực hiện',
              restriction.number('restrictedBy') != null
                  ? '#${restriction.number('restrictedBy')}'
                  : null,
              tabular: true,
            ),
            _date(restriction, 'restrictedAt', 'Thời điểm hạn chế'),
            if (restriction.text('reason') != null &&
                restriction.text('reason')!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Lý do: ${restriction.text('reason')}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (!active) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1),
              ),
              _line(
                'Người gỡ hạn chế',
                restriction.number('releasedBy') != null
                    ? '#${restriction.number('releasedBy')}'
                    : null,
                tabular: true,
              ),
              _line('Lý do gỡ', restriction.text('releaseReason')),
              _date(restriction, 'releasedAt', 'Thời điểm gỡ'),
            ],
            if (active)
              _actionButton(
                restriction,
                AdminAction.releaseRestriction,
                outlined: true,
              ),
          ],
        ),
      ),
    );
  }

  Widget _item(TransactionRecord record) {
    return switch (_tab) {
      1 => _orderCard(record),
      2 => _returnCard(record),
      _ => _restrictionCard(record),
    };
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
            const Icon(
              Icons.error_outline,
              size: 34,
              color: AppColors.dangerText,
            ),
            const SizedBox(height: 8),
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

    if (_visibleItems.isEmpty) {
      return const RevoSectionCard(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: Column(
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 44,
              color: AppColors.textMuted,
            ),
            SizedBox(height: 10),
            Text(
              'Không có dữ liệu phù hợp.',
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

  Widget _managementPage() {
    return Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.person_off_outlined, size: 18),
                  label: Text('Hạn chế'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.category_outlined, size: 18),
                  label: Text('Danh mục'),
                ),
              ],
              selected: {_manageSubTab},
              showSelectedIcon: false,
              onSelectionChanged: _loading
                  ? null
                  : (values) => _changeManageSubTab(values.first),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _manageSubTab == 0
              ? _recordsPage()
              : AdminCategoryView(key: _categoryKey),
        ),
      ],
    );
  }

  Widget _recordsPage() {
    final visible = _visibleItems;
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _filters()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _item(visible[index]),
                childCount: visible.length,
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

  Widget _moderationTabPage() {
    return Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.flag_outlined, size: 17),
                  label: Text('Báo cáo'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.people_outline, size: 17),
                  label: Text('Người dùng'),
                ),
                ButtonSegment(
                  value: 2,
                  icon: Icon(Icons.inventory_2_outlined, size: 17),
                  label: Text('Bài đăng'),
                ),
              ],
              selected: {_moderationSubTab},
              showSelectedIcon: false,
              onSelectionChanged: (values) {
                setState(() {
                  _moderationSubTab = values.first;
                });
              },
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_moderationSubTab) {
            0 => AdminReportView(key: _reportKey),
            1 => AdminUserView(key: _userKey),
            _ => AdminModerationView(key: _moderationKey),
          },
        ),
      ],
    );
  }

  Widget _body() {
    return switch (_tab) {
      0 => AdminDashboardView(key: _dashboardKey),
      3 => _moderationTabPage(),
      4 => _managementPage(),
      _ => _recordsPage(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: const Border(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text.rich(
              TextSpan(
                text: 'revo',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.15,
                ),
                children: [
                  TextSpan(
                    text: '.',
                    style: TextStyle(color: AppColors.logoAccent),
                  ),
                  TextSpan(
                    text: ' Quản trị',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Quản trị hệ thống',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.85),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          NotificationBellButton(
            key: _bellKey,
            onReturned: () {
              _refreshCurrentTab();
            },
          ),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _refreshCurrentTab,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Tài khoản',
            onPressed: _loading
                ? null
                : () async {
                    await widget.onOpenProfile();
                    if (mounted) {
                      await _refreshCurrentTab();
                    }
                  },
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: SafeArea(child: _body()),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _changeTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              selectedIcon: Icon(Icons.analytics),
              label: 'Tổng quan',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping),
              label: 'Đơn hàng',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_return_outlined),
              selectedIcon: Icon(Icons.assignment_return),
              label: 'Trả hàng',
            ),
            NavigationDestination(
              icon: Icon(Icons.shield_outlined),
              selectedIcon: Icon(Icons.shield),
              label: 'Kiểm duyệt',
            ),
            NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings),
              label: 'Quản trị',
            ),
          ],
        ),
      ),
    );
  }
}
