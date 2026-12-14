import 'dart:convert';

enum ChatDeliveryState { sending, sent, failed }

enum ChatConnectionStatus { disconnected, connecting, connected }

class ChatParticipant {
  final int id;
  final String fullName;
  final String? avatarUrl;
  final bool canMessage;

  const ChatParticipant({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    this.canMessage = true,
  });

  factory ChatParticipant.fromJson(Map<String, dynamic> json) {
    return ChatParticipant(
      id: (json['id'] as num).toInt(),
      fullName: json['fullName'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      canMessage: json['canMessage'] != false,
    );
  }
}

class ChatLastMessage {
  final int id;
  final int senderId;
  final String preview;
  final String? sentAt;
  final String? seenAt;

  const ChatLastMessage({
    required this.id,
    required this.senderId,
    required this.preview,
    this.sentAt,
    this.seenAt,
  });

  factory ChatLastMessage.fromJson(Map<String, dynamic> json) {
    return ChatLastMessage(
      id: (json['id'] as num).toInt(),
      senderId: (json['senderId'] as num).toInt(),
      preview: json['preview'] as String? ?? '',
      sentAt: json['sentAt'] as String?,
      seenAt: json['seenAt'] as String?,
    );
  }
}

class ChatConversation {
  final int id;
  final ChatParticipant otherUser;
  final ChatLastMessage? lastMessage;
  final int unreadCount;
  final String? createdAt;
  final String? updatedAt;

  const ChatConversation({
    required this.id,
    required this.otherUser,
    this.lastMessage,
    required this.unreadCount,
    this.createdAt,
    this.updatedAt,
  });

