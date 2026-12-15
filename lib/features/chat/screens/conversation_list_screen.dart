import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/providers/auth_provider.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/chat_models.dart';
import '../providers/chat_provider.dart';
import 'chat_room_screen.dart';

class ConversationListScreen extends StatefulWidget {
  const ConversationListScreen({super.key});

  @override
  State<ConversationListScreen> createState() => _ConversationListScreenState();
}

class _ConversationListScreenState extends State<ConversationListScreen> {
  static const _primaryColor = Color(0xFF17664E);
  static const double _loadMoreThresholdPx = 250;

  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ChatProvider>().loadConversations(reset: true);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.extentAfter > _loadMoreThresholdPx) return;

    final chat = context.read<ChatProvider>();
    if (chat.hasNextConversations &&
        !chat.loadingConversations &&
        !chat.loadingMoreConversations &&
        chat.loadMoreConversationsError == null) {
      chat.loadConversations(reset: false);
    }
  }

  String _initialLetter(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  Widget _avatar(ChatParticipant user) {
    final url = user.avatarUrl;
    if (url != null && url.trim().isNotEmpty) {
      return CircleAvatar(
        backgroundColor: const Color(0xFFE9F2E9),
        backgroundImage: NetworkImage(url),
        onBackgroundImageError: (_, _) {},
      );
    }
    return CircleAvatar(
      backgroundColor: const Color(0xFFE9F2E9),
      foregroundColor: _primaryColor,
      child: Text(
        _initialLetter(user.fullName),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _connectionBanner(ChatProvider chat) {
    if (chat.connectionStatus == ChatConnectionStatus.connected) {
      return const SizedBox.shrink();
    }

    final isConnecting =
        chat.connectionStatus == ChatConnectionStatus.connecting;

    return Container(
      width: double.infinity,
      color: const Color(0xFFFFF8E1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          if (isConnecting)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.wifi_off, size: 16, color: Color(0xFF946200)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isConnecting
                  ? 'Đang kết nối realtime...'
                  : 'Mất kết nối realtime. Kéo xuống để đồng bộ.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF946200)),
            ),
          ),
          if (!isConnecting)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: () => chat.onAppResumed(),
              child: const Text('Kết nối lại'),
            ),
        ],
      ),
    );
  }

  Widget _conversationTile(ChatConversation conv, int? currentUserId) {
    final last = conv.lastMessage;
    final hasUnread = conv.unreadCount > 0;

    String previewText;
    if (last == null || last.preview.trim().isEmpty) {
      previewText = 'Chưa có tin nhắn';
    } else if (currentUserId != null && last.senderId == currentUserId) {
      previewText = 'Bạn: ${last.preview}';
    } else {
      previewText = last.preview;
    }

    final timeText = formatTransactionDate(last?.sentAt ?? conv.updatedAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: hasUnread ? const Color(0xFFEEF6F2) : Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatRoomScreen(
                conversationId: conv.id,
                recipientId: conv.otherUser.id,
                recipientName: conv.otherUser.fullName,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _avatar(conv.otherUser),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conv.otherUser.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: hasUnread
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          timeText,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            previewText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: hasUnread
                                  ? Colors.black87
                                  : const Color(0xFF66756B),
                              fontWeight: hasUnread
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _primaryColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              conv.unreadCount > 99
                                  ? '99+'
                                  : '${conv.unreadCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footer(ChatProvider chat) {
    if (chat.loadingConversations && chat.conversations.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (chat.conversationsError != null && chat.conversations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              chat.conversationsError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => chat.loadConversations(reset: true),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    if (chat.conversations.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Column(
          children: [
            Icon(Icons.chat_bubble_outline, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Chưa có cuộc trò chuyện nào.'),
          ],
        ),
      );
    }

    if (chat.loadingMoreConversations) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (chat.loadMoreConversationsError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Text(
              chat.loadMoreConversationsError!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFFB3261E)),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => chat.loadConversations(reset: false),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    return const SizedBox(height: 24);
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final currentUserId = context.watch<AuthProvider>().user?.id;
    final conversations = chat.conversations;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hộp thư'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: chat.loadingConversations
                ? null
                : () => chat.loadConversations(reset: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _connectionBanner(chat),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => chat.loadConversations(reset: true),
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: conversations.length + 1,
                  itemBuilder: (context, index) {
                    if (index == conversations.length) {
                      return _footer(chat);
                    }
                    return _conversationTile(
                      conversations[index],
                      currentUserId,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
