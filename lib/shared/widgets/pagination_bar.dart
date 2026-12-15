import 'package:flutter/material.dart';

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

  return [0, null, safeCurrent - 1, safeCurrent, safeCurrent + 1, null, lastPage];
}

class PaginationBar extends StatelessWidget {
  static const _primaryColor = Color(0xFF17664E);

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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 8,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: canGoPrev ? () => onPageChanged(currentPage - 1) : null,
                child: const Text('Trước'),
              ),
              for (final slot in slots)
                if (slot == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '...',
                      style: TextStyle(
                        color: Color(0xFF66756B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else if (slot == currentPage)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _primaryColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(38, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: null,
                    child: Text(
                      '${slot + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  )
                else
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(38, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: loading ? null : () => onPageChanged(slot),
                    child: Text('${slot + 1}'),
                  ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: canGoNext ? () => onPageChanged(currentPage + 1) : null,
                child: const Text('Sau'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Trang ${currentPage + 1} / $totalPages',
            style: const TextStyle(fontSize: 12, color: Color(0xFF66756B)),
          ),
        ],
      ),
    );
  }
}
