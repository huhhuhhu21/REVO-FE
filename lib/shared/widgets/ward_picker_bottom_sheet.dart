import 'package:flutter/material.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/status_badge.dart';
import '../../features/listing/models/listing_models.dart';
import '../../features/location/models/location_models.dart';
import '../../features/location/services/location_service.dart';

/// Kết quả trả về từ [WardPickerBottomSheet].
/// Phân biệt rõ người dùng chọn "Tất cả TP.HCM" (`ward == null`) với hủy sheet (`null` result).
class WardPickerSelection {
  final String? ward;

  const WardPickerSelection(this.ward);
}

/// Bottom sheet chọn 1 trong 102 phường/xã TP.HCM từ `L01 GET /locations/wards`.
/// - Hỗ trợ tìm kiếm theo tên phường/xã hoặc nhãn `Nội thành`/`Ngoại thành`.
/// - Hỗ trợ tùy chọn `"Tất cả TP.HCM"` (dùng ở bộ lọc Trang chủ).
/// - Hỗ trợ hiển thị phí giao hàng tuyến (`L02`) khi truyền `fromWard` và/hoặc `currentQuote`.
class WardPickerBottomSheet extends StatefulWidget {
  final String? selectedWard;
  final List<ServiceWard>? initialWards;
  final bool allowAllOption;
  final String allOptionLabel;
  final String? fromWard;
  final String? fromZone;
  final ShippingFeeQuote? currentQuote;

  const WardPickerBottomSheet({
    super.key,
    this.selectedWard,
    this.initialWards,
    this.allowAllOption = false,
    this.allOptionLabel = 'Tất cả TP.HCM',
    this.fromWard,
    this.fromZone,
    this.currentQuote,
  });

  static Future<WardPickerSelection?> show(
    BuildContext context, {
    String? selectedWard,
    List<ServiceWard>? initialWards,
    bool allowAllOption = false,
    String allOptionLabel = 'Tất cả TP.HCM',
    String? fromWard,
    String? fromZone,
    ShippingFeeQuote? currentQuote,
  }) {
    return showModalBottomSheet<WardPickerSelection>(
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
      builder: (_) => WardPickerBottomSheet(
        selectedWard: selectedWard,
        initialWards: initialWards,
        allowAllOption: allowAllOption,
        allOptionLabel: allOptionLabel,
        fromWard: fromWard,
        fromZone: fromZone,
        currentQuote: currentQuote,
      ),
    );
  }

  @override
  State<WardPickerBottomSheet> createState() => _WardPickerBottomSheetState();
}

class _WardPickerBottomSheetState extends State<WardPickerBottomSheet> {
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

  String? get _resolvedFromZone {
    if (widget.fromZone != null && widget.fromZone!.trim().isNotEmpty) {
      return widget.fromZone!.trim().toUpperCase();
    }
    if (widget.currentQuote != null) {
      return widget.currentQuote!.fromZone.toUpperCase();
    }
    final fw = widget.fromWard?.trim().toLowerCase();
    if (fw == null || fw.isEmpty) return null;
    for (final w in _wards) {
      if (w.name.toLowerCase() == fw) {
        return w.zone.toUpperCase();
      }
    }
    return null;
  }

  int? _estimatedFeeFor(ServiceWard ward) {
    final fw = widget.fromWard?.trim();
    if (fw == null || fw.isEmpty) return null;
    final current = widget.currentQuote;
    if (current != null &&
        current.toWard.toLowerCase() == ward.name.toLowerCase()) {
      return current.shippingFee;
    }
    if (fw.toLowerCase() == ward.name.toLowerCase()) {
      return 15000;
    }
    final fz = _resolvedFromZone;
    if (fz == null) return null;
    final tz = ward.zone.toUpperCase();
    if (fz == 'INNER' && tz == 'INNER') {
      return 25000;
    }
    return 35000;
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
    final showAllItem = widget.allowAllOption && _query.trim().isEmpty;
    final hasSelected =
        widget.selectedWard != null && widget.selectedWard!.trim().isNotEmpty;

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
                  Text(
                    widget.fromWard != null && widget.fromWard!.trim().isNotEmpty
                        ? 'Phí giao tính từ ${widget.fromWard!.trim()} · 102 phường/xã TP.HCM'
                        : 'Phạm vi phục vụ 102 phường/xã thuộc TP.HCM',
                    style: const TextStyle(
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
                  : filtered.isEmpty && !showAllItem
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
                      itemCount: filtered.length + (showAllItem ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        if (showAllItem && index == 0) {
                          final selected = !hasSelected;
                          return _wardRow(
                            title: widget.allOptionLabel,
                            subtitle: 'Hiển thị tất cả 102 phường/xã TP.HCM',
                            selected: selected,
                            onTap: () => Navigator.pop(
                              context,
                              const WardPickerSelection(null),
                            ),
                          );
                        }

                        final ward = filtered[showAllItem ? index - 1 : index];
                        final selected = ward.name == widget.selectedWard;
                        final fee = _estimatedFeeFor(ward);

                        return _wardRow(
                          title: ward.name,
                          badge: StatusBadge(
                            label: ward.zoneLabel,
                            tone: ward.isInner
                                ? StatusTone.success
                                : StatusTone.warning,
                            showDot: false,
                            fontSize: 10.5,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                          ),
                          feeText: fee != null ? formatPrice(fee) : null,
                          selected: selected,
                          onTap: () => Navigator.pop(
                            context,
                            WardPickerSelection(ward.name),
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

  Widget _wardRow({
    required String title,
    String? subtitle,
    Widget? badge,
    String? feeText,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.primarySoft : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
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
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (feeText != null) ...[
                const SizedBox(width: 8),
                Text(
                  feeText,
                  style: AppTheme.tabularStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
              if (badge != null) ...[const SizedBox(width: 8), badge],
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
  }
}
