import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/config/api_config.dart';
import '../../../core/network/api_error.dart';
import '../../../core/utils/uuid_v4.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/chat_models.dart';
import '../services/chat_service.dart';

class _RoomCache {
  List<ChatMessage> messages = [];
  bool hasMoreOlder = false;
  int? nextBeforeId;
  bool loading = false;
  String? error;
  int? lastMarkedReadId;
}

class ChatProvider extends ChangeNotifier with WidgetsBindingObserver {
  final ChatService _service;

  AuthProvider? _auth;
  int? _boundUserId;

  ChatConnectionStatus _connectionStatus = ChatConnectionStatus.disconnected;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSubscription;
  int _connectionEpoch = 0;
  String? _connectedToken;
  int _reconnectAttempt = 0;
  int _consecutivePolicyViolations = 0;
  bool _hasConnectedBefore = false;

  Timer? _reconnectTimer;
  Timer? _inboxRefreshTimer;
  Timer? _markReadTimer;

  final List<ChatConversation> _conversations = [];
  bool _loadingConversations = false;
  bool _loadingMoreConversations = false;
  bool _hasNextConversations = false;
  String? _nextConversationsCursor;
  String? _conversationsError;
  String? _loadMoreConversationsError;

  final Map<int, _RoomCache> _rooms = {};
  int? _activeConversationId;
  bool _disposed = false;

  ChatProvider({ChatService? service}) : _service = service ?? ChatService() {
    WidgetsBinding.instance.addObserver(this);
  }

  ChatConnectionStatus get connectionStatus => _connectionStatus;
  List<ChatConversation> get conversations => List.unmodifiable(_conversations);
  bool get loadingConversations => _loadingConversations;
  bool get loadingMoreConversations => _loadingMoreConversations;
  bool get hasNextConversations => _hasNextConversations;
  String? get conversationsError => _conversationsError;
  String? get loadMoreConversationsError => _loadMoreConversationsError;
  int? get activeConversationId => _activeConversationId;

  int get totalUnreadCount =>
      _conversations.fold(0, (sum, conv) => sum + conv.unreadCount);

  bool get _isChatEligible {
    final auth = _auth;
    final user = auth?.user;
    return auth != null &&
        auth.isAuthenticated &&
        user != null &&
        !user.isAdmin &&
        user.emailVerified;
  }

