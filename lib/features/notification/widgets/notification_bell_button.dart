import 'package:flutter/material.dart';

import '../screens/notification_list_screen.dart';
import '../services/notification_service.dart';

class NotificationBellButton extends StatefulWidget {
  final VoidCallback? onReturned;

  const NotificationBellButton({super.key, this.onReturned});

  @override
  State<NotificationBellButton> createState() => NotificationBellButtonState();
}

class NotificationBellButtonState extends State<NotificationBellButton> {
  final _service = NotificationService();
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final count = await _service.getUnreadCount();
      if (!mounted) return;
      setState(() {
        _unreadCount = count < 0 ? 0 : count;
      });
    } catch (_) {
      // Giữ nguyên trạng thái badge hiện tại nếu tải lỗi nhẹ.
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NotificationListScreen()));

    if (mounted) {
      await reload();
      widget.onReturned?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final badgeText = _unreadCount > 99 ? '99+' : '$_unreadCount';

    return IconButton(
      tooltip: 'Thông báo',
      onPressed: _openNotifications,
      icon: Badge(
        isLabelVisible: _unreadCount > 0,
        label: Text(badgeText),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
