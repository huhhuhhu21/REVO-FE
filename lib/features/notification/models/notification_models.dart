import 'package:flutter/material.dart';

class AppNotification {
  final int id;
  final String type;
  final String content;
  final String? refType;
  final int? refId;
  final String? readAt;
  final String? createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.content,
    this.refType,
    this.refId,
    this.readAt,
    this.createdAt,
  });

  bool get isRead => readAt != null && readAt!.isNotEmpty;

  String get typeLabel {
    if (type == 'PURCHASE_REQUEST_UPDATED') {
      final lower = content.toLowerCase();
      if (lower.contains('chấp nhận')) {
        return 'Yêu cầu mua được chấp nhận';
      }
      if (lower.contains('từ chối')) {
        return 'Yêu cầu mua bị từ chối';
      }
      if (lower.contains('hết hạn')) {
        return 'Yêu cầu mua đã hết hạn';
      }
      return 'Yêu cầu mua đã kết thúc';
    }
    return notificationTypeLabel(type);
  }

  IconData get icon => notificationTypeIcon(type);

  AppNotification copyWith({String? readAt}) {
    return AppNotification(
      id: id,
      type: type,
      content: content,
      refType: refType,
      refId: refId,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: (json['id'] as num).toInt(),
      type: json['type'] as String? ?? '',
      content: json['content'] as String? ?? '',
      refType: json['refType'] as String?,
      refId: (json['refId'] as num?)?.toInt(),
      readAt: json['readAt'] as String?,
      createdAt: json['createdAt'] as String?,
    );
  }
}

class NotificationPage {
  final List<AppNotification> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const NotificationPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory NotificationPage.fromJson(Map<String, dynamic> json) {
    return NotificationPage(
      items: (json['items'] as List? ?? [])
          .map((item) => AppNotification.fromJson(item as Map<String, dynamic>))
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

String notificationTypeLabel(String type) {
  return switch (type) {
    'PURCHASE_REQUEST_RECEIVED' => 'Yêu cầu mua mới',
    'PURCHASE_REQUEST_UPDATED' => 'Yêu cầu mua đã kết thúc',
    'INSTANT_BUY_ORDER_CREATED' => 'Đơn mua ngay mới',
    'ORDER_CANCEL_REQUESTED' => 'Yêu cầu hủy đơn hàng',
    'ORDER_CANCELED' => 'Đơn hàng đã hủy',
    'ORDER_DELIVERED' => 'Giao hàng thành công',
    'ORDER_COMPLETED' => 'Đơn hàng hoàn thành',
    'ORDER_PICKUP_FAILED' => 'Lấy hàng thất bại',
    'ORDER_DELIVERY_FAILED' => 'Giao hàng thất bại',
    'PAYMENT_SUCCEEDED' => 'Thanh toán thành công',
    'PAYMENT_REFUND_REQUIRED' => 'Cần đối soát hoàn tiền VNPay',
    'COD_SETTLED' => 'Đã quyết toán tiền bán hàng',
    'COD_REFUNDED' => 'Đã hoàn tiền',
    'RETURN_REQUEST_RECEIVED' => 'Yêu cầu trả hàng mới',
    'RETURN_SELLER_AGREED' => 'Người bán đồng ý trả hàng',
    'RETURN_SELLER_DISPUTED' => 'Người bán phản biện trả hàng',
    'RETURN_SELLER_RESPONSE_EXPIRED' => 'Quá hạn 24h phản hồi trả hàng',
    'RETURN_APPROVED' => 'Đã duyệt yêu cầu trả hàng',
    'RETURN_HANDOVER_RECORDED' => 'Đã bàn giao hàng trả',
    'RETURN_HANDOVER_FAILED' => 'Bàn giao hàng trả thất bại',
    'RETURN_REJECTED' => 'Yêu cầu trả hàng bị từ chối',
    'RETURN_SHIPPING_COMPLETED' => 'Chuyển hoàn thành công',
    'RETURN_HANDOVER_EXPIRED' => 'Hết hạn bàn giao hàng trả',
    'LISTING_ADMIN_HIDDEN' => 'Bài đăng bị quản trị viên ẩn',
    'LISTING_ADMIN_UNHIDDEN' => 'Bài đăng được gỡ ẩn',
    'ACCOUNT_RESTRICTED' => 'Tài khoản bị hạn chế',
    'ACCOUNT_RESTRICTION_RELEASED' => 'Tài khoản được gỡ hạn chế',
    'REPORT_RECEIVED' => 'Báo cáo / Khiếu nại mới',
    'REPORT_RESOLVED' => 'Kết quả xử lý báo cáo',
    _ => type,
  };
}

IconData notificationTypeIcon(String type) {
  return switch (type) {
    'PURCHASE_REQUEST_RECEIVED' ||
    'PURCHASE_REQUEST_UPDATED' ||
    'INSTANT_BUY_ORDER_CREATED' => Icons.shopping_bag_outlined,
    'ORDER_DELIVERED' ||
    'ORDER_COMPLETED' => Icons.local_shipping_outlined,
    'ORDER_CANCELED' ||
    'ORDER_CANCEL_REQUESTED' ||
    'ORDER_PICKUP_FAILED' ||
    'ORDER_DELIVERY_FAILED' => Icons.cancel_outlined,
    'PAYMENT_SUCCEEDED' => Icons.account_balance_wallet_outlined,
    'PAYMENT_REFUND_REQUIRED' => Icons.warning_amber_outlined,
    'COD_SETTLED' || 'COD_REFUNDED' => Icons.payments_outlined,
    'RETURN_REQUEST_RECEIVED' ||
    'RETURN_SELLER_AGREED' ||
    'RETURN_SELLER_DISPUTED' ||
    'RETURN_SELLER_RESPONSE_EXPIRED' ||
    'RETURN_APPROVED' ||
    'RETURN_HANDOVER_RECORDED' ||
    'RETURN_HANDOVER_FAILED' ||
    'RETURN_REJECTED' ||
    'RETURN_SHIPPING_COMPLETED' ||
    'RETURN_HANDOVER_EXPIRED' => Icons.assignment_return_outlined,
    'LISTING_ADMIN_HIDDEN' ||
    'LISTING_ADMIN_UNHIDDEN' => Icons.shield_outlined,
    'ACCOUNT_RESTRICTED' ||
    'ACCOUNT_RESTRICTION_RELEASED' => Icons.manage_accounts_outlined,
    'REPORT_RECEIVED' || 'REPORT_RESOLVED' => Icons.flag_outlined,
    _ => Icons.notifications_outlined,
  };
}
