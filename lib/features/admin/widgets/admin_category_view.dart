import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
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
                              color: AppColors.dangerText,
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

  Widget _chip({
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
        ),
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
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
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
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  enabled: !_loading && !_busy,
                  maxLength: _maxNameLength,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _applySearch(),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Tìm kiếm danh mục...',
                    counterText: '',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    suffixIcon: IconButton(
                      onPressed: _loading || _busy ? null : _applySearch,
                      icon: const Icon(Icons.arrow_forward, size: 19),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _loading || _busy
                      ? null
                      : () => _openNameDialog(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Thêm'),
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in statuses.entries) ...[
                  _chip(
                    label: entry.value,
                    selected: _status == entry.key,
                    onTap: _loading || _busy
                        ? null
                        : () {
                            if (_status == entry.key) return;
                            setState(() {
                              _status = entry.key;
                            });
                            _load(reset: true);
                          },
                  ),
                  const SizedBox(width: 7),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            '$_total danh mục',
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

  Widget _categoryCard(AdminCategory category) {
    final disabled = _loading || _busy;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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
                        category.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        category.updatedAt != null
                            ? 'ID #${category.id} · Cập nhật ${formatTransactionDate(category.updatedAt)}'
                            : 'ID #${category.id}',
                        style: AppTheme.tabularStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: category.statusLabel,
                  tone: category.isActive
                      ? StatusTone.success
                      : StatusTone.neutral,
                  showDot: false,
                ),
              ],
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.borderStrong),
                      ),
                      onPressed: disabled
                          ? null
                          : () => _openNameDialog(existing: category),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Sửa tên'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: category.isActive
                        ? OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.dangerText,
                              side: const BorderSide(
                                color: AppColors.dangerBorder,
                              ),
                            ),
                            onPressed: disabled
                                ? null
                                : () => _toggleStatus(category),
                            icon: const Icon(
                              Icons.pause_circle_outline,
                              size: 16,
                            ),
                            label: const Text('Ngừng dùng'),
                          )
                        : OutlinedButton.icon(
                            onPressed: disabled
                                ? null
                                : () => _toggleStatus(category),
                            icon: const Icon(
                              Icons.play_circle_outline,
                              size: 16,
                            ),
                            label: const Text('Kích hoạt'),
                          ),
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
            Icon(Icons.category_outlined, size: 44, color: AppColors.textMuted),
            SizedBox(height: 10),
            Text(
              'Không có danh mục phù hợp.',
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
                (context, index) => _categoryCard(_items[index]),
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
