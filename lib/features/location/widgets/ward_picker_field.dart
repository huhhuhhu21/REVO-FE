import 'package:flutter/material.dart';

import '../../../core/network/api_error.dart';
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
          borderRadius: BorderRadius.circular(14),
          child: InputDecorator(
            isEmpty: !hasValue,
            decoration: InputDecoration(
              labelText: label,
              hintText: hintText ?? 'Chọn phường / xã tại TP.HCM',
              prefixIcon: Icon(icon),
              errorText: field.errorText,
              enabled: enabled,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (allowClear && hasValue && enabled)
                    IconButton(
                      tooltip: 'Xóa chọn',
                      onPressed: () {
                        field.didChange(null);
                        onChanged(null);
                      },
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: Icon(Icons.arrow_drop_down),
                  ),
                ],
              ),
            ),
            child: Text(
              hasValue ? displayText : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: enabled ? null : Theme.of(context).disabledColor,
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
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chọn Phường / Xã (TP.HCM)',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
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
                              icon: const Icon(Icons.close),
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
                              style: const TextStyle(color: Color(0xFFB3261E)),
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
                        child: Text('Không tìm thấy phường / xã phù hợp.'),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final ward = filtered[index];
                        final selected = ward.name == widget.selectedWard;

                        return ListTile(
                          title: Text(ward.name),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: ward.isInner
                                      ? const Color(0xFFE9F2E9)
                                      : const Color(0xFFFFF3E0),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  ward.zoneLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: ward.isInner
                                        ? const Color(0xFF17664E)
                                        : const Color(0xFF946200),
                                  ),
                                ),
                              ),
                              if (selected) ...[
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.check,
                                  color: Color(0xFF17664E),
                                ),
                              ],
                            ],
                          ),
                          onTap: () => Navigator.pop(context, ward.name),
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
