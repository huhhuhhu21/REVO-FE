import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../models/transaction_models.dart';

class TransactionService {
  final _dio = ApiClient.instance.dio;

  TransactionRecord _record(dynamic data) {
    return TransactionRecord(data as Map<String, dynamic>);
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

  Future<TransactionPage> getPurchaseRequests({
    required bool received,
    String status = 'ALL',
    int page = 0,
    int size = 20,
  }) async {
    final path = received
        ? '/purchase-requests/received'
        : '/purchase-requests/sent';

    final response = await _dio.get(
      path,
      queryParameters: {'status': status, 'page': page, 'size': size},
    );

    return TransactionPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<TransactionRecord> getPurchaseDetail(int id) async {
    final response = await _dio.get('/purchase-requests/$id');

    return _record(response.data);
  }

  Future<int> acceptPurchase(int id) async {
    final response = await _dio.post('/purchase-requests/$id/accept');

    final data = response.data as Map<String, dynamic>;

    final order = data['order'] as Map<String, dynamic>;

    return (order['id'] as num).toInt();
  }

  Future<void> rejectPurchase(int id) async {
    await _dio.post('/purchase-requests/$id/reject');
  }

  Future<void> withdrawPurchase(int id) async {
    await _dio.post('/purchase-requests/$id/withdraw');
  }

  // =========================
  // ĐƠN HÀNG & THANH TOÁN
  // =========================

  Future<TransactionPage> getOrders({
    String role = 'ALL',
    String status = 'ALL',
    int page = 0,
    int size = 20,
  }) async {
    final response = await _dio.get(
      '/orders',
      queryParameters: {
        'role': role,
        'status': status,
        'page': page,
        'size': size,
      },
    );

    return TransactionPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<TransactionRecord> getOrderDetail(int id) async {
    final response = await _dio.get('/orders/$id');

    return _record(response.data);
  }

  Future<VnpayPaymentSession> createVnpayPayment(int orderId) async {
    final response = await _dio.post('/orders/$orderId/payments/create');

    return VnpayPaymentSession.fromJson(response.data as Map<String, dynamic>);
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
    String? evidenceVideoUploadToken,
  }) async {
    final videoToken = evidenceVideoUploadToken?.trim();
    await _dio.post(
      '/orders/$orderId/returns',
      data: {
        'reason': reason.trim(),
        'evidenceImages': [
          for (final token in imageTokens) {'uploadToken': token},
        ],
        if (videoToken != null && videoToken.isNotEmpty)
          'evidenceVideoUploadToken': videoToken,
      },
    );
  }

  /// D01b: Người bán phản hồi yêu cầu trả hàng (`AGREE` hoặc `DISPUTE`).
  Future<TransactionRecord> respondReturnRequest({
    required int orderId,
    required String action,
    String? responseText,
    List<String> imageTokens = const [],
    String? evidenceVideoUploadToken,
  }) async {
    final trimmed = responseText?.trim();
    final videoToken = evidenceVideoUploadToken?.trim();
    final isDispute = action.toUpperCase() == 'DISPUTE';

    final response = await _dio.post(
      '/orders/$orderId/returns/seller-response',
      data: {
        'action': action.toUpperCase(),
        'response': (trimmed == null || trimmed.isEmpty) ? null : trimmed,
        if (isDispute && imageTokens.isNotEmpty)
          'evidenceImages': [
            for (final token in imageTokens) {'uploadToken': token},
          ],
        if (isDispute && videoToken != null && videoToken.isNotEmpty)
          'evidenceVideoUploadToken': videoToken,
      },
    );

    return _record(response.data);
  }
}
