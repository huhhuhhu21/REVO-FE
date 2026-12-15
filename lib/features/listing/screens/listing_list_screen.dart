import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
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

  int? _categoryId;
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

    _filters = {
      if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),

      if (_categoryId != null) 'categoryId': _categoryId,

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

      _categoryId = null;
      _condition = 'ALL';
      _selectedWard = null;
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
        _bellKey.currentState?.reload();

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
      decoration: InputDecoration(labelText: label, counterText: ''),
    );
  }

  Widget _searchHeader() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  enabled: !_loading,
                  maxLength: 100,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _applyFilters(),
                  decoration: InputDecoration(
                    hintText: 'Bạn đang tìm món đồ gì?',
                    counterText: '',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      onPressed: _loading ? null : _applyFilters,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),

              IconButton.filledTonal(
                tooltip: 'Bộ lọc',
                onPressed: () {
                  setState(() {
                    _showFilters = !_showFilters;
                  });
                },
                icon: const Icon(Icons.tune),
              ),
            ],
          ),

          const SizedBox(height: 18),

          const Text(
            'Danh mục sản phẩm',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 12),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Tất cả'),
                  selected: _categoryId == null,
                  onSelected: _loading
                      ? null
                      : (_) {
                          setState(() {
                            _categoryId = null;
                          });
                          _applyFilters();
                        },
                ),

                for (final category in _categories)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(category.name),
                      selected: _categoryId == category.id,
                      onSelected: _loading
                          ? null
                          : (_) {
                              setState(() {
                                _categoryId = category.id;
                              });
                              _applyFilters();
                            },
                    ),
                  ),
              ],
            ),
          ),

          if (_showFilters) ...[
            const SizedBox(height: 20),

            Row(
              children: [
                Expanded(
                  child: _filterField(_minPrice, 'Giá từ', number: true),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: _filterField(_maxPrice, 'Giá đến', number: true),
                ),
              ],
            ),

            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              key: ValueKey(_condition),
              initialValue: _condition,
              decoration: const InputDecoration(labelText: 'Tình trạng'),
              items: const [
                DropdownMenuItem(value: 'ALL', child: Text('Tất cả')),
                DropdownMenuItem(value: 'NEW', child: Text('Mới')),
                DropdownMenuItem(value: 'USED', child: Text('Đã qua sử dụng')),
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

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _loading ? null : _clearFilters,
                    child: const Text('Đặt lại'),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: FilledButton(
                    onPressed: _loading ? null : _applyFilters,
                    child: const Text('Áp dụng'),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 24),

          Text(
            _filters.isEmpty ? 'Sản phẩm mới đăng' : 'Kết quả tìm kiếm',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),

          Text('$_total sản phẩm'),
        ],
      ),
    );
  }

  Widget _reputationRow(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF66756B), fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
                color: highlight ? const Color(0xFF17664E) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatRate(double? rate) {
    if (rate == null) return 'Chưa có lịch sử giao dịch';
    return '${rate.toStringAsFixed(1)}%';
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

    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.person_outline)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        seller.fullName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        seller.joinedAt == null
                            ? 'Thành viên Revo'
                            : 'Tham gia: ${seller.joinedAt!.split('T').first}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF66756B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (reputation != null) ...[
              const Divider(height: 24),
              const Text(
                'Chỉ số uy tín',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              _reputationRow(
                'Tổng đơn hoàn thành',
                '${reputation.totalCompletedOrders}',
                highlight: true,
              ),
              _reputationRow(
                'Tỷ lệ giao thành công',
                _formatRate(reputation.seller.fulfillmentRate),
                highlight: reputation.seller.fulfillmentRate != null,
              ),
              _reputationRow(
                'Bán thành công / Trả hàng / Hủy do người bán',
                '${reputation.seller.completedSalesCount} / '
                    '${reputation.seller.returnedSalesCount} / '
                    '${reputation.seller.sellerFaultCanceledCount}',
              ),
              _reputationRow(
                'Tỷ lệ nhận hàng',
                _formatRate(reputation.buyer.receiveRate),
              ),
            ],
            if (canReportSeller) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB3261E),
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
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Báo cáo người dùng'),
              ),
            ],
          ],
        ),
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

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (seller != null) _sellerProfileCard(seller),

          const SizedBox(height: 12),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in statuses.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: _status == entry.key,
                      onSelected: _loading
                          ? null
                          : (_) {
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

          const SizedBox(height: 12),

          Text('$_total bài đăng'),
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
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),

            const SizedBox(height: 12),

            OutlinedButton(
              onPressed: () {
                _load(targetPage: _page);
              },
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Column(
          children: [
            Icon(Icons.inventory_2_outlined, size: 56, color: Colors.grey),

            SizedBox(height: 16),

            Text('Không có sản phẩm phù hợp.'),
          ],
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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isHome
              ? 'revo'
              : widget.mine
              ? 'Bài đăng của tôi'
              : 'Hồ sơ người bán',
          style: TextStyle(
            fontWeight: _isHome ? FontWeight.bold : FontWeight.normal,
            fontSize: _isHome ? 32 : 22,
          ),
        ),

        backgroundColor: _isHome ? const Color(0xFF17664E) : null,

        foregroundColor: _isHome ? Colors.white : null,

        actions: [
          if (_isHome) const ChatInboxButton(),
          if (_isHome) NotificationBellButton(key: _bellKey),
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

              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent: 280,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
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
          : NavigationBar(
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
                  label: 'Bài đăng',
                ),

                NavigationDestination(
                  icon: Icon(Icons.add_box_outlined),
                  label: 'Đăng bán',
                ),

                NavigationDestination(
                  icon: Icon(Icons.shopping_bag_outlined),
                  label: 'Giao dịch',
                ),

                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  label: 'Tài khoản',
                ),
              ],
            ),
    );
  }
}
