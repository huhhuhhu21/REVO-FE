import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../models/chat_models.dart';

class ChatService {
  static const int maxTextLength = 2000;
  static const int maxImagesPerMessage = 5;
  static const int maxImageBytes = 3 * 1024 * 1024;

  final _dio = ApiClient.instance.dio;

  Future<ChatConversationPage> getConversations({
    String? cursor,
    int limit = 20,
  }) async {
    final response = await _dio.get(
      '/conversations',
      queryParameters: {'limit': limit, 'cursor': ?cursor},
    );

    return ChatConversationPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ChatMessagePage> getMessages(
    int conversationId, {
    int? beforeId,
    int? afterId,
    int limit = 30,
  }) async {
    if (beforeId != null && afterId != null) {
      throw ArgumentError('Không được truyền đồng thời beforeId và afterId.');
    }

    final response = await _dio.get(
      '/conversations/$conversationId/messages',
      queryParameters: {
        'limit': limit,
        'beforeId': ?beforeId,
        'afterId': ?afterId,
      },
    );

    return ChatMessagePage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<String> uploadChatImage(XFile image) async {
    final size = await image.length();
    if (size <= 0 || size > maxImageBytes) {
      throw ArgumentError('Ảnh không hợp lệ hoặc vượt quá 3 MB.');
    }

    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(image.path, filename: image.name),
    });

    final response = await _dio.post(
      '/media/images',
      queryParameters: {'purpose': 'CHAT_MESSAGE'},
      data: formData,
    );

    final data = response.data as Map<String, dynamic>;
    return data['uploadToken'] as String;
  }

  Future<SendMessageResult> sendMessage({
    int? recipientId,
    int? conversationId,
    required String clientMessageId,
    String? textContent,
    List<String> imageUploadTokens = const [],
    int? listingId,
  }) async {
    final hasRecipient = recipientId != null;
    final hasConversation = conversationId != null;
    if (hasRecipient == hasConversation) {
      throw ArgumentError(
        'Phải cung cấp chính xác một trong hai trường recipientId hoặc conversationId.',
      );
    }

    final trimmed = textContent?.trim();

    final response = await _dio.post(
      '/messages',
      data: {
        'recipientId': recipientId,
        'conversationId': conversationId,
        'clientMessageId': clientMessageId,
        'textContent': (trimmed == null || trimmed.isEmpty) ? null : trimmed,
        'imageUploadTokens': imageUploadTokens,
        'listingId': listingId,
      },
    );

    return SendMessageResult.fromJson(response.data as Map<String, dynamic>);
  }

  Future<MarkReadResult> markAsRead(
    int conversationId, {
    required int upToMessageId,
  }) async {
    final response = await _dio.post(
      '/conversations/$conversationId/read',
      data: {'upToMessageId': upToMessageId},
    );

    return MarkReadResult.fromJson(response.data as Map<String, dynamic>);
  }
}
