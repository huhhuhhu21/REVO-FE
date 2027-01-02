import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../../bank/models/bank_models.dart';
import '../models/admin_models.dart';
import '../models/admin_statistics.dart';

class AdminService {
  final _dio = ApiClient.instance.dio;

  // =========================
  // THỐNG KÊ & DOANH THU (G04)
  // =========================

  Future<AdminStatistics> getStatistics() async {
    final response = await _dio.get('/admin/statistics');

    return AdminStatistics.fromJson(response.data as Map<String, dynamic>);
  }

  // =========================
  // ĐƠN HÀNG, TRẢ HÀNG, HẠN CHẾ
  // =========================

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

  // =========================
  // KIỂM DUYỆT BÀI ĐĂNG (E09–E12)
  // =========================

  Future<AdminListingPage> getAdminListings({
    int page = 0,
    int size = 20,
    String? sellerId,
    String? status,
    bool? adminHidden,
    bool includeDeleted = false,
  }) async {
    final normalizedStatus = status != null && status != 'ALL' ? status : null;

    final response = await _dio.get(
      '/admin/listings',
      queryParameters: {
        'page': page,
        'size': size,
        'includeDeleted': includeDeleted.toString(),
        'sellerId': ?sellerId,
        'status': ?normalizedStatus,
        if (adminHidden != null) 'adminHidden': adminHidden.toString(),
      },
    );

    return AdminListingPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminListingDetail> getAdminListingDetail(int listingId) async {
    final response = await _dio.get('/admin/listings/$listingId');

    return AdminListingDetail.fromJson(response.data as Map<String, dynamic>);
  }

  // =========================
  // QUẢN LÝ DANH MỤC (G01–G03)
  // =========================

  Future<AdminCategoryPage> getAdminCategories({
    int page = 0,
    int size = 20,
    String status = 'ALL',
    String? query,
  }) async {
    final trimmedQuery = query?.trim();
    final effectiveQuery = (trimmedQuery != null && trimmedQuery.isNotEmpty)
        ? trimmedQuery
        : null;

    final response = await _dio.get(
      '/admin/categories',
      queryParameters: {
        'page': page,
        'size': size,
        'status': status,
        'q': ?effectiveQuery,
      },
    );

    return AdminCategoryPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminCategory> createCategory(String name) async {
    final response = await _dio.post(
      '/admin/categories',
      data: {'name': name.trim()},
    );

    return AdminCategory.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminCategory> updateCategory(int id, String name) async {
    final response = await _dio.patch(
      '/admin/categories/$id',
      data: {'name': name.trim()},
    );

    return AdminCategory.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminCategory> updateCategoryStatus(int id, String status) async {
    final response = await _dio.patch(
      '/admin/categories/$id',
      data: {'status': status},
    );

    return AdminCategory.fromJson(response.data as Map<String, dynamic>);
  }

  // =========================
  // QUẢN LÝ NGƯỜI DÙNG (E13)
  // =========================

  Future<AdminUserPage> getAdminUsers({
    int page = 0,
    int size = 20,
    String? query,
    String status = 'ALL',
    String role = 'ALL',
    bool? emailVerified,
    bool? phoneVerified,
    bool? hasPendingReports,
  }) async {
    final trimmed = query?.trim();
    final effectiveQuery = (trimmed != null && trimmed.isNotEmpty)
        ? trimmed
        : null;

    final response = await _dio.get(
      '/admin/users',
      queryParameters: {
        'page': page,
        'size': size,
        'q': ?effectiveQuery,
        if (status != 'ALL') 'status': status,
        if (role != 'ALL') 'role': role,
        if (emailVerified != null) 'emailVerified': emailVerified.toString(),
        if (phoneVerified != null) 'phoneVerified': phoneVerified.toString(),
        if (hasPendingReports != null)
          'hasPendingReports': hasPendingReports.toString(),
      },
    );

    return AdminUserPage.fromJson(response.data as Map<String, dynamic>);
  }

  /// Tạo tài khoản nhân viên vận chuyển (SHIPPER) bởi ADMIN.
  Future<AdminUserItem> createShipper({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final response = await _dio.post(
      '/admin/users/shippers',
      data: {
        'fullName': fullName.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'password': password,
      },
    );
    return AdminUserItem.fromJson(response.data as Map<String, dynamic>);
  }

  /// Bật / khóa tài khoản SHIPPER (ACTIVE <-> RESTRICTED).
  Future<AdminUserItem> updateShipperStatus(int userId, String status) async {
    final response = await _dio.patch(
      '/admin/users/shippers/$userId/status',
      data: {'status': status},
    );
    return AdminUserItem.fromJson(response.data as Map<String, dynamic>);
  }

  /// Tải ảnh biên lai chuyển khoản (ADMIN ACTIVE, purpose=TRANSFER_PROOF).
  Future<String> uploadTransferProof(XFile image) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(image.path, filename: image.name),
    });

    final response = await _dio.post(
      '/media/images',
      queryParameters: {'purpose': 'TRANSFER_PROOF'},
      data: formData,
    );

    final data = response.data as Map<String, dynamic>;
    return data['uploadToken'] as String;
  }

  /// D06b: Quyết toán chuyển khoản VietQR cho đơn hàng COMPLETED + HELD.
  Future<void> settleCod(
    int orderId, {
    required String transferReference,
    String? proofImageUploadToken,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final trimmedToken = proofImageUploadToken?.trim();
    await _dio.post(
      '/admin/orders/$orderId/settle-cod',
      data: {
        'transferReference': transferReference.trim(),
        if (trimmedToken != null && trimmedToken.isNotEmpty)
          'proofImageUploadToken': trimmedToken,
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
    );
  }

  /// Hoàn tiền chuyển khoản VietQR cho đơn hàng đang REFUND_PENDING.
  Future<void> refundOrder(
    int orderId, {
    required String transferReference,
    String? proofImageUploadToken,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final trimmedToken = proofImageUploadToken?.trim();
    await _dio.post(
      '/admin/orders/$orderId/refund',
      data: {
        'transferReference': transferReference.trim(),
        if (trimmedToken != null && trimmedToken.isNotEmpty)
          'proofImageUploadToken': trimmedToken,
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
    );
  }

  /// Danh sách giao dịch VNPay muộn cần / đã hoàn tiền.
  Future<LatePaymentRefundPage> getLatePaymentRefunds({
    int page = 0,
    int size = 20,
    String status = 'REFUND_REQUIRED',
    String? orderId,
  }) async {
    final response = await _dio.get(
      '/admin/payments/refund-required',
      queryParameters: {
        'page': page,
        'size': size,
        'status': status,
        'orderId': ?orderId,
      },
    );

    return LatePaymentRefundPage.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  /// Hoàn tiền giao dịch VNPay muộn (`REFUND_REQUIRED` -> `REFUNDED`).
  Future<void> refundLatePayment(
    int txId, {
    required String transferReference,
    String? proofImageUploadToken,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final trimmedToken = proofImageUploadToken?.trim();
    await _dio.post(
      '/admin/payments/$txId/refund',
      data: {
        'transferReference': transferReference.trim(),
        if (trimmedToken != null && trimmedToken.isNotEmpty)
          'proofImageUploadToken': trimmedToken,
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
    );
  }

  // =========================
  // THỰC THI THAO TÁC QUẢN TRỊ
  // =========================

  Future<String> execute(
    AdminAction action, {
    required String id,
    required String text,
    DateTime? actualAt,
  }) async {
    final path = switch (action) {
      AdminAction.settleCod => '/admin/orders/$id/settle-cod',

      AdminAction.approveReturn => '/admin/returns/$id/approve',

      AdminAction.rejectReturn => '/admin/returns/$id/reject',

      AdminAction.restrictUser => '/admin/users/$id/restrictions',

      AdminAction.releaseRestriction => '/admin/restrictions/$id/release',

      AdminAction.hideListing => '/admin/listings/$id/hide',

      AdminAction.unhideListing => '/admin/listings/$id/unhide',
    };

    final value = text.trim();

    final data = <String, dynamic>{};

    if (action == AdminAction.settleCod) {
      if (value.isNotEmpty) {
        data['note'] = value;
      }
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

      final messages = [
        'Đã ẩn bài đăng #$id.',
        if (result['canceledOrder'] == true) 'Đơn hàng liên quan đã bị hủy.',
        if (result['returnShippingPending'] == true)
          'Đơn hàng đang chờ chuyển hoàn.',
      ];

      return messages.join('\n');
    }

    if (action == AdminAction.unhideListing && response.data is Map) {
      final result = response.data as Map;
      final visible = result['publiclyVisible'] == true;
      return visible
          ? 'Đã bỏ ẩn bài đăng #$id. Bài đăng đã hiển thị công khai trở lại.'
          : 'Đã bỏ ẩn bài đăng #$id.';
    }

    return '${action.label} thành công.';
  }
}
