import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/thousands_dot_formatter.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/pagination_bar.dart';
import '../../../shared/widgets/report_form_bottom_sheet.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../../shared/widgets/ward_picker_bottom_sheet.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/widgets/chat_inbox_button.dart';
import '../../location/models/location_models.dart';
import '../../notification/widgets/notification_bell_button.dart';
import '../models/listing_models.dart';
import '../services/listing_service.dart';
import '../widgets/listing_card.dart';
import 'listing_detail_screen.dart';
import 'listing_editor_screen.dart';

class ListingListScreen extends StatefulWidget {
  final bool mine;
  final int? sellerId;
  final Future<void> Function(int)? onDestination;

  const ListingListScreen({
    super.key,
    this.mine = false,
    this.sellerId,
    this.onDestination,
  });

  @override
  State<ListingListScreen> createState() => _ListingListScreenState();
}

class _ListingListScreenState extends State<ListingListScreen> {
  static const int _pageSize = 20;

  final _service = ListingService();
  final _bellKey = GlobalKey<NotificationBellButtonState>();
  final _scrollController = ScrollController();

  final _search = TextEditingController();

  final List<Listing> _items = [];
  List<ProductCategory> _categories = [];

  ListingSeller? _seller;

  int? _selectedCategoryId;
  String _condition = 'ALL';
  String _status = 'ALL';
  String? _selectedWard;
  int? _minPriceValue;
  int? _maxPriceValue;

  Map<String, dynamic> _filters = {};

  int _page = 0;
  int _total = 0;

  bool _loading = false;
  bool _actionBusy = false;

  String? _error;

  bool get _isHome => !widget.mine && widget.sellerId == null;

  int get _totalPages => _total <= 0 ? 0 : (_total / _pageSize).ceil();

  int get _activeFilterCount =>
      (_condition != 'ALL' ? 1 : 0) +
      (_selectedWard != null && _selectedWard!.trim().isNotEmpty ? 1 : 0) +
      (_minPriceValue != null || _maxPriceValue != null ? 1 : 0);

  bool get _hasActiveFilters =>
      _filters.isNotEmpty || _selectedCategoryId != null;

  @override
  void initState() {
    super.initState();
    _load(targetPage: 0);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _search.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _applyFilters() async {
    if (_loading) return;

    if (_minPriceValue != null &&
        _maxPriceValue != null &&
        _minPriceValue! > _maxPriceValue!) {
      _notify('Giá tối thiểu không được lớn hơn giá tối đa.');
      return;
    }

    _filters = {
      if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
      if (_selectedCategoryId != null) 'categoryId': _selectedCategoryId,
      if (_minPriceValue != null) 'minPrice': _minPriceValue,
      if (_maxPriceValue != null) 'maxPrice': _maxPriceValue,
      if (_condition != 'ALL') 'condition': _condition,
      if (_selectedWard != null && _selectedWard!.trim().isNotEmpty) ...{
        'province': kHcmProvince,
        'ward': _selectedWard!.trim(),
      },
    };

    FocusScope.of(context).unfocus();

    await _load(targetPage: 0, scrollToTop: true);
  }

  Future<void> _clearFilters() async {
    setState(() {
      _search.clear();
      _selectedCategoryId = null;
      _condition = 'ALL';
      _selectedWard = null;
      _minPriceValue = null;
      _maxPriceValue = null;
    });

    await _applyFilters();
  }

  Future<void> _openHomeFilterSheet() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();

    final result = await showModalBottomSheet<_HomeFilterDraft>(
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
      builder: (_) => _HomeFilterBottomSheet(
        initialCondition: _condition,
        initialWard: _selectedWard,
        initialMinPrice: _minPriceValue,
        initialMaxPrice: _maxPriceValue,
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      _condition = result.condition;
      _selectedWard = result.ward;
      _minPriceValue = result.minPrice;
      _maxPriceValue = result.maxPrice;
    });

    await _applyFilters();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _load({int targetPage = 0, bool scrollToTop = false}) async {
    if (_loading) return;

    if (scrollToTop) {
      _scrollToTop();
    }

    final isFirstPage = targetPage == 0;

    setState(() {
      _loading = true;
      _error = null;
      _page = targetPage;
      _items.clear();
      if (isFirstPage) {
        _total = 0;
      }
    });

    try {
      if (isFirstPage && _isHome) {
        if (context.read<AuthProvider>().isAuthenticated) {
          _bellKey.currentState?.reload();
        }

        final categories = await _service.getCategories();

        if (!mounted) return;

        _categories = categories;
      }

      if (isFirstPage && widget.sellerId != null) {
        final seller = await _service.getSeller(widget.sellerId!);

        if (!mounted) return;

        _seller = seller;
      }

      late final ListingPage result;

      if (widget.mine) {
        if (_status == 'ADMIN_HIDDEN') {
          final raw = await _service.getMyListings(
            page: targetPage,
            status: 'ALL',
          );
          final hiddenOnly = raw.items.where((e) => e.isAdminHidden).toList();
          result = ListingPage(
            items: hiddenOnly,
            page: raw.page,
            hasNext: raw.hasNext,
            totalElements: hiddenOnly.length,
          );
        } else {
          result = await _service.getMyListings(
            page: targetPage,
            status: _status,
          );
        }
      } else if (widget.sellerId != null) {
        result = await _service.getSellerListings(
          widget.sellerId!,
          page: targetPage,
          status: _status,
        );
      } else {
        result = await _service.search(page: targetPage, filters: _filters);
      }

      if (!mounted) return;

      if (result.items.isEmpty && result.totalElements > 0 && targetPage > 0) {
        setState(() {
          _loading = false;
        });
        await _load(targetPage: 0, scrollToTop: true);
        return;
      }

      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _page = result.page;
        _total = result.totalElements;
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

  Future<void> _openDetail(Listing listing) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListingDetailScreen(listingId: listing.id),
      ),
    );

    if (mounted) {
      await _load(targetPage: _page);
    }
  }

