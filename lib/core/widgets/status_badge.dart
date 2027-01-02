import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Badge trạng thái tô màu ngữ nghĩa (nền nhạt + chữ đậm, chấm trạng thái tùy chọn),
/// đồng bộ 1:1 với `.badge` trong `revo_full_redesign.html`.
class StatusBadge extends StatelessWidget {
  final String label;
  final StatusTone tone;
  final bool showDot;
  final IconData? icon;
  final bool showBorder;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.showDot = true,
    this.icon,
    this.showBorder = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    this.fontSize = 11.5,
  });

  /// Tự động chọn cặp màu ngữ nghĩa theo mã trạng thái từ API
  /// (Yêu cầu mua, Đơn hàng, COD, Trả hàng, Bài đăng, Danh mục, Báo cáo, Hạn chế).
  factory StatusBadge.fromStatus(
    String status, {
    Key? key,
    String? label,
    bool showDot = true,
    IconData? icon,
    bool showBorder = false,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: 8,
      vertical: 4,
    ),
    double fontSize = 11.5,
  }) {
    return StatusBadge(
      key: key,
      label: (label != null && label.isNotEmpty)
          ? label
          : _defaultLabelFor(status),
      tone: AppColors.toneForStatus(status),
      showDot: showDot,
      icon: icon,
      showBorder: showBorder,
      padding: padding,
      fontSize: fontSize,
    );
  }

  static String _defaultLabelFor(String status) {
    return switch (status.trim().toUpperCase()) {
      'PENDING' => 'Chờ xác nhận',
      'ACCEPTED' => 'Đã chấp nhận',
      'REJECTED' => 'Đã từ chối',
      'EXPIRED' => 'Hết hạn',
      'ENDED' => 'Đã kết thúc',
      'PENDING_PAYMENT' => 'Chờ thanh toán',
      'PENDING_PICKUP' => 'Chờ lấy hàng',
      'PENDING_SELLER_RESPONSE' => 'Chờ người bán phản hồi',
      'IN_TRANSIT' => 'Đang vận chuyển',
      'DELIVERED' => 'Đã giao hàng',
      'COMPLETED' => 'Hoàn thành',
      'CANCELED' => 'Đã hủy',
      'RETURNED' => 'Đã trả hàng',
      'PROCESSING' => 'Đang xử lý',
      'CANCEL_PENDING' => 'Chờ chuyển hoàn',
      'AWAITING_HANDOVER' => 'Chờ bàn giao hàng trả',
      'RETURNING' => 'Đang chuyển hoàn',
      'HANDOVER_EXPIRED' => 'Quá hạn bàn giao',
      'NOT_COLLECTED' => 'Chưa thanh toán',
      'HELD' => 'Đang tạm giữ',
      'SETTLED' => 'Đã quyết toán',
      'REFUND_PENDING' => 'Chờ hoàn tiền',
      'REFUND_REQUIRED' => 'Cần hoàn tiền',
      'REFUNDED' => 'Đã hoàn tiền',
      'NO_COLLECTION' => 'Không thu tiền',
      'ONLINE' => 'VNPay',
      'COD' => 'COD',
      'AVAILABLE' => 'Đang bán',
      'IN_TRANSACTION' => 'Đang giao dịch',
      'HIDDEN' => 'Đã ẩn',
      'SOLD' => 'Đã bán',
      'ADMIN_HIDDEN' => 'Quản trị đã ẩn',
      'ACTIVE' => 'Hoạt động',
      'INACTIVE' => 'Ngừng sử dụng',
      'RESTRICTED' => 'Đang bị hạn chế',
      'PENDING_VERIFICATION' => 'Chờ xác minh',
      'OPEN' => 'Chờ xử lý',
      'RESOLVED' => 'Đã giải quyết',
      'IGNORED' => 'Đã bỏ qua',
      _ => status,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.paletteFor(tone);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: AppRadius.badgeBorder,
        border: showBorder
            ? Border.all(color: palette.border, width: 1)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: palette.foreground),
            const SizedBox(width: 4),
          ] else if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: palette.foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.foreground,
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
