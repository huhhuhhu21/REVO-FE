import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/chat_provider.dart';
import '../screens/conversation_list_screen.dart';

class ChatInboxButton extends StatelessWidget {
  const ChatInboxButton({super.key});

  @override
  Widget build(BuildContext context) {
    final unreadCount = context.watch<ChatProvider>().totalUnreadCount;
    final badgeText = unreadCount > 99 ? '99+' : '$unreadCount';

    return IconButton(
      tooltip: 'Tin nhắn',
      onPressed: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ConversationListScreen()),
        );
      },
      icon: Badge(
        isLabelVisible: unreadCount > 0,
        label: Text(badgeText),
        child: const Icon(Icons.chat_bubble_outline),
      ),
    );
  }
}