  Future<void> _openEditor({Listing? listing}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ListingEditorScreen(listing: listing)),
    );
    if (mounted && changed == true) {
      await _load(targetPage: 0, scrollToTop: true);
    }
  }

  Future<void> _quickOwnerAction(Listing listing, String action) async {
    if (_actionBusy || _loading) return;

    final title = switch (action) {
      'hide' => 'Ẩn tin đăng',
      'restore' => 'Mở bán lại',
      'mark_sold' => 'Đóng tin (không còn sẵn có)',
      'delete' => 'Xóa tin đăng',
      _ => '',
    };

    final message = switch (action) {
      'hide' => 'Bài đăng sẽ tạm ẩn khỏi danh sách công khai.',
      'restore' => 'Bài đăng sẽ hiển thị công khai trở lại.',
      'mark_sold' =>
        'Đóng tin khi sản phẩm không còn sẵn có. Tất cả yêu cầu mua đang chờ (PENDING) sẽ tự động kết thúc. Thao tác này không cộng vào điểm uy tín bán hàng.',
      'delete' => 'Bài đăng sẽ bị xóa khỏi danh sách quản lý.',
      _ => '',
    };

    final confirmed = await showConfirmDialog(
      context,
      title: '$title?',
      message: message,
      confirmText: switch (action) {
        'hide' => 'Ẩn tin',
        'restore' => 'Mở bán lại',
        'mark_sold' => 'Đóng tin',
        _ => 'Xóa tin',
      },
      destructive: action == 'delete',
    );

    if (!confirmed || !mounted) return;

    setState(() {
      _actionBusy = true;
    });

    try {
      switch (action) {
        case 'hide':
          await _service.hideListing(listing.id);
        case 'restore':
          await _service.restoreListing(listing.id);
        case 'mark_sold':
          await _service.markSold(listing.id);
        case 'delete':
          await _service.deleteListing(listing.id);
      }

      if (!mounted) return;
      _notify('$title thành công.');
      await _load(targetPage: _page);
    } catch (e) {
      if (!mounted) return;
      _notify(ApiError.message(e));
    } finally {
      if (mounted) {
        setState(() {
          _actionBusy = false;
        });
      }
    }
  }

  Widget _pillChip({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.pillBorder,
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  List<String> get _activeFilterParts {
    final parts = <String>[];
    if (_selectedWard != null && _selectedWard!.trim().isNotEmpty) {
      parts.add(_selectedWard!.trim());
    }
    if (_condition != 'ALL') {
      parts.add(_condition == 'NEW' ? 'Mới' : 'Đã qua sử dụng');
    }
    if (_minPriceValue != null || _maxPriceValue != null) {
      final minS = _minPriceValue != null
          ? formatPrice(_minPriceValue!)
          : '0 đ';
      final maxS = _maxPriceValue != null
          ? formatPrice(_maxPriceValue!)
          : 'trở lên';
      parts.add('$minS – $maxS');
    }
    return parts;
  }

  Widget _searchHeader() {
    final filterCount = _activeFilterCount;
    final activeParts = _activeFilterParts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Thanh tìm kiếm bo tròn trên nền xanh Primary khớp AppBar
        ColoredBox(
          color: AppColors.primary,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.pillBorder,
                    ),
                    padding: const EdgeInsets.only(left: 14, right: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search,
                          size: 20,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _search,
                            enabled: !_loading,
                            maxLength: 100,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (_) => _applyFilters(),
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Tìm sản phẩm, thương hiệu...',
                              hintStyle: TextStyle(
                                fontSize: 13.5,
                                color: AppColors.textMuted,
                              ),
                              counterText: '',
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tìm kiếm',
                          onPressed: _loading ? null : _applyFilters,
                          icon: const Icon(
                            Icons.arrow_forward,
                            size: 19,
                            color: AppColors.primary,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Material(
                      color: filterCount > 0
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.16),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _openHomeFilterSheet,
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            Icons.tune,
                            size: 21,
                            color: filterCount > 0
                                ? AppColors.primary
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    if (filterCount > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 18,
                            minHeight: 18,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.primary,
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$filterCount',
                            style: AppTheme.tabularStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Thanh danh mục chip ngang (B01 GET /categories)
        if (_categories.isNotEmpty)
          Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: _pillChip(
                      label: 'Tất cả',
                      selected: _selectedCategoryId == null,
                      onTap: _loading
                          ? null
                          : () {
                              if (_selectedCategoryId == null) return;
                              setState(() {
                                _selectedCategoryId = null;
                              });
                              _applyFilters();
                            },
                    ),
                  ),
                  for (final cat in _categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: _pillChip(
                        label: cat.name,
                        selected: _selectedCategoryId == cat.id,
                        onTap: _loading
                            ? null
                            : () {
                                setState(() {
                                  _selectedCategoryId =
                                      _selectedCategoryId == cat.id
                                      ? null
                                      : cat.id;
                                });
                                _applyFilters();
                              },
                      ),
                    ),
                ],
              ),
            ),
          ),

        // Thanh tóm tắt kết quả + tóm tắt bộ lọc
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$_total',
                        style: AppTheme.tabularStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const TextSpan(
                        text: ' sản phẩm',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (activeParts.isNotEmpty)
                        TextSpan(
                          text: ' · ${activeParts.join(' · ')}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_hasActiveFilters)
                TextButton(
                  onPressed: _loading ? null : _clearFilters,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Xóa lọc',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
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

  Widget _sellerProfileCard(ListingSeller seller) {
    final reputation = seller.reputation;
    final currentUser = context.watch<AuthProvider>().user;
    final canReportSeller =
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.status == 'ACTIVE' &&
        currentUser.emailVerified &&
        currentUser.id != seller.id;

    final sellerDenom = reputation?.seller.denominator ?? 0;
    final buyerDenom = reputation?.buyer.denominator ?? 0;

    return RevoSectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: seller.avatarUrl != null && seller.avatarUrl!.isNotEmpty
                    ? Image.network(
                        seller.avatarUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Text(
                            _initials(seller.fullName),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          _initials(seller.fullName),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      seller.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      seller.joinedAt == null
                          ? 'Thành viên Revo · TP.HCM'
                          : 'Tham gia: ${formatIsoDateOnly(seller.joinedAt!.split('T').first)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (reputation != null) const ReputationInfoButton(),
            ],
          ),

          if (reputation != null) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            ReputationRoleStrip(reputation: reputation),
            const SizedBox(height: 10),
            ReputationMetricGrid(reputation: reputation, showTopDivider: false),
            const SizedBox(height: 10),
            if (sellerDenom == 0 && buyerDenom == 0)
              const ReputationAlertBanner(
                tone: StatusTone.neutral,
                icon: Icons.info_outline,
                message:
                    'Tài khoản chưa có lịch sử giao dịch để tính tỷ lệ uy tín.',
              )
            else
              ReputationRoleDetailBox(reputation: reputation),
          ],

          if (canReportSeller) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerBorder),
                ),
                onPressed: _loading
                    ? null
                    : () async {
                        final submitted = await ReportFormBottomSheet.show(
                          context,
                          reportType: 'USER_REPORT',
                          reportedUserId: seller.id,
                          reportedUserName: seller.fullName,
                        );
                        if (submitted == true && mounted) {
                          _notify('Đã gửi báo cáo người dùng thành công.');
                        }
                      },
                icon: const Icon(Icons.flag_outlined, size: 17),
                label: const Text('Báo cáo người dùng'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _managementHeader() {
    final seller = _seller;

    final statuses = <String, String>{
      'ALL': 'Tất cả',
      'AVAILABLE': 'Đang bán',
      if (widget.mine) 'IN_TRANSACTION': 'Đang giao dịch',
      if (widget.mine) 'HIDDEN': 'Đã ẩn',
      if (widget.mine) 'ADMIN_HIDDEN': 'Quản trị ẩn',
      'SOLD': 'Đã bán / Đóng',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (seller != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: _sellerProfileCard(seller),
          ),

        Container(
          margin: EdgeInsets.only(top: seller != null ? 10 : 0),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              top: BorderSide(color: AppColors.border, width: 1),
              bottom: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                for (final entry in statuses.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: _pillChip(
                      label: entry.value,
                      selected: _status == entry.key,
                      onTap: _loading
                          ? null
                          : () {
                              setState(() {
                                _status = entry.key;
                              });
                              _load(targetPage: 0, scrollToTop: true);
                            },
                    ),
                  ),
              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$_total',
                  style: AppTheme.tabularStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const TextSpan(
                  text: ' tin đăng',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _myListingCard(Listing listing) {
    final metaParts = <String>[
      if (listing.brand != null && listing.brand!.trim().isNotEmpty)
        listing.brand!.trim(),
      listing.conditionGradeShortLabel,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(13),
        onTap: () => _openDetail(listing),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge.fromStatus(
                  listing.isAdminHidden ? 'ADMIN_HIDDEN' : listing.status,
                  label: listing.statusLabel,
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: AppRadius.innerBorder,
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: ListingPhoto(url: listing.coverUrl),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          height: 1.32,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            formatPrice(listing.listedPrice),
                            style: AppTheme.tabularStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                          if (!listing.allowNegotiation)
                            const StatusBadge(
                              label: 'Giá cố định',
                              tone: StatusTone.neutral,
                              showDot: false,
                              fontSize: 10,
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                            ),
                          if (listing.hasVideoMedia)
                            const StatusBadge(
                              label: 'Video',
                              tone: StatusTone.info,
                              icon: Icons.videocam_outlined,
                              fontSize: 10,
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (listing.isAdminHidden) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.dangerBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: AppColors.dangerText,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        listing.lockReason != null &&
                                listing.lockReason!.trim().isNotEmpty
                            ? 'Quản trị viên đã ẩn: ${listing.lockReason!.trim()}'
                            : 'Quản trị viên đã ẩn bài đăng này. Không thể tự mở bán lại.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.dangerText,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (listing.canEdit ||
                listing.canHide ||
                listing.canRestore ||
                listing.canDelete ||
                listing.canMarkSold) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1),
              ),
              Row(
                children: [
                  if (listing.canEdit)
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _actionBusy
                              ? null
                              : () => _openDetail(listing),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text('Chi tiết'),
                        ),
                      ),
                    ),
                  if (listing.canHide) ...[
                    if (listing.canEdit) const SizedBox(width: 7),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _actionBusy
                              ? null
                              : () => _quickOwnerAction(listing, 'hide'),
                          icon: const Icon(
                            Icons.visibility_off_outlined,
                            size: 15,
                          ),
                          label: const Text('Ẩn'),
                        ),
                      ),
                    ),
                  ],
                  if (listing.canRestore && !listing.isAdminHidden) ...[
                    if (listing.canEdit) const SizedBox(width: 7),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _actionBusy
                              ? null
                              : () => _quickOwnerAction(listing, 'restore'),
                          icon: const Icon(Icons.visibility_outlined, size: 15),
                          label: const Text('Mở bán lại'),
                        ),
                      ),
                    ),
                  ],
                  if (listing.canDelete) ...[
                    if (listing.canEdit ||
                        listing.canHide ||
                        (listing.canRestore && !listing.isAdminHidden))
                      const SizedBox(width: 7),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.dangerText,
                            side: const BorderSide(
                              color: AppColors.dangerBorder,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _actionBusy
                              ? null
                              : () => _quickOwnerAction(listing, 'delete'),
                          icon: const Icon(Icons.delete_outline, size: 15),
                          label: const Text('Xóa'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (listing.canMarkSold) ...[
                const SizedBox(height: 7),
                SizedBox(
                  height: 36,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: _actionBusy
                        ? null
                        : () => _quickOwnerAction(listing, 'mark_sold'),
                    icon: const Icon(Icons.block_outlined, size: 15),
                    label: const Text('Đóng tin (không còn sẵn có)'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: RevoSectionCard(
          child: Column(
            children: [
              const Icon(
                Icons.error_outline,
                size: 36,
                color: AppColors.dangerText,
              ),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.dangerText,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () {
                  _load(targetPage: _page);
                },
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: RevoSectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: Column(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 46,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              const Text(
                'Không có sản phẩm phù hợp.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              if (_isHome && _hasActiveFilters) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _clearFilters,
                  child: const Text('Xóa bộ lọc'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (_totalPages > 1) {
      return PaginationBar(
        currentPage: _page,
        totalPages: _totalPages,
        loading: _loading,
        onPageChanged: (page) => _load(targetPage: page, scrollToTop: true),
      );
    }

    return const SizedBox(height: 24);
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = context.watch<AuthProvider>().isAuthenticated;

    return Scaffold(
      appBar: AppBar(
        title: _isHome
            ? const Text.rich(
                TextSpan(
                  text: 'revo',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                  children: [
                    TextSpan(
                      text: '.',
                      style: TextStyle(color: AppColors.logoAccent),
                    ),
                  ],
                ),
              )
            : Text(widget.mine ? 'Tin đăng của tôi' : 'Hồ sơ thành viên'),
        backgroundColor: _isHome ? AppColors.primary : AppColors.surface,
        foregroundColor: _isHome ? Colors.white : AppColors.textPrimary,
        shape: _isHome
            ? const Border()
            : const Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
        actions: [
          if (_isHome && isAuthenticated) const ChatInboxButton(),
          if (_isHome && isAuthenticated) NotificationBellButton(key: _bellKey),
          if (widget.mine)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton.icon(
                onPressed: _loading ? null : () => _openEditor(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Đăng bán'),
              ),
            ),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading
                ? null
                : () => _load(targetPage: 0, scrollToTop: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _load(targetPage: 0),
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _isHome ? _searchHeader() : _managementHeader(),
              ),
              if (_items.isNotEmpty)
                widget.mine
                    ? SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) => _myListingCard(_items[index]),
                            childCount: _items.length,
                          ),
                        ),
                      )
                    : SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisExtent: 278,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                              ),
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final listing = _items[index];

                            return ListingCard(
                              listing: listing,
                              showStatus: !_isHome,
                              onTap: () => _openDetail(listing),
                            );
                          }, childCount: _items.length),
                        ),
                      ),
              SliverToBoxAdapter(child: _footer()),
            ],
          ),
        ),
      ),
      bottomNavigationBar: widget.onDestination == null
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  top: BorderSide(color: AppColors.border, width: 1),
                ),
              ),
              child: NavigationBar(
                selectedIndex: 0,
                onDestinationSelected: (index) async {
                  if (index == 0) return;

                  await widget.onDestination!(index);

                  if (mounted) {
                    await _load(targetPage: _page);
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: 'Trang chủ',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.list_alt_outlined),
                    selectedIcon: Icon(Icons.list_alt),
                    label: 'Bài đăng',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.add_box_outlined),
                    selectedIcon: Icon(Icons.add_box),
                    label: 'Đăng bán',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.shopping_bag_outlined),
                    selectedIcon: Icon(Icons.shopping_bag),
                    label: 'Giao dịch',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: 'Tài khoản',
                  ),
                ],
              ),
            ),
    );
  }
}

