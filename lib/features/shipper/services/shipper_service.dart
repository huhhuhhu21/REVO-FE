import '../../../core/network/api_client.dart';
import '../models/shipper_models.dart';

class ShipperService {
  final _dio = ApiClient.instance.dio;

  Future<ShipperOrderPage> getOrders({
    required String scope,
    String? status,
    String? orderId,
    int page = 0,
    int size = 20,
  }) async {
    final normalizedStatus =
        status != null && status.isNotEmpty && status != 'ALL' ? status : null;
    final response = await _dio.get(
      '/shipper/orders',
      queryParameters: {
        'scope': scope,
        'page': page,
        'size': size,
        'status': ?normalizedStatus,
        'orderId': ?orderId,
      },
    );
    return ShipperOrderPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ShipperReturnPage> getReturns({
    required String scope,
    String? status,
    String? orderId,
    int page = 0,
    int size = 20,
  }) async {
    final normalizedStatus =
        status != null && status.isNotEmpty && status != 'ALL' ? status : null;
    final response = await _dio.get(
      '/shipper/returns',
      queryParameters: {
        'scope': scope,
        'page': page,
        'size': size,
        'status': ?normalizedStatus,
        'orderId': ?orderId,
      },
    );
    return ShipperReturnPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<String> execute(
    ShipperAction action, {
    required int targetId,
    String text = '',
    DateTime? actualAt,
  }) async {
    final path = switch (action) {
      ShipperAction.pickup => '/shipper/orders/$targetId/pickup',
      ShipperAction.pickupFailed => '/shipper/orders/$targetId/pickup-failed',
      ShipperAction.deliver => '/shipper/orders/$targetId/deliver',
      ShipperAction.deliveryFailed => '/shipper/orders/$targetId/delivery-failed',
      ShipperAction.completeReturnShipping =>
        '/shipper/orders/$targetId/return-shipping/complete',
      ShipperAction.returnHandover => '/shipper/returns/$targetId/handover',
      ShipperAction.returnHandoverFailed =>
        '/shipper/returns/$targetId/handover-failed',
      ShipperAction.returnReceipt => '/shipper/returns/$targetId/receipt',
    };

    final value = text.trim();
    final eventTime = (actualAt ?? DateTime.now()).toUtc().toIso8601String();
    final data = <String, dynamic>{'actualAt': eventTime};

    if (action.requiresReason) {
      data['reason'] = value;
    } else {
      data['note'] = value.isEmpty ? null : value;
    }

    await _dio.post(path, data: data);
    return '${action.label} thành công.';
  }
}
