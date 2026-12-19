import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/widgets/listing_card.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/admin_models.dart';
import '../screens/admin_action_screen.dart';
import '../screens/admin_listing_detail_screen.dart';
import '../services/admin_service.dart';

class AdminModerationView extends StatefulWidget {
  const AdminModerationView({super.key});

  @override
  State<AdminModerationView> createState() => AdminModerationViewState();
}

class AdminModerationViewState extends State<AdminModerationView> {
  final _service = AdminService();
  final _sellerIdController = TextEditingController();

  final List<AdminListingItem> _items = [];

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  String? _error;

  String? _sellerIdFilter;
  String _status = 'ALL';
  String _adminHiddenFilter = 'ALL'; // ALL, TRUE, FALSE
  bool _includeDeleted = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _sellerIdController.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
      final bool? adminHidden = switch (_adminHiddenFilter) {
        'TRUE' => true,
        'FALSE' => false,
        _ => null,
      };

      final result = await _service.getAdminListings(
        page: nextPage,
        sellerId: _sellerIdFilter,
        status: _status,
        adminHidden: adminHidden,
        includeDeleted: _includeDeleted,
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

  Future<void> _applySellerSearch() async {
    if (_loading) return;

    final raw = _sellerIdController.text.trim();
    if (raw.isEmpty) {
      FocusScope.of(context).unfocus();
      _sellerIdFilter = null;
      await _load(reset: true);
      return;
    }

    final id = int.tryParse(raw);
    if (id == null || id <= 0) {
      _notify('Vui lòng nhập ID người bán là số nguyên dương.');
      return;
    }

    FocusScope.of(context).unfocus();
    _sellerIdFilter = id.toString();
    await _load(reset: true);
  }

  Future<void> _openQuickHideById() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const AdminActionScreen(action: AdminAction.hideListing),
      ),
    );

    if (!mounted) return;
    if (result != null) {
      _notify(result);
      await reload();
    }
  }

  Future<void> _openDetailByIdDialog() async {
    final listingId = await showDialog<int>(
      context: context,
      useRootNavigator: false,
      builder: (_) => const _LookupListingDialog(),
    );

    if (listingId != null && mounted) {
      await _openDetail(listingId);
    }
  }

  Future<void> _openDetail(int listingId) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AdminListingDetailScreen(listingId: listingId),
      ),
    );

    if (mounted && changed == true) {
      await reload();
    }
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

  Widget _filters() {
    const statuses = ['ALL', 'AVAILABLE', 'IN_TRANSACTION', 'HIDDEN', 'SOLD'];
    const hiddenOpts = [
      ('ALL', 'Tất cả kiểm duyệt'),
      ('TRUE', 'ADMIN đã ẩn'),
      ('FALSE', 'Chưa bị ẩn'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.dangerText,
                          side: const BorderSide(color: AppColors.dangerBorder),
                        ),
                        onPressed: _loading ? null : _openQuickHideById,
                        icon: const Icon(
                          Icons.visibility_off_outlined,
                          size: 17,
                        ),
                        label: const Text('Ẩn theo ID'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: OutlinedButton.icon(
                        onPressed: _loading ? null : _openDetailByIdDialog,
                        icon: const Icon(Icons.open_in_new, size: 17),
                        label: const Text('Xem theo ID'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _sellerIdController,
                enabled: !_loading,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _applySellerSearch(),
                style: AppTheme.tabularStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Lọc theo ID người bán...',
                  prefixIcon: const Icon(Icons.person_search_outlined, size: 20),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  suffixIcon: IconButton(
                    onPressed: _loading ? null : _applySellerSearch,
                    icon: const Icon(Icons.arrow_forward, size: 19),
                  ),
                ),
              ),
            ],
          ),
        ),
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
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    for (int i = 0; i < statuses.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      _chip(
                        label: adminListingStatusLabel(statuses[i]),
                        selected: _status == statuses[i],
                        onTap: _loading
                            ? null
                            : () {
                                if (_status == statuses[i]) return;
                                setState(() {
                                  _status = statuses[i];
                                });
                                _load(reset: true);
                              },
                      ),
                    ],
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    for (int i = 0; i < hiddenOpts.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      _chip(
                        label: hiddenOpts[i].$2,
                        selected: _adminHiddenFilter == hiddenOpts[i].$1,
                        soft: true,
                        onTap: _loading
                            ? null
                            : () {
                                if (_adminHiddenFilter == hiddenOpts[i].$1) {
                                  return;
                                }
                                setState(() {
                                  _adminHiddenFilter = hiddenOpts[i].$1;
                                });
                                _load(reset: true);
                              },
                      ),
                    ],
                    const SizedBox(width: 6),
                    _chip(
                      label: _includeDeleted
                          ? '✓ Gồm bài đã xóa'
                          : 'Gồm bài đã xóa',
                      selected: _includeDeleted,
                      soft: true,
                      onTap: _loading
                          ? null
                          : () {
                              setState(() {
                                _includeDeleted = !_includeDeleted;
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
            '$_total bài đăng',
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

  Widget _listingCard(AdminListingItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: RevoSectionCard(
        padding: const EdgeInsets.all(14),
        onTap: () => _openDetail(item.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: AppRadius.innerBorder,
                  child: SizedBox(
                    width: 68,
                    height: 68,
                    child: ListingPhoto(url: item.thumbnailUrl),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${item.id} · ${item.category.name}',
                        style: AppTheme.tabularStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatPrice(item.listedPrice),
                        style: AppTheme.tabularStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              'Người bán: ${item.sellerName} (#${item.sellerId}) · ${item.location}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge.fromStatus(item.status, label: item.statusLabel),
                if (item.isAdminHidden)
                  StatusBadge.fromStatus(
                    'ADMIN_HIDDEN',
                    label: 'ADMIN đã ẩn',
                    showDot: false,
                  ),
                if (item.isDeleted)
                  const StatusBadge(
                    label: 'Đã xóa mềm',
                    tone: StatusTone.neutral,
                    showDot: false,
                  ),
              ],
            ),
            if (item.currentModeration != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: item.currentModeration!.isHide
                      ? AppColors.dangerBg
                      : AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${item.currentModeration!.actionLabel}: '
                  '${item.currentModeration!.reason}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: item.currentModeration!.isHide
                        ? AppColors.dangerText
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    formatTransactionDate(item.createdAt),
                    style: AppTheme.tabularStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                const Text(
                  'Chi tiết & kiểm duyệt ›',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ],
        ),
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
            Icon(Icons.shield_outlined, size: 44, color: AppColors.textMuted),
            SizedBox(height: 10),
            Text(
              'Không có bài đăng phù hợp.',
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
                (context, index) => _listingCard(_items[index]),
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

class _LookupListingDialog extends StatefulWidget {
  const _LookupListingDialog();

  @override
  State<_LookupListingDialog> createState() => _LookupListingDialogState();
}

class _LookupListingDialogState extends State<_LookupListingDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, int.parse(_controller.text.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tra cứu bài đăng theo ID'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'ID bài đăng',
            prefixIcon: Icon(Icons.tag),
          ),
          validator: (value) {
            final id = int.tryParse(value?.trim() ?? '');
            if (id == null || id <= 0) {
              return 'ID bài đăng không hợp lệ.';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Xem chi tiết')),
      ],
    );
  }
}