class _HomeFilterDraft {
  final String condition;
  final String? ward;
  final int? minPrice;
  final int? maxPrice;

  const _HomeFilterDraft({
    required this.condition,
    required this.ward,
    required this.minPrice,
    required this.maxPrice,
  });
}

class _HomeFilterBottomSheet extends StatefulWidget {
  final String initialCondition;
  final String? initialWard;
  final int? initialMinPrice;
  final int? initialMaxPrice;

  const _HomeFilterBottomSheet({
    required this.initialCondition,
    required this.initialWard,
    required this.initialMinPrice,
    required this.initialMaxPrice,
  });

  @override
  State<_HomeFilterBottomSheet> createState() => _HomeFilterBottomSheetState();
}

class _HomeFilterBottomSheetState extends State<_HomeFilterBottomSheet> {
  late String _condition;
  String? _ward;
  late final TextEditingController _minCtrl;
  late final TextEditingController _maxCtrl;

  @override
  void initState() {
    super.initState();
    _condition = widget.initialCondition;
    _ward = widget.initialWard;
    _minCtrl = TextEditingController(
      text: widget.initialMinPrice != null
          ? ThousandsDotInputFormatter.formatInt(widget.initialMinPrice!)
          : '',
    );
    _maxCtrl = TextEditingController(
      text: widget.initialMaxPrice != null
          ? ThousandsDotInputFormatter.formatInt(widget.initialMaxPrice!)
          : '',
    );
    _minCtrl.addListener(_onPriceChanged);
    _maxCtrl.addListener(_onPriceChanged);
  }

