import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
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

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _avatar(ChatParticipant user) {
    final fallback = Center(
      child: Text(
        _initials(user.fullName),
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final url = user.avatarUrl;
    return Container(
      width: 44,
      height: 44,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null && url.trim().isNotEmpty
          ? Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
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
      decoration: const BoxDecoration(
        color: AppColors.warningBg,
        border: Border(
          bottom: BorderSide(color: AppColors.warningBorder, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          if (isConnecting)
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.warningText,
              ),
            )
          else
            const Icon(Icons.wifi_off, size: 15, color: AppColors.warningText),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              isConnecting
                  ? 'Đang kết nối realtime...'
                  : 'Mất kết nối realtime. Kéo xuống để đồng bộ.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.warningText,
              ),
            ),
          ),
          if (!isConnecting)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.warningText,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => chat.onAppResumed(),
              child: const Text(
                'Kết nối lại',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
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

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: hasUnread ? const Color(0xFFF4FAF7) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: hasUnread ? AppColors.successBorder : AppColors.border,
            width: 1,
          ),
        ),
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                                fontSize: 14.5,
                                fontWeight: hasUnread
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            timeText,
                            style: AppTheme.tabularStyle(
                              fontSize: 11,
                              color: hasUnread
                                  ? AppColors.primary
                                  : AppColors.textMuted,
                              fontWeight: hasUnread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              previewText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: hasUnread
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary,
                                fontWeight: hasUnread
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (hasUnread) ...[
                            const SizedBox(width: 8),
                            Container(
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6.5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: AppRadius.pillBorder,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                conv.unreadCount > 99
                                    ? '99+'
                                    : '${conv.unreadCount}',
                                style: AppTheme.tabularStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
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
      ),
    );
  }

  Widget _footer(ChatProvider chat) {
    if (chat.loadingConversations && chat.conversations.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (chat.conversationsError != null && chat.conversations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: RevoSectionCard(
          child: Column(
            children: [
              const Icon(
                Icons.error_outline,
                size: 34,
                color: AppColors.dangerText,
              ),
              const SizedBox(height: 8),
              Text(
                chat.conversationsError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.dangerText,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => chat.loadConversations(reset: true),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    if (chat.conversations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: RevoSectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
          child: const Column(
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 46,
                color: AppColors.textMuted,
              ),
              SizedBox(height: 12),
              Text(
                'Chưa có cuộc trò chuyện nào.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (chat.loadingMoreConversations) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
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
              style: const TextStyle(fontSize: 12.5, color: AppColors.dangerText),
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

    return const SizedBox(height: 20);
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