  ChatConversation copyWith({
    ChatParticipant? otherUser,
    ChatLastMessage? lastMessage,
    int? unreadCount,
    String? updatedAt,
  }) {
    return ChatConversation(
      id: id,
      otherUser: otherUser ?? this.otherUser,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    return ChatConversation(
      id: (json['id'] as num).toInt(),
      otherUser: ChatParticipant.fromJson(
        json['otherUser'] as Map<String, dynamic>,
      ),
      lastMessage: json['lastMessage'] is Map<String, dynamic>
          ? ChatLastMessage.fromJson(
              json['lastMessage'] as Map<String, dynamic>,
            )
          : null,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

class ChatConversationPage {
  final List<ChatConversation> items;
  final bool hasNext;
  final String? nextCursor;

  const ChatConversationPage({
    required this.items,
    required this.hasNext,
    this.nextCursor,
  });

  factory ChatConversationPage.fromJson(Map<String, dynamic> json) {
    return ChatConversationPage(
      items: (json['items'] as List? ?? [])
          .map(
            (item) => ChatConversation.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      hasNext: json['hasNext'] == true,
      nextCursor: json['nextCursor'] as String?,
    );
  }
}

class ChatSharedListing {
  final int id;
  final String? currentTitle;
  final String? status;
  final bool isAccessible;
  final String? thumbnailUrl;

  const ChatSharedListing({
    required this.id,
    this.currentTitle,
    this.status,
    required this.isAccessible,
    this.thumbnailUrl,
  });

  String get displayTitle => currentTitle?.trim().isNotEmpty == true
      ? currentTitle!
      : 'Sản phẩm không còn khả dụng';

  factory ChatSharedListing.fromJson(Map<String, dynamic> json) {
    return ChatSharedListing(
      id: (json['id'] as num).toInt(),
      currentTitle: json['currentTitle'] as String?,
      status: json['status'] as String?,
      isAccessible: json['isAccessible'] == true,
      thumbnailUrl: json['thumbnailUrl'] as String?,
    );
  }
}

class ChatMessage {
  final int? id;
  final int? conversationId;
  final int senderId;
  final String clientMessageId;
  final String? textContent;
  final List<String> imageUrls;
  final List<String> localImagePaths;
  final List<String> pendingImageTokens;
  final ChatSharedListing? listing;
  final int? pendingListingId;
  final String? sentAt;
  final String? seenAt;
  final String status;
  final ChatDeliveryState deliveryState;
  final String? errorMessage;

  const ChatMessage({
    this.id,
    this.conversationId,
    required this.senderId,
    required this.clientMessageId,
    this.textContent,
    this.imageUrls = const [],
    this.localImagePaths = const [],
    this.pendingImageTokens = const [],
    this.listing,
    this.pendingListingId,
    this.sentAt,
    this.seenAt,
    this.status = 'SENT',
    this.deliveryState = ChatDeliveryState.sent,
    this.errorMessage,
  });

  bool get isSeen => status == 'SEEN' || (seenAt != null && seenAt!.isNotEmpty);

  String get previewText {
    final text = textContent?.trim() ?? '';
    if (text.isNotEmpty) return text;
    if (imageUrls.isNotEmpty || localImagePaths.isNotEmpty) return '[Hình ảnh]';
    if (listing != null || pendingListingId != null) return '[Sản phẩm]';
    return '';
  }

  ChatMessage copyWith({
    int? id,
    int? conversationId,
    List<String>? imageUrls,
    List<String>? pendingImageTokens,
    ChatSharedListing? listing,
    String? sentAt,
    String? seenAt,
    String? status,
    ChatDeliveryState? deliveryState,
    String? errorMessage,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId,
      clientMessageId: clientMessageId,
      textContent: textContent,
      imageUrls: imageUrls ?? this.imageUrls,
      localImagePaths: localImagePaths,
      pendingImageTokens: pendingImageTokens ?? this.pendingImageTokens,
      listing: listing ?? this.listing,
      pendingListingId: pendingListingId,
      sentAt: sentAt ?? this.sentAt,
      seenAt: seenAt ?? this.seenAt,
      status: status ?? this.status,
      deliveryState: deliveryState ?? this.deliveryState,
      errorMessage: errorMessage,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: (json['id'] as num?)?.toInt(),
      conversationId: (json['conversationId'] as num?)?.toInt(),
      senderId: (json['senderId'] as num).toInt(),
      clientMessageId: json['clientMessageId'] as String? ?? '',
      textContent: json['textContent'] as String?,
      imageUrls: List<String>.from(json['imageUrls'] as List? ?? []),
      listing: json['listing'] is Map<String, dynamic>
          ? ChatSharedListing.fromJson(json['listing'] as Map<String, dynamic>)
          : null,
      sentAt: json['sentAt'] as String?,
      seenAt: json['seenAt'] as String?,
      status: json['status'] as String? ?? 'SENT',
      deliveryState: ChatDeliveryState.sent,
    );
  }

  /// Hợp nhất danh sách tin nhắn, khử trùng theo cả `id` và `clientMessageId`.
  /// Tin nhắn đã có `id` từ server ưu tiên thay thế bản ghi cục bộ cùng `clientMessageId`.
  static List<ChatMessage> mergeMessages(
    List<ChatMessage> existing,
    List<ChatMessage> incoming,
  ) {
    final result = List<ChatMessage>.from(existing);

    for (final msg in incoming) {
      int matchIndex = -1;

      if (msg.id != null) {
        matchIndex = result.indexWhere((e) => e.id != null && e.id == msg.id);
      }

      if (matchIndex == -1 && msg.clientMessageId.isNotEmpty) {
        matchIndex = result.indexWhere(
          (e) =>
              e.clientMessageId.isNotEmpty &&
              e.clientMessageId == msg.clientMessageId,
        );
      }

      if (matchIndex == -1) {
        result.add(msg);
      } else {
        final current = result[matchIndex];
        // Giữ bản ghi server (có id) nếu incoming chưa có id
        if (current.id != null && msg.id == null) {
          continue;
        }
        result[matchIndex] = msg;
      }
    }

    result.sort((a, b) {
      if (a.id != null && b.id != null) {
        return a.id!.compareTo(b.id!);
      }
      if (a.id != null && b.id == null) return -1;
      if (a.id == null && b.id != null) return 1;
      final aTime = DateTime.tryParse(a.sentAt ?? '') ?? DateTime(1970);
      final bTime = DateTime.tryParse(b.sentAt ?? '') ?? DateTime(1970);
      return aTime.compareTo(bTime);
    });

    return result;
  }
}

class ChatMessagePage {
  final List<ChatMessage> items;
  final bool hasMore;
  final int? nextBeforeId;
  final int? nextAfterId;
  final int? lastId;

  const ChatMessagePage({
    required this.items,
    required this.hasMore,
    this.nextBeforeId,
    this.nextAfterId,
    this.lastId,
  });

  factory ChatMessagePage.fromJson(Map<String, dynamic> json) {
    return ChatMessagePage(
      items: (json['items'] as List? ?? [])
          .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: json['hasMore'] == true,
      nextBeforeId: (json['nextBeforeId'] as num?)?.toInt(),
      nextAfterId: (json['nextAfterId'] as num?)?.toInt(),
      lastId: (json['lastId'] as num?)?.toInt(),
    );
  }
}

class SendMessageResult {
  final int conversationId;
  final ChatMessage message;

  const SendMessageResult({
    required this.conversationId,
    required this.message,
  });

  factory SendMessageResult.fromJson(Map<String, dynamic> json) {
    return SendMessageResult(
      conversationId: (json['conversationId'] as num).toInt(),
      message: ChatMessage.fromJson(json['message'] as Map<String, dynamic>),
    );
  }
}

class MarkReadResult {
  final int conversationId;
  final int upToMessageId;
  final int newlyMarkedCount;
  final int remainingUnreadCount;
  final String? readAt;

  const MarkReadResult({
    required this.conversationId,
    required this.upToMessageId,
    required this.newlyMarkedCount,
    required this.remainingUnreadCount,
    this.readAt,
  });

  factory MarkReadResult.fromJson(Map<String, dynamic> json) {
    return MarkReadResult(
      conversationId: (json['conversationId'] as num).toInt(),
      upToMessageId: (json['upToMessageId'] as num).toInt(),
      newlyMarkedCount: (json['newlyMarkedCount'] as num?)?.toInt() ?? 0,
      remainingUnreadCount:
          (json['remainingUnreadCount'] as num?)?.toInt() ?? 0,
      readAt: json['readAt'] as String?,
    );
  }
}

class ChatWsEvent {
  final String type;
  final int? conversationId;
  final int? messageId;
  final int? senderId;
  final String? sentAt;
  final int? upToMessageId;
  final int? readerId;
  final String? seenAt;

  const ChatWsEvent({
    required this.type,
    this.conversationId,
    this.messageId,
    this.senderId,
    this.sentAt,
    this.upToMessageId,
    this.readerId,
    this.seenAt,
  });

  static ChatWsEvent? tryParse(dynamic raw) {
    try {
      final dynamic decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! Map) return null;

      final type = decoded['type'];
      if (type is! String || type.trim().isEmpty) return null;

      return ChatWsEvent(
        type: type.trim(),
        conversationId: (decoded['conversationId'] as num?)?.toInt(),
        messageId: (decoded['messageId'] as num?)?.toInt(),
        senderId: (decoded['senderId'] as num?)?.toInt(),
        sentAt: decoded['sentAt'] as String?,
        upToMessageId: (decoded['upToMessageId'] as num?)?.toInt(),
        readerId: (decoded['readerId'] as num?)?.toInt(),
        seenAt: decoded['seenAt'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}
