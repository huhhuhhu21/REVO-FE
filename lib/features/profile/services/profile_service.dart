import '../../../core/network/api_client.dart';
import '../models/user_profile.dart';

class ProfileService {
  final _dio = ApiClient.instance.dio;

  // Lấy thông tin cá nhân.
  Future<UserProfile> getMyProfile() async {
    final response = await _dio.get('/users/me');

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  // Cập nhật các trường đã thay đổi.
  Future<UserProfile> updateMyProfile(Map<String, dynamic> changes) async {
    final response = await _dio.patch('/users/me', data: changes);

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }
}
