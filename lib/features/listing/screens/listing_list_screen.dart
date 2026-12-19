import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/widgets/pagination_bar.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/widgets/chat_inbox_button.dart';
import '../../location/models/location_models.dart';
import '../../location/widgets/ward_picker_field.dart';
import '../../notification/widgets/notification_bell_button.dart';
import '../../report/screens/report_form_screen.dart';
import '../models/listing_models.dart';
import '../services/listing_service.dart';
import '../widgets/listing_card.dart';
import 'listing_detail_screen.dart';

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
  final _minPrice = TextEditingController();
  final _maxPrice = TextEditingController();

  final List<Listing> _items = [];
  List<ProductCategory> _categories = [];

  ListingSeller? _seller;

  final Set<int> _selectedCategoryIds = {};
  Set<int> _appliedMultiCategoryIds = {};
  String _condition = 'ALL';
  String _status = 'ALL';
  String? _selectedWard;

  Map<String, dynamic> _filters = {};

  int _page = 0;
  int _total = 0;

  bool _loading = false;
  bool _showFilters = false;

  String? _error;

  bool get _isHome => !widget.mine && widget.sellerId == null;

  int get _totalPages => _total <= 0 ? 0 : (_total / _pageSize).ceil();

  bool get _hasExtraFilters =>
      _selectedCategoryIds.isNotEmpty ||
      _minPrice.text.trim().isNotEmpty ||
      _maxPrice.text.trim().isNotEmpty ||
      _condition != 'ALL' ||
      (_selectedWard != null && _selectedWard!.trim().isNotEmpty);

  bool get _hasActiveFilters =>
      _filters.isNotEmpty || _appliedMultiCategoryIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load(targetPage: 0);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _search.dispose();
    _minPrice.dispose();
    _maxPrice.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _applyFilters() async {
    if (_loading) return;

    final minText = _minPrice.text.trim();
    final maxText = _maxPrice.text.trim();

    final min = int.tryParse(minText);
    final max = int.tryParse(maxText);

    if ((minText.isNotEmpty && (min == null || min <= 0)) ||
        (maxText.isNotEmpty && (max == null || max <= 0)) ||
        (min != null && max != null && min > max)) {
      _notify('Khoảng giá không hợp lệ.');
      return;
    }

    _appliedMultiCategoryIds = _selectedCategoryIds.length > 1
        ? Set<int>.from(_selectedCategoryIds)
        : {};

    _filters = {
      if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
      if (_selectedCategoryIds.length == 1)
        'categoryId': _selectedCategoryIds.first,
      'minPrice': ?min,
      'maxPrice': ?max,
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
      _minPrice.clear();
      _maxPrice.clear();
      _selectedCategoryIds.clear();
      _appliedMultiCategoryIds = {};
      _condition = 'ALL';
      _selectedWard = null;
      _showFilters = false;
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
        result = await _service.getMyListings(
          page: targetPage,
          status: _status,
        );
      } else if (widget.sellerId != null) {
        result = await _service.getSellerListings(
          widget.sellerId!,
          page: targetPage,
          status: _status,
        );
      } else if (_appliedMultiCategoryIds.length > 1) {
        // Backend GET /listings chỉ nhận 1 categoryId -> truy vấn song song từng danh mục đã chọn rồi gộp & phân trang.
        final categoryLists = await Future.wait(
          _appliedMultiCategoryIds.map((catId) async {
            final collected = <Listing>[];
            int currentPage = 0;
            while (currentPage < 3) {
              final res = await _service.search(
                page: currentPage,
                filters: {..._filters, 'categoryId': catId},
              );
              collected.addAll(res.items);
              if (!res.hasNext) break;
              currentPage++;
            }
            return collected;
          }),
        );

        final mergedMap = <int, Listing>{};
        for (final list in categoryLists) {
          for (final item in list) {
            mergedMap[item.id] = item;
          }
        }
        final merged = mergedMap.values.toList()
          ..sort((a, b) => b.id.compareTo(a.id));

        final start = targetPage * _pageSize;
        final end = (start + _pageSize).clamp(0, merged.length);
        final pageItems = start < merged.length
            ? merged.sublist(start, end)
            : <Listing>[];

        result = ListingPage(
          items: pageItems,
          page: targetPage,
          hasNext: end < merged.length,
          totalElements: merged.length,
        );
      } else {
        result = await _service.search(page: targetPage, filters: _filters);
      }

      if (!mounted) return;

      // Nếu trang hiện tại trở nên rỗng sau khi xóa/ẩn bài mà vẫn còn bài ở trang trước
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

  Widget _filterField(
    TextEditingController controller,
    String label, {
    bool number = false,
  }) {
    return TextField(
      controller: controller,
      enabled: !_loading,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      maxLength: number ? null : 100,
      decoration: InputDecoration(
        labelText: label,
        suffixText: number ? 'đ' : null,
        counterText: '',
      ),
    );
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

  Future<void> _openCategoryPicker() async {
    if (_loading || _categories.isEmpty) return;

    FocusScope.of(context).unfocus();

    final picked = await showModalBottomSheet<Set<int>>(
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
      builder: (_) => _CategoryMultiPickerSheet(
        categories: _categories,
        initialSelectedIds: _selectedCategoryIds,
      ),
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedCategoryIds
          ..clear()
          ..addAll(picked);
      });
    }
  }

  Widget _categoryPickerField() {
    final selectedNames = _categories
        .where((c) => _selectedCategoryIds.contains(c.id))
        .map((c) => c.name)
        .toList();
    final hasValue = selectedNames.isNotEmpty;
    final displayText = hasValue ? selectedNames.join(', ') : 'Tất cả danh mục';

    return InkWell(
      onTap: _loading ? null : _openCategoryPicker,
      borderRadius: AppRadius.inputBorder,
      child: InputDecorator(
        isEmpty: false,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.category_outlined),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 44,
            minHeight: 44,
          ),
          enabled: !_loading,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
          fillColor: !_loading ? AppColors.surface : AppColors.lockedFill,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 40,
            minHeight: 44,
          ),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasValue && !_loading)
                IconButton(
                  tooltip: 'Xóa chọn',
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() {
                      _selectedCategoryIds.clear();
                    });
                  },
                  icon: const Icon(Icons.close, size: 19),
                ),
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(Icons.expand_more, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            displayText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              height: 1.25,
              fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
              color: !hasValue
                  ? AppColors.textMuted
                  : (!_loading ? AppColors.textPrimary : AppColors.textMuted),
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchHeader() {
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
                              hintText: 'Tìm sản phẩm tại TP.HCM...',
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
                      color: _showFilters
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.16),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _showFilters = !_showFilters;
                          });
                        },
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            Icons.tune,
                            size: 21,
                            color: _showFilters
                                ? AppColors.primary
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    if (_hasExtraFilters)
                      Positioned(
                        right: 2,
                        top: 2,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD93829),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.primary,
                              width: 1.5,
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

        // Khối bộ lọc mở rộng gọn gàng (chọn nhiều danh mục + giá + tình trạng + phường/xã)
        if (_showFilters)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: RevoSectionCard(
              title: 'Bộ lọc sản phẩm',
              icon: Icons.tune,
              trailing: TextButton(
                onPressed: _loading ? null : _clearFilters,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Đặt lại', style: TextStyle(fontSize: 12.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _filterField(_minPrice, 'Giá từ', number: true),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _filterField(_maxPrice, 'Giá đến', number: true),
                      ),
                    ],
                  ),
                  if (_categories.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _categoryPickerField(),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(_condition),
                    initialValue: _condition,
                    decoration: const InputDecoration(labelText: 'Tình trạng'),
                    items: const [
                      DropdownMenuItem(value: 'ALL', child: Text('Tất cả')),
                      DropdownMenuItem(value: 'NEW', child: Text('Mới')),
                      DropdownMenuItem(
                        value: 'USED',
                        child: Text('Đã qua sử dụng'),
                      ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            setState(() {
                              _condition = value!;
                            });
                          },
                  ),
                  const SizedBox(height: 12),
                  WardPickerField(
                    value: _selectedWard,
                    label: 'Phường / Xã (TP.HCM)',
                    hintText: 'Tất cả khu vực TP.HCM',
                    enabled: !_loading,
                    allowClear: true,
                    onChanged: (ward) {
                      setState(() {
                        _selectedWard = ward;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _loading
                              ? null
                              : () {
                                  setState(() {
                                    _showFilters = false;
                                  });
                                },
                          child: const Text('Đóng'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _loading
                              ? null
                              : () {
                                  setState(() {
                                    _showFilters = false;
                                  });
                                  _applyFilters();
                                },
                          child: const Text('Áp dụng'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

        // Thanh tóm tắt kết quả
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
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
                        text: ' sản phẩm',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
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

  Widget _repCell(String value, String label, {bool muted = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: muted ? AppColors.textMuted : AppColors.primary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textSecondary,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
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

    final fulfillmentRate = reputation?.seller.fulfillmentRate;
    final receiveRate = reputation?.buyer.receiveRate;
    final hasMissingHistory =
        reputation != null && (fulfillmentRate == null || receiveRate == null);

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
                          : 'Tham gia: ${seller.joinedAt!.split('T').first}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (reputation != null)
                const StatusBadge(
                  label: 'Uy tín A14',
                  tone: StatusTone.success,
                  showDot: false,
                ),
            ],
          ),

          if (reputation != null) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            Row(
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
                _repCell(
                  '${reputation.totalCompletedOrders}',
                  'Đơn hoàn thành',
                ),
              ],
            ),
            if (hasMissingHistory) ...[
              const SizedBox(height: 8),
              const Text(
                'Chưa có lịch sử giao dịch ở một số vai trò.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.dividerSoft),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Bán thành công / Trả hàng / Hủy do người bán',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${reputation.seller.completedSalesCount} / '
                    '${reputation.seller.returnedSalesCount} / '
                    '${reputation.seller.sellerFaultCanceledCount}',
                    style: AppTheme.tabularStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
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
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReportFormScreen(
                              reportType: 'USER_REPORT',
                              reportedUserId: seller.id,
                              reportedUserName: seller.fullName,
                            ),
                          ),
                        );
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
      'SOLD': 'Đã bán',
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
                  text: ' bài đăng',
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
            : Text(widget.mine ? 'Bài đăng của tôi' : 'Hồ sơ người bán'),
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
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisExtent: 274,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                    delegate: SliverChildBuilderDelegate((context, index) {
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

class _CategoryMultiPickerSheet extends StatefulWidget {
  final List<ProductCategory> categories;
  final Set<int> initialSelectedIds;

  const _CategoryMultiPickerSheet({
    required this.categories,
    required this.initialSelectedIds,
  });

  @override
  State<_CategoryMultiPickerSheet> createState() =>
      _CategoryMultiPickerSheetState();
}

class _CategoryMultiPickerSheetState extends State<_CategoryMultiPickerSheet> {
  late final Set<int> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<int>.from(widget.initialSelectedIds);
  }

  void _toggle(int id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Chọn danh mục',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (_selected.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () {
                      setState(() {
                        _selected.clear();
                      });
                    },
                    child: const Text(
                      'Xóa chọn',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              itemCount: widget.categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final category = widget.categories[index];
                final selected = _selected.contains(category.id);

                return Material(
                  color: selected ? AppColors.primarySoft : AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                    side: BorderSide(
                      color: selected ? AppColors.primary : AppColors.border,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _toggle(category.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 20,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              category.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              top: false,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, _selected),
                child: Text(
                  _selected.isEmpty ? 'Xong' : 'Xong (${_selected.length})',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
