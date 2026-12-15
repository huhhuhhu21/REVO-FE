import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Thanh hành động cố định dưới đáy màn hình (`bottomNavigationBar`),
/// có `SafeArea`, nền trắng, viền trên mảnh, hỗ trợ 1 nút chính hoặc
/// 2 nút phụ/chính (hoặc kèm cụm tóm tắt/menu trái) cao 48–52px.
class StickyBottomBar extends StatelessWidget {
  final Widget? leading;
  final Widget? secondary;
  final Widget? primary;
  final Widget? child;
  final int secondaryFlex;
  final int primaryFlex;
  final double buttonHeight;
  final double spacing;
  final EdgeInsetsGeometry padding;

  const StickyBottomBar({
    super.key,
    this.leading,
    this.secondary,
    this.primary,
    this.child,
    this.secondaryFlex = 1,
    this.primaryFlex = 1,
    this.buttonHeight = AppSpacing.buttonHeight,
    this.spacing = 10,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.screen,
      vertical: 10,
    ),
  }) : assert(
         child != null || primary != null || secondary != null,
         'StickyBottomBar requires child, primary, or secondary.',
       );

  @override
  Widget build(BuildContext context) {
    final content =
        child ??
        Row(
          children: [
            if (leading != null) ...[
              leading!,
              SizedBox(width: spacing),
            ],
            if (secondary != null)
              Expanded(
                flex: secondaryFlex,
                child: SizedBox(height: buttonHeight, child: secondary),
              ),
            if (secondary != null && primary != null)
              SizedBox(width: spacing),
            if (primary != null)
              Expanded(
                flex: primaryFlex,
                child: SizedBox(height: buttonHeight, child: primary),
              ),
          ],
        );

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: padding, child: content),
      ),
    );
  }
}
