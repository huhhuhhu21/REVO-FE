import '../../../core/network/api_client.dart';
import '../models/admin_models.dart';

class AdminService {
  final _dio = ApiClient.instance.dio;

  Future<AdminPage> getOrders({
    int page = 0,
    String status = 'ALL',
    String codStatus = 'ALL',
    String? orderId,
  }) async {
    final response = await _dio.get(
      '/admin/orders',
      queryParameters: {
        'page': page,
        'size': 20,
        'status': status,
        'codStatus': codStatus,
        'orderId': ?orderId,
      },
    );

    return AdminPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminPage> getReturns({
    int page = 0,
    String status = 'ALL',
    String? orderId,
  }) async {
    final response = await _dio.get(
      '/admin/returns',
      queryParameters: {
        'page': page,
        'size': 20,
        'status': status,
        'orderId': ?orderId,
      },
    );

    return AdminPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminPage> getRestrictions({
    int page = 0,
    bool activeOnly = true,
    String? userId,
  }) async {
    final response = await _dio.get(
      '/admin/restrictions',
      queryParameters: {
        'page': page,
        'size': 20,
        'activeOnly': activeOnly.toString(),
        'userId': ?userId,
      },
    );

    return AdminPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<String> execute(
    AdminAction action, {
    required String id,
    required String text,
    DateTime? actualAt,
  }) async {
    final path = switch (action) {
      AdminAction.pickup => '/admin/orders/$id/pickup',

      AdminAction.deliver => '/admin/orders/$id/deliver',

      AdminAction.deliveryFailed => '/admin/orders/$id/delivery-failed',

      AdminAction.completeReturnShipping =>
        '/admin/orders/$id/return-shipping/complete',

      AdminAction.approveReturn => '/admin/returns/$id/approve',

      AdminAction.rejectReturn => '/admin/returns/$id/reject',

      AdminAction.returnHandover => '/admin/returns/$id/handover',

      AdminAction.returnReceipt => '/admin/returns/$id/receipt',

      AdminAction.restrictUser => '/admin/users/$id/restrictions',

      AdminAction.releaseRestriction => '/admin/restrictions/$id/release',

      AdminAction.hideListing => '/admin/listings/$id/hide',
    };

    final value = text.trim();

    final data = <String, dynamic>{};

    if (action.requiresTime) {
      if (actualAt == null) {
        throw ArgumentError('actualAt is required');
      }

      data['actualAt'] = actualAt.toUtc().toIso8601String();

      data['note'] = value.isEmpty ? null : value;
    } else if (action == AdminAction.deliveryFailed) {
      data['actualAt'] = (actualAt ?? DateTime.now()).toUtc().toIso8601String();
      data['reason'] = value;
    } else if (action == AdminAction.approveReturn) {
      data['note'] = value.isEmpty ? null : value;
    } else if (action == AdminAction.releaseRestriction) {
      data['releaseReason'] = value;
    } else {
      data['reason'] = value;
    }

    final response = await _dio.post(path, data: data);

    if (action == AdminAction.hideListing && response.data is Map) {
      final result = response.data as Map;

      final ended = result['endedPendingRequests'];

      final messages = [
        'Đã ẩn bài đăng #$id.',
        if (ended is int && ended > 0) '$ended yêu cầu mua đã kết thúc.',
        if (result['canceledOrder'] == true) 'Đơn hàng liên quan đã bị hủy.',
        if (result['returnShippingPending'] == true)
          'Đơn hàng đang chờ chuyển hoàn.',
      ];

      return messages.join('\n');
    }

    return '${action.label} thành công.';
  }
}
