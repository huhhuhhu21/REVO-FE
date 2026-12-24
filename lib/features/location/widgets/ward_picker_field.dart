import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/ward_picker_bottom_sheet.dart';
import '../models/location_models.dart';

class WardPickerField extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? hintText;
  final bool enabled;
  final bool allowClear;
  final bool allowAllOption;
  final FormFieldValidator<String>? validator;
  final List<ServiceWard>? wards;
  final IconData icon;
  final String? fromWard;
  final String? fromZone;
  final ShippingFeeQuote? currentQuote;

  const WardPickerField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Phường / Xã (TP.HCM)',
    this.hintText,
    this.enabled = true,
    this.allowClear = false,
    this.allowAllOption = false,
    this.validator,
    this.wards,
    this.icon = Icons.map_outlined,
    this.fromWard,
    this.fromZone,
    this.currentQuote,
  });

  Future<void> _openSheet(
    BuildContext context,
    FormFieldState<String> field,
  ) async {
    if (!enabled) return;

    FocusScope.of(context).unfocus();

    final selection = await WardPickerBottomSheet.show(
      context,
      selectedWard: value,
      initialWards: wards,
      allowAllOption: allowAllOption,
      fromWard: fromWard,
      fromZone: fromZone,
      currentQuote: currentQuote,
    );

    if (selection != null) {
      field.didChange(selection.ward);
      onChanged(selection.ward);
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
