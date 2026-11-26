import '../../../core/network/api_client.dart';
import '../models/auth_session.dart';
import '../models/registration_verification.dart';

class AuthService {
  final _publicDio = ApiClient.instance.publicDio;
  final _dio = ApiClient.instance.dio;

  // Đăng nhập
  Future<AuthSession> login({
    required String login,
    required String password,
  }) async {
    final response = await _publicDio.post(
      '/auth/login',
      data: {'login': login.trim(), 'password': password},
    );

    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  }

  // Làm mới phiên
  Future<AuthSession> refresh(String refreshToken) async {
    final response = await _publicDio.post(
      '/auth/refresh',
      data: {'refreshToken': refreshToken},
    );

    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  }

  // Đăng xuất
  Future<void> logout() async {
    await _dio.post('/auth/logout');
  }

  // Đăng ký bằng email
  Future<RegistrationVerification> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final response = await _publicDio.post(
      '/auth/register',
      data: {
        'fullName': fullName.trim(),
        'contactType': 'EMAIL',
        'contact': email.trim(),
        'password': password,
      },
    );

    final data = response.data as Map<String, dynamic>;

    return RegistrationVerification.fromApi(
      data['userId'] as int,
      data['verification'] as Map<String, dynamic>,
    );
  }

  // Xác minh đăng ký
  Future<void> verifyRegistration({
    required int userId,
    required String otp,
  }) async {
    final response = await _publicDio.post(
      '/auth/register/verify',
      data: {'userId': userId, 'otp': otp},
    );

    final data = response.data as Map<String, dynamic>;

    if (data['verified'] != true) {
      throw StateError('Verification failed');
    }
  }

  // Gửi lại OTP đăng ký
  Future<RegistrationVerification> resendRegistration(int userId) async {
    final response = await _publicDio.post(
      '/auth/register/resend',
      data: {'userId': userId},
    );

    final data = response.data as Map<String, dynamic>;

    return RegistrationVerification.fromApi(
      userId,
      data['verification'] as Map<String, dynamic>,
    );
  }

  // Quên mật khẩu
  Future<String> forgotPassword(String email) async {
    final response = await _publicDio.post(
      '/auth/password/forgot',
      data: {'login': email.trim()},
    );

    final data = response.data as Map<String, dynamic>;

    return data['message'] as String;
  }

  // Đặt lại mật khẩu bằng OTP
  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    await _publicDio.post(
      '/auth/password/reset',
      data: {'login': email.trim(), 'otp': otp, 'newPassword': newPassword},
    );
  }

  // Đổi mật khẩu khi đã đăng nhập
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.patch(
      '/users/me/password',
      data: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
  }
}
