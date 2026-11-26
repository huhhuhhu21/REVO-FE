import 'package:dio/dio.dart';

import '../config/api_config.dart';

class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  static BaseOptions _options() {
    return BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: ApiConfig.connectTimeout,
      receiveTimeout: ApiConfig.receiveTimeout,
      followRedirects: false,
      headers: {'Accept': 'application/json'},
    );
  }

  // API thông thường, có hỗ trợ Access Token.
  final Dio dio = Dio(_options());

  // API công khai và refresh token.
  final Dio publicDio = Dio(_options());

  void configureAuth({
    required Future<String?> Function() getAccessToken,
    required Future<void> Function(String token) onUnauthorized,
  }) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            // Không gửi token tới máy chủ khác.
            if (options.uri.origin != Uri.parse(ApiConfig.baseUrl).origin) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  error: 'Invalid API origin',
                ),
              );
              return;
            }

            final token = await getAccessToken();

            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }

            handler.next(options);
          } on DioException catch (e) {
            handler.reject(e);
          } catch (e) {
            handler.reject(DioException(requestOptions: options, error: e));
          }
        },

        onError: (error, handler) async {
          final authorization = error.requestOptions.headers['Authorization'];

          if (error.response?.statusCode == 401 &&
              authorization is String &&
              authorization.startsWith('Bearer ')) {
            await onUnauthorized(authorization.substring(7));
          }

          handler.next(error);
        },
      ),
    );
  }
}
