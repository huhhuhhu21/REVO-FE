import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../models/transaction_models.dart';

class TransactionService {
  final _dio = ApiClient.instance.dio;

  TransactionRecord _record(dynamic data) {
    return TransactionRecord(data as Map<String, dynamic>);
  }

  List<TransactionRecord> _records(dynamic data) {
    return (data as List).map(_record).toList();
  }

  // =========================
  // YÊU CẦU MUA
  // =========================

  Future<TransactionRecord> createPurchaseRequest(
    Map<String, dynamic> data,
  ) async {
    final response = await _dio.post('/purchase-requests', data: data);

    return _record(response.data);
  }

  Future<List<TransactionRecord>> getPurchaseRequests({
    required bool received,
    String status = 'ALL',
  }) async {
    final path = received
        ? '/purchase-requests/received'
        : '/purchase-requests/sent';

    final response = await _dio.get(path, queryParameters: {'status': status});

    return _records(response.data);
  }

  Future<TransactionRecord> getPurchaseDetail(int id) async {
    final response = await _dio.get('/purchase-requests/$id');

    return _record(response.data);
  }

  Future<int> acceptPurchase(int id) async {
    final response = await _dio.post('/purchase-requests/$id/accept');

    final data = response.data as Map<String, dynamic>;

    final order = data['order'] as Map<String, dynamic>;

    return order['id'] as int;
  }

  Future<void> rejectPurchase(int id) async {
    await _dio.post('/purchase-requests/$id/reject');
  }

  Future<void> withdrawPurchase(int id) async {
    await _dio.post('/purchase-requests/$id/withdraw');
  }

  // =========================
  // ĐƠN HÀNG
  // =========================

  Future<List<TransactionRecord>> getOrders({
    String role = 'ALL',
    String status = 'ALL',
  }) async {
    final response = await _dio.get(
      '/orders',
      queryParameters: {'role': role, 'status': status},
    );

    return _records(response.data);
  }

  Future<TransactionRecord> getOrderDetail(int id) async {
    final response = await _dio.get('/orders/$id');

    return _record(response.data);
  }

  Future<String> cancelOrder(int id, String reason) async {
    final response = await _dio.post(
      '/orders/$id/cancel',
      data: {'reason': reason.trim()},
    );

    if (response.statusCode == 202) {
      final data = response.data as Map<String, dynamic>;

      return data['message'] as String? ??
          'Đã gửi yêu cầu hủy. Đang chờ chuyển hoàn.';
    }

    return 'Đã hủy đơn hàng.';
  }

  Future<void> confirmCompletion(int id) async {
    await _dio.post('/orders/$id/confirm-completion');
  }

  // =========================
  // TRẢ HÀNG
  // =========================

  Future<TransactionRecord?> getReturnRequest(int orderId) async {
    final response = await _dio.get('/orders/$orderId/returns');

    final data = response.data as Map<String, dynamic>;

    final result = data['returnRequest'];

    return result == null ? null : _record(result);
  }

  Future<String> uploadReturnEvidence(XFile image) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(image.path, filename: image.name),
    });

    final response = await _dio.post(
      '/media/images',
      queryParameters: {'purpose': 'RETURN_EVIDENCE'},
      data: formData,
    );

    final data = response.data as Map<String, dynamic>;

    return data['uploadToken'] as String;
  }

  Future<void> createReturnRequest({
    required int orderId,
    required String reason,
    required List<String> imageTokens,
  }) async {
    await _dio.post(
      '/orders/$orderId/returns',
      data: {
        'reason': reason.trim(),
        'evidenceImages': [
          for (final token in imageTokens) {'uploadToken': token},
        ],
      },
    );
  }
}
