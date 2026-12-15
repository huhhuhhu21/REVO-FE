import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Dòng hiển thị mục tiền / tổng tiền dạng hóa đơn,
/// luôn áp `FontFeature.tabularFigures()` để các con số căn thẳng cột.
class ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Widget? badge;
  final bool emphasize;
  final Color? valueColor;
  final Color? labelColor;
  final EdgeInsetsGeometry padding;

  const ReceiptRow({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.badge,
    this.emphasize = false,
    this.valueColor,
    this.labelColor,
    this.padding = const EdgeInsets.symmetric(vertical: 5),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: emphasize
            ? CrossAxisAlignment.baseline
            : CrossAxisAlignment.start,
        textBaseline: emphasize ? TextBaseline.alphabetic : null,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: emphasize ? 14.5 : 13.5,
                    fontWeight: emphasize ? FontWeight.w700 : FontWeight.w400,
                    color:
                        labelColor ??
                        (emphasize
                            ? AppColors.textPrimary
                            : AppColors.textSecondary),
                    height: 1.35,
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(height: 4),
                  badge!,
                ],
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            textAlign: TextAlign.end,
            style: AppTheme.tabularStyle(
              fontSize: emphasize ? 18 : 13.5,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
              color:
                  valueColor ??
                  (emphasize ? AppColors.primary : AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Đường ngăn cách nét đứt mảnh dùng giữa phần bóc tách phí và tổng tiền hóa đơn.
class ReceiptDivider extends StatelessWidget {
  final Color color;
  final double verticalPadding;

  const ReceiptDivider({
    super.key,
    this.color = AppColors.borderStrong,
    this.verticalPadding = 10,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const dashWidth = 5.0;
          const dashGap = 4.0;
          final count = (constraints.maxWidth / (dashWidth + dashGap))
              .floor()
              .clamp(1, 200);
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              count,
              (_) => SizedBox(
                width: dashWidth,
                height: 1,
                child: DecoratedBox(decoration: BoxDecoration(color: color)),
              ),
            ),
          );
        },
      ),
    );
  }
}
