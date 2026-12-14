import '../../transaction/models/transaction_models.dart';

class AdminPage {
  final List<TransactionRecord> items;
  final int page;
  final int totalElements;
  final bool hasNext;

  const AdminPage({
    required this.items,
    required this.page,
    required this.totalElements,
    required this.hasNext,
  });

  factory AdminPage.fromJson(Map<String, dynamic> json) {
    return AdminPage(
      items: (json['items'] as List)
          .map((item) => TransactionRecord(item as Map<String, dynamic>))
          .toList(),
      page: json['page'] as int,
      totalElements: json['totalElements'] as int,
      hasNext: json['hasNext'] as bool,
    );
  }
}

enum AdminAction {
  pickup('Xác nhận lấy hàng', 'Mã đơn hàng'),
  deliver('Xác nhận giao hàng', 'Mã đơn hàng'),
  deliveryFailed('Báo giao thất bại', 'Mã đơn hàng'),
  completeReturnShipping('Xác nhận chuyển hoàn', 'Mã đơn hàng'),
  approveReturn('Chấp nhận trả hàng', 'Mã yêu cầu trả hàng'),
  rejectReturn('Từ chối trả hàng', 'Mã yêu cầu trả hàng'),
  returnHandover('Xác nhận bàn giao hàng trả', 'Mã yêu cầu trả hàng'),
  returnReceipt('Xác nhận nhận lại hàng', 'Mã yêu cầu trả hàng'),
  restrictUser('Hạn chế tài khoản', 'ID người dùng'),
  releaseRestriction('Gỡ hạn chế', 'Mã hạn chế'),
  hideListing('Ẩn bài đăng', 'ID bài đăng');

  final String label;
  final String idLabel;

  const AdminAction(this.label, this.idLabel);

  bool get requiresTime => switch (this) {
    pickup ||
    deliver ||
    completeReturnShipping ||
    returnHandover ||
    returnReceipt => true,
    _ => false,
  };

  bool get requiresReason => switch (this) {
    rejectReturn ||
    restrictUser ||
    releaseRestriction ||
    hideListing ||
    deliveryFailed => true,
    _ => false,
  };

  bool get destructive => switch (this) {
    rejectReturn || restrictUser || hideListing || deliveryFailed => true,
    _ => false,
  };

  int? get maxLength {
    if (requiresTime) return 500;

    if (requiresReason || this == approveReturn) return 2000;

    return null;
  }

  String get description => switch (this) {
    pickup => 'Xác nhận đơn vị vận chuyển đã nhận hàng từ người bán.',
    deliver => 'Xác nhận người mua đã nhận hàng và ghi nhận thu COD (nếu có).',
    deliveryFailed =>
      'Ghi nhận giao hàng thất bại và chuyển đơn sang trạng thái '
          'chờ chuyển hoàn về người bán.',
    completeReturnShipping =>
      'Xác nhận hàng đã được chuyển về người bán '
          'sau khi có yêu cầu hủy.',
    approveReturn =>
      'Chấp nhận yêu cầu và cho phép người mua bàn giao hàng trả.',
    rejectReturn => 'Từ chối yêu cầu trả hàng. Cần ghi rõ lý do.',
    returnHandover =>
      'Xác nhận người mua đã bàn giao hàng trả cho đơn vị vận chuyển.',
    returnReceipt =>
      'Xác nhận người bán đã nhận lại hàng. '
          'Backend sẽ xử lý hoàn COD theo nghiệp vụ.',
    restrictUser =>
      'Hạn chế tài khoản và xử lý các giao dịch liên quan '
          'theo quy tắc backend.',
    releaseRestriction => 'Gỡ hạn chế tài khoản nếu đáp ứng đủ điều kiện.',
    hideListing =>
      'Ẩn bài đăng khỏi hệ thống. Thao tác có thể ảnh hưởng '
          'đến các yêu cầu mua và đơn hàng liên quan.',
  };
}
