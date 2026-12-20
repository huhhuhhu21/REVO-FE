import '../../../core/network/api_client.dart';
import '../../listing/models/listing_models.dart';
import '../models/user_profile.dart';

class ProfileService {
  final _dio = ApiClient.instance.dio;
  final _publicDio = ApiClient.instance.publicDio;

  // Lấy thông tin cá nhân.
  Future<UserProfile> getMyProfile() async {
    final response = await _dio.get('/users/me');

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }

  // Lấy chỉ số uy tín công khai của người dùng.
  Future<UserReputation?> getUserReputation(int userId) async {
    final response = await _publicDio.get('/users/$userId/public-profile');
    final data = response.data as Map<String, dynamic>;
    final reputation = data['reputation'];

    if (reputation is Map<String, dynamic>) {
      return UserReputation.fromJson(reputation);
    }

    return null;
  }

  // Cập nhật các trường đã thay đổi.
  Future<UserProfile> updateMyProfile(Map<String, dynamic> changes) async {
    final response = await _dio.patch('/users/me', data: changes);

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }
}
