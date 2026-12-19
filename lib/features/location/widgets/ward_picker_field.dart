import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/status_badge.dart';
import '../models/location_models.dart';
import '../services/location_service.dart';

class WardPickerField extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? hintText;
  final bool enabled;
  final bool allowClear;
  final FormFieldValidator<String>? validator;
  final List<ServiceWard>? wards;
  final IconData icon;

  const WardPickerField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Phường / Xã (TP.HCM)',
    this.hintText,
    this.enabled = true,
    this.allowClear = false,
    this.validator,
    this.wards,
    this.icon = Icons.map_outlined,
  });

  Future<void> _openSheet(
    BuildContext context,
    FormFieldState<String> field,
  ) async {
    if (!enabled) return;

    FocusScope.of(context).unfocus();

    final selected = await showModalBottomSheet<String>(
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
      builder: (_) =>
          _WardPickerSheet(selectedWard: value, initialWards: wards),
    );

    if (selected != null) {
      field.didChange(selected);
      onChanged(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayText = value?.trim() ?? '';
    final hasValue = displayText.isNotEmpty;

    return FormField<String>(
      key: ValueKey('ward-picker-$value'),
      initialValue: hasValue ? displayText : null,
      validator: validator,
      builder: (field) {
        return InkWell(
          onTap: enabled ? () => _openSheet(context, field) : null,
          borderRadius: AppRadius.inputBorder,
          child: InputDecorator(
            isEmpty: false,
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              prefixIcon: Icon(icon),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              errorText: field.errorText,
              enabled: enabled,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              fillColor: enabled ? AppColors.surface : AppColors.lockedFill,
              suffixIconConstraints: const BoxConstraints(
                minWidth: 40,
                minHeight: 44,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (allowClear && hasValue && enabled)
                    IconButton(
                      tooltip: 'Xóa chọn',
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        field.didChange(null);
                        onChanged(null);
                      },
                      icon: const Icon(Icons.close, size: 19),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: Icon(
                      Icons.expand_more,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                hasValue
                    ? displayText
                    : (hintText ?? 'Chọn phường / xã tại TP.HCM'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
                  color: !hasValue
                      ? AppColors.textMuted
                      : (enabled ? AppColors.textPrimary : AppColors.textMuted),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WardPickerSheet extends StatefulWidget {
  final String? selectedWard;
  final List<ServiceWard>? initialWards;

  const _WardPickerSheet({this.selectedWard, this.initialWards});

  @override
  State<_WardPickerSheet> createState() => _WardPickerSheetState();
}

class _WardPickerSheetState extends State<_WardPickerSheet> {
  final _service = LocationService();
  final _searchController = TextEditingController();

  List<ServiceWard> _wards = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initialWards;
    if (initial != null && initial.isNotEmpty) {
      _wards = initial;
      _loading = false;
    } else {
      _loadWards();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadWards({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.getWards(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _wards = result.items;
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

  List<ServiceWard> get _filteredWards {
    final normalized = _query.trim().toLowerCase();
    if (normalized.isEmpty) return _wards;
    return _wards.where((ward) {
      return ward.name.toLowerCase().contains(normalized) ||
          ward.zoneLabel.toLowerCase().contains(normalized);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredWards;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final height = MediaQuery.sizeOf(context).height * 0.78;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chọn Phường / Xã (TP.HCM)',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Phạm vi phục vụ 102 phường/xã thuộc TP.HCM',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) {
                      setState(() {
                        _query = value;
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Tìm theo tên phường / xã...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _query = '';
                                });
                              },
                              icon: const Icon(Icons.close, size: 19),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.dangerText,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () => _loadWards(forceRefresh: true),
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : filtered.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Không tìm thấy phường / xã phù hợp.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final ward = filtered[index];
                        final selected = ward.name == widget.selectedWard;

                        return Material(
                          color: selected
                              ? AppColors.primarySoft
                              : AppColors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                            side: BorderSide(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.pop(context, ward.name),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ward.name,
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
                                  const SizedBox(width: 8),
                                  StatusBadge(
                                    label: ward.zoneLabel,
                                    tone: ward.isInner
                                        ? StatusTone.success
                                        : StatusTone.warning,
                                    showDot: false,
                                  ),
                                  if (selected) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.check_circle,
                                      size: 19,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
