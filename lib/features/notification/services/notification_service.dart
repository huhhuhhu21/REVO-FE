import '../../../core/network/api_client.dart';
import '../models/notification_models.dart';

class NotificationService {
  final _dio = ApiClient.instance.dio;

  Future<NotificationPage> getNotifications({
    int page = 0,
    int size = 20,
    bool unreadOnly = false,
  }) async {
    final response = await _dio.get(
      '/notifications',
      queryParameters: {
        'page': page,
        'size': size,
        'unreadOnly': unreadOnly.toString(),
      },
    );

    return NotificationPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<String?> markAsRead(int id) async {
    final response = await _dio.patch('/notifications/$id/read');
    final data = response.data as Map<String, dynamic>;
    return data['readAt'] as String?;
  }

  Future<int> getUnreadCount() async {
    final response = await _dio.get('/notifications/unread-count');
    final data = response.data as Map<String, dynamic>;
    return (data['unreadCount'] as num?)?.toInt() ?? 0;
  }
}
