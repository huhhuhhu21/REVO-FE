import 'package:flutter/material.dart';

/// Bảng màu chuẩn đồng bộ 1:1 với Design Tokens trong
/// `frontend/design_preview/revo_full_redesign.html`.
abstract final class AppColors {
  // Brand & Surface Tokens
  static const Color primary = Color(0xFF145C46);
  static const Color primaryHover = Color(0xFF0F4A38);
  static const Color primarySoft = Color(0xFFE8F3EF);
  static const Color logoAccent = Color(0xFF8DE0C2);

  static const Color background = Color(0xFFF4F6F4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF8FAF8);
  static const Color lockedFill = Color(0xFFF1F4F2);

  static const Color border = Color(0xFFE2E7E4);
  static const Color borderStrong = Color(0xFFCBD4CE);
  static const Color dividerSoft = Color(0xFFEEF2EF);

  static const Color textPrimary = Color(0xFF18221E);
  static const Color textSecondary = Color(0xFF5F6E67);
  static const Color textMuted = Color(0xFF84938C);

  // Semantic Status Tokens (5 cặp trạng thái ngữ nghĩa)
  static const Color successBg = Color(0xFFE8F5EE);
  static const Color successText = Color(0xFF145C46);
  static const Color successBorder = Color(0xFFB8DFCD);

  static const Color warningBg = Color(0xFFFEF4E2);
  static const Color warningText = Color(0xFF9A5700);
  static const Color warningBorder = Color(0xFFF3D69E);
  static const Color warningBanner = Color(0xFFB86207);

  static const Color infoBg = Color(0xFFEAF2FE);
  static const Color infoText = Color(0xFF1854B5);
  static const Color infoBorder = Color(0xFFBBD4FA);

  static const Color dangerBg = Color(0xFFFDECEC);
  static const Color dangerText = Color(0xFFB42318);
  static const Color dangerBorder = Color(0xFFF4C2C0);

  static const Color neutralBg = Color(0xFFECEFED);
  static const Color neutralText = Color(0xFF526059);
  static const Color neutralBorder = Color(0xFFD6DDD9);

  static const StatusPalette success = StatusPalette(
    background: successBg,
    foreground: successText,
    border: successBorder,
  );

  static const StatusPalette warning = StatusPalette(
    background: warningBg,
    foreground: warningText,
    border: warningBorder,
  );

  static const StatusPalette info = StatusPalette(
    background: infoBg,
    foreground: infoText,
    border: infoBorder,
  );

  static const StatusPalette danger = StatusPalette(
    background: dangerBg,
    foreground: dangerText,
    border: dangerBorder,
  );

  static const StatusPalette neutral = StatusPalette(
    background: neutralBg,
    foreground: neutralText,
    border: neutralBorder,
  );

  static StatusPalette paletteFor(StatusTone tone) {
    return switch (tone) {
      StatusTone.success => success,
      StatusTone.warning => warning,
      StatusTone.info => info,
      StatusTone.danger => danger,
      StatusTone.neutral => neutral,
    };
  }

  /// Ánh xạ tự động mã trạng thái nghiệp vụ (Yêu cầu mua, Đơn hàng, COD,
  /// Trả hàng, Bài đăng, Danh mục, Báo cáo, Hạn chế) sang nhóm màu ngữ nghĩa.
  static StatusTone toneForStatus(String status) {
    return switch (status.trim().toUpperCase()) {
      // Hoàn thành / Hoạt động / Đã chấp nhận / Đã quyết toán
      'ACCEPTED' ||
      'DELIVERED' ||
      'COMPLETED' ||
      'SETTLED' ||
      'AVAILABLE' ||
      'ACTIVE' ||
      'RESOLVED' ||
      'SUCCESS' ||
      'APPROVED' => StatusTone.success,

      // Chờ xử lý / Chờ thanh toán / Chờ chuyển hoàn / Chờ hoàn tiền / Đã trả hàng / Chờ bàn giao
      'PENDING' ||
      'PENDING_PAYMENT' ||
      'PROCESSING' ||
      'AWAITING_HANDOVER' ||
      'CANCEL_PENDING' ||
      'REFUND_PENDING' ||
      'RETURNED' ||
      'OPEN' ||
      'PENDING_VERIFICATION' => StatusTone.warning,

      // Chờ lấy hàng / Đang giao / Đang chuyển hoàn / Đang giữ tiền / VNPay / Đang giao dịch / Chờ người bán phản hồi
      'PENDING_PICKUP' ||
      'PENDING_SELLER_RESPONSE' ||
      'IN_TRANSIT' ||
      'RETURNING' ||
      'HELD' ||
      'ONLINE' ||
      'IN_TRANSACTION' => StatusTone.info,

      // Hủy / Từ chối / Thất bại / Bị ẩn hoặc hạn chế
      'REJECTED' ||
      'CANCELED' ||
      'HANDOVER_EXPIRED' ||
      'DELIVERY_FAILED' ||
      'PICKUP_FAILED' ||
      'FAILED' ||
      'REFUND_REQUIRED' ||
      'RESTRICTED' ||
      'ADMIN_HIDDEN' => StatusTone.danger,

      // Trung tính (Hết hạn / Kết thúc / Ẩn / Đã bán / Ngừng dùng / COD / Hoàn tiền)
      'EXPIRED' ||
      'ENDED' ||
      'HIDDEN' ||
      'SOLD' ||
      'INACTIVE' ||
      'COD' ||
      'NOT_COLLECTED' ||
      'NO_COLLECTION' ||
      'REFUNDED' ||
      'IGNORED' ||
      _ => StatusTone.neutral,
    };
  }
}

enum StatusTone { success, warning, info, danger, neutral }

@immutable
class StatusPalette {
  final Color background;
  final Color foreground;
  final Color border;

  const StatusPalette({
    required this.background,
    required this.foreground,
    required this.border,
  });
}

/// Thông số bán kính bo góc đồng bộ với `--r-*` trong file HTML preview.
abstract final class AppRadius {
  static const double card = 16;
  static const double input = 12;
  static const double inner = 12;
  static const double badge = 8;
  static const double pill = 999;
  static const double sheet = 22;
  static const double dialog = 20;

  static const BorderRadius cardBorder = BorderRadius.all(
    Radius.circular(card),
  );
  static const BorderRadius inputBorder = BorderRadius.all(
    Radius.circular(input),
  );
  static const BorderRadius innerBorder = BorderRadius.all(
    Radius.circular(inner),
  );
  static const BorderRadius badgeBorder = BorderRadius.all(
    Radius.circular(badge),
  );
  static const BorderRadius pillBorder = BorderRadius.all(
    Radius.circular(pill),
  );
}

/// Khoảng cách bố cục chuẩn (lưới 4/8/12/14/16/20 dp).
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double cardPadding = 14;
  static const double screen = 16;
  static const double lg = 20;
  static const double xl = 24;

  static const double buttonHeight = 46;
  static const double compactButtonHeight = 36;
  static const double navBarHeight = 64;
}
