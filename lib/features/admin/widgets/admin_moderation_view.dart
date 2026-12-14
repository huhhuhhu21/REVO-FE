import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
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
  static const _primaryColor = Color(0xFF17664E);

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
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final listingId = await showDialog<int>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Tra cứu bài đăng theo ID'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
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
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, int.parse(controller.text.trim()));
                }
              },
              child: const Text('Xem chi tiết'),
            ),
          ],
        );
      },
    );

    controller.dispose();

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

  Widget _filters() {
    const statuses = ['ALL', 'AVAILABLE', 'IN_TRANSACTION', 'HIDDEN', 'SOLD'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB3261E),
                ),
                onPressed: _loading ? null : _openQuickHideById,
                icon: const Icon(Icons.visibility_off_outlined, size: 18),
                label: const Text('Ẩn theo ID'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loading ? null : _openDetailByIdDialog,
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Xem theo ID'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _sellerIdController,
          enabled: !_loading,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _applySellerSearch(),
          decoration: InputDecoration(
            labelText: 'Lọc theo ID người bán',
            prefixIcon: const Icon(Icons.person_search_outlined),
            suffixIcon: IconButton(
              onPressed: _loading ? null : _applySellerSearch,
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('mod-status-$_status'),
          initialValue: _status,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Trạng thái bài đăng'),
          items: [
            for (final status in statuses)
              DropdownMenuItem(
                value: status,
                child: Text(adminListingStatusLabel(status)),
              ),
          ],
          onChanged: _loading
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _status = value;
                  });
                  _load(reset: true);
                },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('mod-hidden-$_adminHiddenFilter'),
          initialValue: _adminHiddenFilter,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kiểm duyệt ADMIN'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('Tất cả')),
            DropdownMenuItem(value: 'TRUE', child: Text('Đang bị ADMIN ẩn')),
            DropdownMenuItem(value: 'FALSE', child: Text('Chưa bị ADMIN ẩn')),
          ],
          onChanged: _loading
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _adminHiddenFilter = value;
                  });
                  _load(reset: true);
                },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bao gồm bài đã xóa mềm'),
          value: _includeDeleted,
          onChanged: _loading
              ? null
              : (value) {
                  setState(() {
                    _includeDeleted = value;
                  });
                  _load(reset: true);
                },
        ),
        Text(
          '$_total bài đăng',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _listingCard(AdminListingItem item) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(item.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 78,
                    height: 78,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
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
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF66756B),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatPrice(item.listedPrice),
                          style: const TextStyle(
                            color: _primaryColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Người bán: ${item.sellerName} (#${item.sellerId})',
                style: const TextStyle(fontSize: 13, color: Color(0xFF66756B)),
              ),
              const SizedBox(height: 2),
              Text(
                item.location,
                style: const TextStyle(fontSize: 13, color: Color(0xFF66756B)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Chip(
                    label: Text(item.statusLabel),
                    backgroundColor: const Color(0xFFE9F2E9),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (item.isAdminHidden)
                    const Chip(
                      label: Text(
                        'ADMIN đã ẩn',
                        style: TextStyle(color: Color(0xFFB3261E)),
                      ),
                      backgroundColor: Color(0xFFFFE8E8),
                      visualDensity: VisualDensity.compact,
                    ),
                  if (item.isDeleted)
                    const Chip(
                      label: Text('Đã xóa mềm'),
                      backgroundColor: Color(0xFFEEEEEE),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (item.currentModeration != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${item.currentModeration!.actionLabel}: '
                  '${item.currentModeration!.reason}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF66756B),
                  ),
                ),
              ],
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatTransactionDate(item.createdAt),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  const Text(
                    'Chi tiết & kiểm duyệt',
                    style: TextStyle(
                      color: _primaryColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: _primaryColor),
                ],
              ),
            ],
          ),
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
      return Column(
        children: [
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _load(reset: _items.isEmpty),
            child: const Text('Thử lại'),
          ),
        ],
      );
    }

    if (_items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.shield_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Không có bài đăng phù hợp.'),
          ],
        ),
      );
    }

    if (_hasNext) {
      return OutlinedButton(
        onPressed: () => _load(reset: false),
        child: const Text('Xem thêm'),
      );
    }

    return const SizedBox(height: 24);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: reload,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(child: _filters()),
          ),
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
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(child: _footer()),
          ),
        ],
      ),
    );
  }
}