  @override
  void dispose() {
    _minCtrl.removeListener(_onPriceChanged);
    _maxCtrl.removeListener(_onPriceChanged);
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  void _onPriceChanged() {
    setState(() {});
  }

  int? get _parsedMin => ThousandsDotInputFormatter.parse(_minCtrl.text);

  int? get _parsedMax => ThousandsDotInputFormatter.parse(_maxCtrl.text);

  String? get _priceError {
    final minText = _minCtrl.text.trim();
    final maxText = _maxCtrl.text.trim();
    if (minText.isNotEmpty && (_parsedMin == null || _parsedMin! <= 0)) {
      return 'Giá từ phải là số nguyên dương.';
    }
    if (maxText.isNotEmpty && (_parsedMax == null || _parsedMax! <= 0)) {
      return 'Giá đến phải là số nguyên dương.';
    }
    if (_parsedMin != null &&
        _parsedMax != null &&
        _parsedMin! > _parsedMax!) {
      return 'Giá tối thiểu không được lớn hơn giá tối đa.';
    }
    return null;
  }

  Future<void> _pickWard() async {
    FocusScope.of(context).unfocus();
    final selection = await WardPickerBottomSheet.show(
      context,
      selectedWard: _ward,
      allowAllOption: true,
      allOptionLabel: 'Tất cả TP.HCM',
    );
    if (selection != null && mounted) {
      setState(() {
        _ward = selection.ward;
      });
    }
  }

  Widget _condButton(String value, String label) {
    final selected = _condition == value;
    return Expanded(
      child: Material(
        color: selected ? AppColors.primary : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.borderStrong,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            setState(() {
              _condition = value;
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final priceError = _priceError;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Bộ lọc sản phẩm',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _condition = 'ALL';
                        _ward = null;
                        _minCtrl.clear();
                        _maxCtrl.clear();
                      });
                    },
                    child: const Text('Đặt lại'),
                  ),
                ],
              ),
              const Divider(height: 1),
              const SizedBox(height: 14),
              const Text(
                'Tình trạng',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _condButton('ALL', 'Tất cả'),
                  const SizedBox(width: 8),
                  _condButton('NEW', 'Mới'),
                  const SizedBox(width: 8),
                  _condButton('USED', 'Đã dùng'),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Khu vực (TP.HCM)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: _ward != null ? AppColors.primarySoft : AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.inputBorder,
                  side: BorderSide(
                    color: _ward != null
                        ? AppColors.primary
                        : AppColors.borderStrong,
                    width: _ward != null ? 1.25 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _pickWard,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 20,
                          color: _ward != null
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _ward ?? 'Tất cả TP.HCM',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _ward != null
                                      ? AppColors.primary
                                      : AppColors.textPrimary,
                                ),
                              ),
                              const Text(
                                'Chọn trong danh sách 102 phường/xã TP.HCM',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.search,
                          size: 19,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Khoảng giá (VND)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _minCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsDotInputFormatter()],
                      maxLength: 23,
                      style: AppTheme.tabularStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'Giá từ',
                        suffixText: 'đ',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _maxCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [ThousandsDotInputFormatter()],
                      maxLength: 23,
                      style: AppTheme.tabularStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        labelText: 'Giá đến',
                        suffixText: 'đ',
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
              if (priceError != null) ...[
                const SizedBox(height: 8),
                Text(
                  priceError,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.dangerText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Đóng'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: priceError != null
                          ? null
                          : () {
                              Navigator.pop(
                                context,
                                _HomeFilterDraft(
                                  condition: _condition,
                                  ward: _ward,
                                  minPrice: _parsedMin,
                                  maxPrice: _parsedMax,
                                ),
                              );
                            },
                      child: const Text('Áp dụng bộ lọc'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
