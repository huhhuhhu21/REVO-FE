import '../../../core/network/api_client.dart';
import '../../listing/models/listing_models.dart';
import '../models/user_profile.dart';
import '../models/user_statistics.dart';

class ProfileService {
  final _dio = ApiClient.instance.dio;
  final _publicDio = ApiClient.instance.publicDio;

  // A10: Lấy thông tin cá nhân.
  Future<UserProfile> getMyProfile() async {
    final response = await _dio.get('/users/me');

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  // A14: Lấy chỉ số uy tín công khai của người dùng.
  Future<UserReputation?> getUserReputation(int userId) async {
    final response = await _publicDio.get('/users/$userId/public-profile');
    final data = response.data as Map<String, dynamic>;
    final reputation = data['reputation'];

    if (reputation is Map<String, dynamic>) {
      return UserReputation.fromJson(reputation);
    }

    return null;
  }

  // A11: Cập nhật các trường đã thay đổi (KHÔNG gửi 'phone' — backend loại khỏi whitelist).
  Future<UserProfile> updateMyProfile(Map<String, dynamic> changes) async {
    final sanitized = Map<String, dynamic>.from(changes)..remove('phone');
    final response = await _dio.patch('/users/me', data: sanitized);

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  // A12: Gửi mã OTP 6 chữ số xác minh số điện thoại (Mailpit SMS giả lập).
  Future<PhoneOtpChallenge> sendPhoneOtp(String phone) async {
    final response = await _dio.post(
      '/users/me/phone/send-otp',
      data: {'phone': phone.trim()},
    );

    return PhoneOtpChallenge.fromJson(response.data as Map<String, dynamic>);
  }

  // A13: Xác minh mã OTP 6 chữ số cho số điện thoại.
  Future<UserProfile> verifyPhoneOtp({
    required String phone,
    required String otp,
  }) async {
    final response = await _dio.post(
      '/users/me/phone/verify-otp',
      data: {'phone': phone.trim(), 'otp': otp.trim()},
    );

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  // U01: Thống kê cá nhân người dùng theo kỳ (ALL | 7D | 30D | THIS_MONTH).
  Future<UserStatistics> getMyStatistics({String period = 'ALL'}) async {
    final response = await _dio.get(
      '/users/me/statistics',
      queryParameters: {'period': period},
    );

    return UserStatistics.fromJson(response.data as Map<String, dynamic>);
  }
}
