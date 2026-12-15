import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Tính danh sách các vị trí hiển thị trên thanh phân trang (0-based page index).
/// Giá trị `null` đại diện cho dấu `...`.
/// Trả về danh sách rỗng nếu `totalPages <= 1`.
List<int?> buildPaginationSlots({
  required int currentPage,
  required int totalPages,
  int maxWindow = 5,
}) {
  if (totalPages <= 1) return const [];

  final safeCurrent = currentPage.clamp(0, totalPages - 1);
  if (totalPages <= maxWindow) {
    return List<int?>.generate(totalPages, (index) => index);
  }

  // Luôn giữ trang đầu (0) và trang cuối (totalPages - 1), tổng tối đa 5 nút số.
  final lastPage = totalPages - 1;

  if (safeCurrent <= 2) {
    return [0, 1, 2, 3, null, lastPage];
  }

  if (safeCurrent >= lastPage - 2) {
    return [0, null, lastPage - 3, lastPage - 2, lastPage - 1, lastPage];
  }

  return [
    0,
    null,
    safeCurrent - 1,
    safeCurrent,
    safeCurrent + 1,
    null,
    lastPage,
  ];
}

class PaginationBar extends StatelessWidget {
  final int currentPage; // 0-based
  final int totalPages;
  final bool loading;
  final ValueChanged<int> onPageChanged;

  const PaginationBar({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
    this.loading = false,
  });

  ButtonStyle _outlinedPageStyle({double minWidth = 36}) {
    return OutlinedButton.styleFrom(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      disabledForegroundColor: AppColors.textMuted,
      side: const BorderSide(color: AppColors.border, width: 1),
      minimumSize: Size(minWidth, 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: AppTheme.tabularStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (totalPages <= 1) return const SizedBox.shrink();

    final slots = buildPaginationSlots(
      currentPage: currentPage,
      totalPages: totalPages,
    );
    final canGoPrev = !loading && currentPage > 0;
    final canGoNext = !loading && currentPage < totalPages - 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 8,
            children: [
              OutlinedButton(
                style: _outlinedPageStyle(minWidth: 0),
                onPressed: canGoPrev
                    ? () => onPageChanged(currentPage - 1)
                    : null,
                child: const Text('Trước'),
              ),
              for (final slot in slots)
                if (slot == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '...',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (slot == currentPage)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.primary,
                      disabledForegroundColor: Colors.white,
                      minimumSize: const Size(36, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: AppTheme.tabularStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: null,
                    child: Text('${slot + 1}'),
                  )
                else
                  OutlinedButton(
                    style: _outlinedPageStyle(),
                    onPressed: loading ? null : () => onPageChanged(slot),
                    child: Text('${slot + 1}'),
                  ),
              OutlinedButton(
                style: _outlinedPageStyle(minWidth: 0),
                onPressed: canGoNext
                    ? () => onPageChanged(currentPage + 1)
                    : null,
                child: const Text('Sau'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Trang ${currentPage + 1} / $totalPages',
            style: AppTheme.tabularStyle(
              fontSize: 11.5,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
