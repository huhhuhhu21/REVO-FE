import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';

class AdminCategoryView extends StatefulWidget {
  const AdminCategoryView({super.key});

  @override
  State<AdminCategoryView> createState() => AdminCategoryViewState();
}

class AdminCategoryViewState extends State<AdminCategoryView> {
  static const _primaryColor = Color(0xFF17664E);
  static const _maxNameLength = 120;

  final _service = AdminService();
  final _searchController = TextEditingController();

  final List<AdminCategory> _items = [];

  int _page = 0;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = false;
  bool _busy = false;

  String _status = 'ALL';
  String? _queryFilter;
  String? _error;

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
      final result = await _service.getAdminCategories(
        page: nextPage,
        status: _status,
        query: _queryFilter,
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
    if (_loading) return;
    FocusScope.of(context).unfocus();
    final value = _searchController.text.trim();
    _queryFilter = value.isEmpty ? null : value;
    await _load(reset: true);
  }

  Future<void> _openNameDialog({AdminCategory? existing}) async {
    if (_busy) return;

    final isEdit = existing != null;
    final formKey = GlobalKey<FormState>();
    final controller = TextEditingController(text: existing?.name ?? '');

    final savedMessage = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (dialogContext) {
        bool saving = false;
        String? dialogError;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              if (saving) return;
              if (!formKey.currentState!.validate()) return;

              final name = controller.text.trim().replaceAll(
                RegExp(r'\s+'),
                ' ',
              );
              if (isEdit && name == existing.name) {
                Navigator.pop(dialogContext);
                return;
              }

              setDialogState(() {
                saving = true;
                dialogError = null;
              });

              try {
                if (isEdit) {
                  await _service.updateCategory(existing.id, name);
                } else {
                  await _service.createCategory(name);
                }
                if (dialogContext.mounted) {
                  Navigator.pop(
                    dialogContext,
                    isEdit
                        ? 'Đã cập nhật tên danh mục.'
                        : 'Đã tạo danh mục "$name".',
                  );
                }
              } catch (e) {
                if (dialogContext.mounted) {
                  setDialogState(() {
                    saving = false;
                    dialogError = ApiError.message(e);
                  });
                }
              }
            }

            return PopScope(
              canPop: !saving,
              child: AlertDialog(
                title: Text(isEdit ? 'Sửa tên danh mục' : 'Thêm danh mục'),
                content: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: controller,
                          enabled: !saving,
                          autofocus: true,
                          maxLength: _maxNameLength,
                          decoration: const InputDecoration(
                            labelText: 'Tên danh mục',
                          ),
                          validator: (value) {
                            final normalized = (value ?? '').trim().replaceAll(
                              RegExp(r'\s+'),
                              ' ',
                            );
                            if (normalized.isEmpty) {
                              return 'Vui lòng nhập tên danh mục.';
                            }
                            if (normalized.length > _maxNameLength) {
                              return 'Tên danh mục tối đa $_maxNameLength ký tự.';
                            }
                            return null;
                          },
                          onFieldSubmitted: (_) => submit(),
                        ),
                        if (dialogError != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            dialogError!,
                            style: const TextStyle(
                              color: Color(0xFFB3261E),
                              fontSize: 13,
                            ),
                          ),
                        ],
                        if (saving) ...[
                          const SizedBox(height: 12),
                          const LinearProgressIndicator(),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text('Hủy'),
                  ),
                  FilledButton(
                    onPressed: saving ? null : submit,
                    child: Text(isEdit ? 'Lưu' : 'Tạo mới'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    controller.dispose();

    if (savedMessage != null && mounted) {
      _notify(savedMessage);
      await reload();
    }
  }

  Future<void> _toggleStatus(AdminCategory category) async {
    if (_busy || _loading) return;

    final deactivate = category.isActive;
    final targetStatus = deactivate ? 'INACTIVE' : 'ACTIVE';

    final confirmed = await showConfirmDialog(
      context,
      title: deactivate ? 'Ngừng sử dụng danh mục?' : 'Kích hoạt lại danh mục?',
      message: deactivate
          ? 'Danh mục "${category.name}" sẽ không còn xuất hiện khi người dùng tạo bài đăng mới.'
          : 'Danh mục "${category.name}" sẽ được mở lại để người dùng chọn khi đăng bài.',
      confirmText: deactivate ? 'Ngừng sử dụng' : 'Kích hoạt lại',
      destructive: deactivate,
    );

    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
    });

    try {
      await _service.updateCategoryStatus(category.id, targetStatus);
      if (!mounted) return;
      _notify(
        deactivate
            ? 'Đã ngừng sử dụng danh mục "${category.name}".'
            : 'Đã kích hoạt lại danh mục "${category.name}".',
      );
      await reload();
    } catch (e) {
      if (!mounted) return;
      _notify(ApiError.message(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Widget _filters() {
    const statuses = <String, String>{
      'ALL': 'Tất cả',
      'ACTIVE': 'Đang dùng',
      'INACTIVE': 'Ngừng sử dụng',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _loading || _busy ? null : () => _openNameDialog(),
          icon: const Icon(Icons.add),
          label: const Text('Thêm danh mục'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          enabled: !_loading && !_busy,
          maxLength: _maxNameLength,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _applySearch(),
          decoration: InputDecoration(
            labelText: 'Tìm kiếm danh mục',
            counterText: '',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              onPressed: _loading || _busy ? null : _applySearch,
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final entry in statuses.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _status == entry.key,
                onSelected: _loading || _busy
                    ? null
                    : (_) {
                        setState(() {
                          _status = entry.key;
                        });
                        _load(reset: true);
                      },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '$_total danh mục',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _categoryCard(AdminCategory category) {
    final disabled = _loading || _busy;

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                        '#${category.id}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF66756B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        category.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Chip(
                  label: Text(
                    category.statusLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: category.isActive
                          ? _primaryColor
                          : const Color(0xFF66756B),
                    ),
                  ),
                  backgroundColor: category.isActive
                      ? const Color(0xFFE9F2E9)
                      : const Color(0xFFEEEEEE),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (category.updatedAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'Cập nhật: ${formatTransactionDate(category.updatedAt)}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: disabled
                        ? null
                        : () => _openNameDialog(existing: category),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Sửa tên'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: category.isActive
                      ? OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFB3261E),
                          ),
                          onPressed: disabled
                              ? null
                              : () => _toggleStatus(category),
                          icon: const Icon(Icons.pause_circle_outline, size: 18),
                          label: const Text('Ngừng dùng'),
                        )
                      : FilledButton.tonalIcon(
                          onPressed: disabled
                              ? null
                              : () => _toggleStatus(category),
                          icon: const Icon(Icons.play_circle_outline, size: 18),
                          label: const Text('Kích hoạt'),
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
            Icon(Icons.category_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Không có danh mục phù hợp.'),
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
                (context, index) => _categoryCard(_items[index]),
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