  void syncAuth(AuthProvider auth) {
    _auth = auth;

    if (!_isChatEligible) {
      if (_boundUserId != null || _channel != null || _conversations.isNotEmpty) {
        _resetAll();
      }
      return;
    }

    final userId = auth.user!.id;
    if (_boundUserId == userId) {
      // Đã đồng bộ cùng tài khoản; không tạo kết nối WebSocket trùng lặp.
      return;
    }

    _resetAll(notify: false);
    _boundUserId = userId;
    loadConversations(reset: true);
    _connectWebSocket();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onAppResumed();
    }
  }

  Future<void> onAppResumed() async {
    if (_disposed || !_isChatEligible) return;

    if (_connectionStatus == ChatConnectionStatus.disconnected) {
      _consecutivePolicyViolations = 0;
      _reconnectAttempt = 0;
      _connectWebSocket();
    }

    await loadConversations(reset: true);
    final activeId = _activeConversationId;
    if (activeId != null) {
      await fetchNewMessages(activeId);
    }
  }

  // =========================
  // QUẢN LÝ KẾT NỐI WEBSOCKET
  // =========================

  Future<void> _connectWebSocket() async {
    if (_disposed || !_isChatEligible) return;
    if (_connectionStatus == ChatConnectionStatus.connecting ||
        _connectionStatus == ChatConnectionStatus.connected) {
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    final epoch = ++_connectionEpoch;
    _connectionStatus = ChatConnectionStatus.connecting;
    _safeNotify();

    String? token;
    try {
      token = await _auth?.validAccessToken();
    } catch (_) {
      token = null;
    }

    if (_disposed || epoch != _connectionEpoch || !_isChatEligible) {
      return;
    }

    if (token == null || token.isEmpty) {
      _connectionStatus = ChatConnectionStatus.disconnected;
      _safeNotify();
      return;
    }

    try {
      final channel = IOWebSocketChannel.connect(
        ApiConfig.wsChatUri,
        headers: {'Authorization': 'Bearer $token'},
        pingInterval: const Duration(seconds: 25),
      );

      await channel.ready;

      if (_disposed || epoch != _connectionEpoch || !_isChatEligible) {
        await channel.sink.close();
        return;
      }

      _channel = channel;
      _connectedToken = token;
      _connectionStatus = ChatConnectionStatus.connected;
      final isReconnect = _hasConnectedBefore;
      _hasConnectedBefore = true;
      _reconnectAttempt = 0;
      _consecutivePolicyViolations = 0;
      _safeNotify();

      _wsSubscription = channel.stream.listen(
        (data) {
          if (epoch != _connectionEpoch || _disposed) return;
          _handleWsMessage(data);
        },
        onError: (_) {
          if (epoch != _connectionEpoch || _disposed) return;
          _handleWsClosed(channel.closeCode);
        },
        onDone: () {
          if (epoch != _connectionEpoch || _disposed) return;
          _handleWsClosed(channel.closeCode);
        },
        cancelOnError: true,
      );

      if (isReconnect) {
        loadConversations(reset: true);
        final activeId = _activeConversationId;
        if (activeId != null) {
          fetchNewMessages(activeId);
        }
      }
    } catch (_) {
      if (_disposed || epoch != _connectionEpoch) return;
      _connectionStatus = ChatConnectionStatus.disconnected;
      _safeNotify();
      _scheduleReconnect();
    }
  }

  void _handleWsClosed(int? closeCode) {
    _wsSubscription?.cancel();
    _wsSubscription = null;
    _channel = null;
    _connectionStatus = ChatConnectionStatus.disconnected;
    _safeNotify();

    if (!_isChatEligible || _disposed) return;

    if (closeCode == 1008) {
      // 1008 (POLICY_VIOLATION): JWT hết hạn, phiên đã thu hồi hoặc vượt trần kết nối.
      // Không reconnect lặp vô hạn; chỉ thử nối lại 1 lần nếu lấy được access token mới.
      _handlePolicyViolationClose();
      return;
    }

    _scheduleReconnect();
  }

  Future<void> _handlePolicyViolationClose() async {
    _consecutivePolicyViolations += 1;
    if (_consecutivePolicyViolations > 2 || !_isChatEligible || _disposed) {
      return;
    }

    try {
      final refreshedToken = await _auth?.validAccessToken();
      if (_disposed || !_isChatEligible) return;
      if (refreshedToken != null &&
          refreshedToken.isNotEmpty &&
          refreshedToken != _connectedToken) {
        _scheduleReconnect(fixedDelay: const Duration(seconds: 2));
      }
    } catch (_) {
      // Phiên không còn hợp lệ; dừng reconnect sạch sẽ.
    }
  }

  void _scheduleReconnect({Duration? fixedDelay}) {
    if (_disposed || !_isChatEligible) return;
    _reconnectTimer?.cancel();

    final Duration delay;
    if (fixedDelay != null) {
      delay = fixedDelay;
    } else {
      const backoffSeconds = [2, 4, 8, 16, 30];
      final index = _reconnectAttempt.clamp(0, backoffSeconds.length - 1);
      delay = Duration(seconds: backoffSeconds[index]);
      _reconnectAttempt += 1;
    }

    _reconnectTimer = Timer(delay, () {
      if (!_disposed && _isChatEligible) {
        _connectWebSocket();
      }
    });
  }

  void _disconnectWebSocket() {
    _connectionEpoch += 1;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _wsSubscription?.cancel();
    _wsSubscription = null;
    final channel = _channel;
    _channel = null;
    _connectedToken = null;
    _connectionStatus = ChatConnectionStatus.disconnected;
    if (channel != null) {
      try {
        channel.sink.close();
      } catch (_) {
        // Bỏ qua lỗi khi đóng socket.
      }
    }
  }

  // =========================
  // XỬ LÝ SỰ KIỆN REALTIME
  // =========================

  void _handleWsMessage(dynamic raw) {
    final event = ChatWsEvent.tryParse(raw);
    if (event == null) return;

    switch (event.type) {
      case 'message.created':
        final convId = event.conversationId;
        if (convId != null && convId == _activeConversationId) {
          fetchNewMessages(convId).then((_) {
            if (!_disposed &&
                _activeConversationId == convId &&
                event.senderId != _boundUserId) {
              scheduleMarkRead(convId);
            }
          });
        }
        _scheduleInboxRefresh();
      case 'conversation.updated':
        _scheduleInboxRefresh();
      case 'message.seen':
        _applyMessageSeenEvent(event);
      default:
        // Bỏ qua mượt mà các loại sự kiện lạ từ server.
        break;
    }
  }

  void _applyMessageSeenEvent(ChatWsEvent event) {
    final convId = event.conversationId;
    final upToId = event.upToMessageId;
    final readerId = event.readerId;
    if (convId == null || upToId == null || readerId == null) return;

    bool changed = false;
    final room = _rooms[convId];
    if (room != null) {
      room.messages = room.messages.map((msg) {
        if (msg.id != null &&
            msg.id! <= upToId &&
            msg.senderId != readerId &&
            !msg.isSeen) {
          changed = true;
          return msg.copyWith(
            status: 'SEEN',
            seenAt: event.seenAt ?? DateTime.now().toUtc().toIso8601String(),
          );
        }
        return msg;
      }).toList();
    }

    if (readerId == _boundUserId) {
      _scheduleInboxRefresh();
    }

    if (changed) {
      _safeNotify();
    }
  }

  void _scheduleInboxRefresh() {
    _inboxRefreshTimer?.cancel();
    _inboxRefreshTimer = Timer(const Duration(milliseconds: 300), () {
      if (!_disposed && _isChatEligible) {
        loadConversations(reset: true, silent: true);
      }
    });
  }

  // =========================
  // HỘP THƯ HỘI THOẠI (F01)
  // =========================

  Future<void> loadConversations({
    required bool reset,
    bool silent = false,
  }) async {
    if (_disposed || !_isChatEligible) return;
    if (!reset &&
        (_loadingConversations ||
            _loadingMoreConversations ||
            !_hasNextConversations)) {
      return;
    }

    if (reset) {
      if (!silent) {
        _loadingConversations = true;
        _conversationsError = null;
        _loadMoreConversationsError = null;
        _safeNotify();
      }
    } else {
      _loadingMoreConversations = true;
      _loadMoreConversationsError = null;
      _safeNotify();
    }

    try {
      final page = await _service.getConversations(
        cursor: reset ? null : _nextConversationsCursor,
      );

      if (_disposed || !_isChatEligible) return;

      if (reset) {
        _conversations
          ..clear()
          ..addAll(page.items);
      } else {
        for (final item in page.items) {
          final existingIndex = _conversations.indexWhere(
            (c) => c.id == item.id,
          );
          if (existingIndex == -1) {
            _conversations.add(item);
          } else {
            _conversations[existingIndex] = item;
          }
        }
      }
      _hasNextConversations = page.hasNext;
      _nextConversationsCursor = page.nextCursor;
      _conversationsError = null;
      _loadMoreConversationsError = null;
    } catch (e) {
      if (_disposed) return;
      if (reset) {
        if (!silent) {
          _conversationsError = ApiError.message(e);
        }
      } else {
        _loadMoreConversationsError = ApiError.message(e);
      }
    } finally {
      if (!_disposed) {
        if (reset) {
          _loadingConversations = false;
        } else {
          _loadingMoreConversations = false;
        }
        _safeNotify();
      }
    }
  }

  ChatConversation? findConversationById(int id) {
    for (final conv in _conversations) {
      if (conv.id == id) return conv;
    }
    return null;
  }

  ChatConversation? findConversationByOtherUserId(int otherUserId) {
    for (final conv in _conversations) {
      if (conv.otherUser.id == otherUserId) return conv;
    }
    return null;
  }

  // =========================
  // PHÒNG CHAT (F02, F03, F04)
  // =========================

  _RoomCache _room(int conversationId) {
    return _rooms.putIfAbsent(conversationId, _RoomCache.new);
  }

  List<ChatMessage> messagesFor(int conversationId) =>
      List.unmodifiable(_rooms[conversationId]?.messages ?? const []);

  bool hasMoreOlderMessages(int conversationId) =>
      _rooms[conversationId]?.hasMoreOlder == true;

  bool isLoadingRoom(int conversationId) =>
      _rooms[conversationId]?.loading == true;

  String? roomError(int conversationId) => _rooms[conversationId]?.error;

  void openRoom(int conversationId) {
    _activeConversationId = conversationId;
  }

  void closeRoom(int conversationId) {
    if (_activeConversationId == conversationId) {
      _activeConversationId = null;
    }
  }

  Future<void> loadRoomMessages(
    int conversationId, {
    bool loadOlder = false,
  }) async {
    if (_disposed || !_isChatEligible) return;
    final room = _room(conversationId);
    if (room.loading) return;
    if (loadOlder && (!room.hasMoreOlder || room.nextBeforeId == null)) return;

    room.loading = true;
    room.error = null;
    _safeNotify();

    try {
      final page = await _service.getMessages(
        conversationId,
        beforeId: loadOlder ? room.nextBeforeId : null,
      );

      if (_disposed || !_isChatEligible) return;

      room.messages = ChatMessage.mergeMessages(room.messages, page.items);
      room.hasMoreOlder = page.hasMore;
      room.nextBeforeId = page.nextBeforeId;
      room.error = null;

      if (!loadOlder) {
        scheduleMarkRead(conversationId);
      }
    } catch (e) {
      if (_disposed) return;
      room.error = ApiError.message(e);
    } finally {
      if (!_disposed) {
        room.loading = false;
        _safeNotify();
      }
    }
  }

  Future<void> fetchNewMessages(int conversationId) async {
    if (_disposed || !_isChatEligible) return;
    final room = _room(conversationId);

    int? latestServerId;
    for (final msg in room.messages) {
      if (msg.id != null &&
          (latestServerId == null || msg.id! > latestServerId)) {
        latestServerId = msg.id;
      }
    }

    try {
      final page = await _service.getMessages(
        conversationId,
        afterId: latestServerId,
      );
      if (_disposed || !_isChatEligible) return;

      if (page.items.isNotEmpty) {
        room.messages = ChatMessage.mergeMessages(room.messages, page.items);
        _safeNotify();
      }
    } catch (_) {
      // Giữ nguyên dữ liệu hiện có khi đồng bộ nền lỗi nhẹ.
    }
  }

  Future<int?> sendMessage({
    int? conversationId,
    int? recipientId,
    String? textContent,
    List<XFile> images = const [],
    int? listingId,
    ChatSharedListing? previewListing,
  }) async {
    final senderId = _boundUserId;
    if (senderId == null) return null;

    final clientMessageId = UuidV4.generate();
    final localPaths = images.map((e) => e.path).toList();

    final optimistic = ChatMessage(
      conversationId: conversationId,
      senderId: senderId,
      clientMessageId: clientMessageId,
      textContent: textContent?.trim().isEmpty == true
          ? null
          : textContent?.trim(),
      localImagePaths: localPaths,
      listing: previewListing,
      pendingListingId: listingId,
      sentAt: DateTime.now().toUtc().toIso8601String(),
      deliveryState: ChatDeliveryState.sending,
    );

    if (conversationId != null) {
      final room = _room(conversationId);
      room.messages = ChatMessage.mergeMessages(room.messages, [optimistic]);
      _safeNotify();
    }

    return _dispatchMessage(
      optimistic: optimistic,
      imagesToUpload: images,
      conversationId: conversationId,
      recipientId: recipientId,
    );
  }

  Future<int?> retryMessage({
    required ChatMessage failedMessage,
    int? conversationId,
    int? recipientId,
  }) async {
    if (failedMessage.deliveryState != ChatDeliveryState.failed) return null;

    final retrying = failedMessage.copyWith(
      deliveryState: ChatDeliveryState.sending,
      errorMessage: null,
    );

    final targetConvId = conversationId ?? failedMessage.conversationId;
    if (targetConvId != null) {
      final room = _room(targetConvId);
      room.messages = ChatMessage.mergeMessages(room.messages, [retrying]);
      _safeNotify();
    }

    final remainingFiles = retrying.pendingImageTokens.isEmpty
        ? retrying.localImagePaths.map(XFile.new).toList()
        : const <XFile>[];

    return _dispatchMessage(
      optimistic: retrying,
      imagesToUpload: remainingFiles,
      conversationId: targetConvId,
      recipientId: targetConvId == null ? recipientId : null,
    );
  }

  Future<int?> _dispatchMessage({
    required ChatMessage optimistic,
    required List<XFile> imagesToUpload,
    int? conversationId,
    int? recipientId,
  }) async {
    List<String> tokens = List<String>.from(optimistic.pendingImageTokens);

    try {
      if (imagesToUpload.isNotEmpty) {
        tokens = [];
        for (final file in imagesToUpload) {
          final token = await _service.uploadChatImage(file);
          tokens.add(token);
        }
      }

      final result = await _service.sendMessage(
        conversationId: conversationId,
        recipientId: conversationId == null ? recipientId : null,
        clientMessageId: optimistic.clientMessageId,
        textContent: optimistic.textContent,
        imageUploadTokens: tokens,
        listingId: optimistic.pendingListingId,
      );

      if (_disposed) return result.conversationId;

      final resolvedConvId = result.conversationId;
      final room = _room(resolvedConvId);
      room.messages = ChatMessage.mergeMessages(room.messages, [
        result.message,
      ]);

      _bumpConversationWithMessage(resolvedConvId, result.message);
      _safeNotify();
      _scheduleInboxRefresh();
      return resolvedConvId;
    } catch (e) {
      if (_disposed) return null;

      final code = ApiError.code(e);
      if (code == 'CONTACT_INFO_NOT_ALLOWED') {
        if (conversationId != null) {
          final room = _room(conversationId);
          room.messages = room.messages
              .where((m) => m.clientMessageId != optimistic.clientMessageId)
              .toList();
          _safeNotify();
        }
        rethrow;
      }

      final errorText = ApiError.message(e);
      if (conversationId != null) {
        final room = _room(conversationId);
        final failed = optimistic.copyWith(
          pendingImageTokens: tokens,
          deliveryState: ChatDeliveryState.failed,
          errorMessage: errorText,
        );
        room.messages = ChatMessage.mergeMessages(room.messages, [failed]);
        _safeNotify();
        return null;
      }

      rethrow;
    }
  }

  void _bumpConversationWithMessage(int conversationId, ChatMessage msg) {
    final index = _conversations.indexWhere((c) => c.id == conversationId);
    if (index == -1 || msg.id == null) return;

    final existing = _conversations.removeAt(index);
    final updated = existing.copyWith(
      lastMessage: ChatLastMessage(
        id: msg.id!,
        senderId: msg.senderId,
        preview: msg.previewText,
        sentAt: msg.sentAt,
        seenAt: msg.seenAt,
      ),
      updatedAt: msg.sentAt ?? existing.updatedAt,
    );
    _conversations.insert(0, updated);
  }

  void scheduleMarkRead(int conversationId) {
    if (_disposed || !_isChatEligible) return;
    _markReadTimer?.cancel();
    _markReadTimer = Timer(const Duration(milliseconds: 350), () {
      _markReadNow(conversationId);
    });
  }

  Future<void> _markReadNow(int conversationId) async {
    if (_disposed || !_isChatEligible) return;
    final room = _rooms[conversationId];
    if (room == null || room.messages.isEmpty) return;

    int? latestId;
    bool hasUnreadFromOther = false;
    for (final msg in room.messages) {
      if (msg.id != null) {
        if (latestId == null || msg.id! > latestId) {
          latestId = msg.id;
        }
        if (msg.senderId != _boundUserId && !msg.isSeen) {
          hasUnreadFromOther = true;
        }
      }
    }

    final conv = findConversationById(conversationId);
    final convHasUnread = (conv?.unreadCount ?? 0) > 0;

    if (latestId == null) return;
    if (!hasUnreadFromOther && !convHasUnread) return;
    if (room.lastMarkedReadId == latestId && !convHasUnread) return;

    room.lastMarkedReadId = latestId;

    try {
      final result = await _service.markAsRead(
        conversationId,
        upToMessageId: latestId,
      );
      if (_disposed) return;

      final convIndex = _conversations.indexWhere(
        (c) => c.id == conversationId,
      );
      if (convIndex != -1) {
        _conversations[convIndex] = _conversations[convIndex].copyWith(
          unreadCount: result.remainingUnreadCount,
        );
      }

      room.messages = room.messages.map((msg) {
        if (msg.id != null &&
            msg.id! <= result.upToMessageId &&
            msg.senderId != _boundUserId &&
            !msg.isSeen) {
          return msg.copyWith(status: 'SEEN', seenAt: result.readAt);
        }
        return msg;
      }).toList();

      _safeNotify();
    } catch (_) {
      // Cho phép thử lại lần sau nếu đánh dấu đã đọc gặp lỗi mạng tạm thời.
      room.lastMarkedReadId = null;
    }
  }

  // =========================
  // DỌN DẸP
  // =========================

  void _resetAll({bool notify = true}) {
    _disconnectWebSocket();
    _inboxRefreshTimer?.cancel();
    _inboxRefreshTimer = null;
    _markReadTimer?.cancel();
    _markReadTimer = null;
    _boundUserId = null;
    _hasConnectedBefore = false;
    _reconnectAttempt = 0;
    _consecutivePolicyViolations = 0;
    _conversations.clear();
    _hasNextConversations = false;
    _nextConversationsCursor = null;
    _conversationsError = null;
    _loadMoreConversationsError = null;
    _loadingConversations = false;
    _loadingMoreConversations = false;
    _rooms.clear();
    _activeConversationId = null;
    if (notify) {
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _resetAll(notify: false);
    super.dispose();
  }
}
