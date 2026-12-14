import 'package:dio/dio.dart';

class ApiError {
  ApiError._();

  static int? statusCode(Object error) {
    if (error is DioException) {
      return error.response?.statusCode;
    }

    return null;
  }

  static String? code(Object error) {
    if (error is DioException) {
      final data = error.response?.data;

      if (data is Map) {
        final body = data['error'];

        if (body is Map && body['code'] is String) {
          return body['code'] as String;
        }
      }
    }

    return null;
  }

  static String message(Object error) {
    if (error is DioException) {
      final data = error.response?.data;

      if (data is Map) {
        final body = data['error'];

        if (body is Map &&
            body['message'] is String &&
            (body['message'] as String).trim().isNotEmpty) {
          return (body['message'] as String).trim();
        }
      }

      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'Kết nối quá thời gian. Vui lòng thử lại.';

        case DioExceptionType.connectionError:
          return 'Không thể kết nối đến máy chủ.';

        case DioExceptionType.badResponse:
          return 'Máy chủ không thể xử lý yêu cầu.';

        case DioExceptionType.cancel:
          return 'Yêu cầu đã bị hủy.';

        default:
          return 'Đã xảy ra lỗi kết nối.';
      }
    }

    return 'Không thể xử lý yêu cầu. Vui lòng thử lại.';
  }
}
