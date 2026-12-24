import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/screens/listing_detail_screen.dart';
import '../../listing/widgets/listing_card.dart';
import '../../transaction/models/transaction_models.dart';
import '../models/chat_models.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';

class ChatRoomScreen extends StatefulWidget {
  final int? conversationId;
  final int? recipientId;
  final String? recipientName;
  final Listing? initialListing;

  const ChatRoomScreen({
    super.key,
    this.conversationId,
    this.recipientId,
    this.recipientName,
    this.initialListing,
  });

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _scrollController = ScrollController();
  final _textController = TextEditingController();
  final _picker = ImagePicker();

  int? _conversationId;
  Listing? _attachedListing;
  final List<XFile> _pickedImages = [];
  bool _sending = false;
  String? _contactBlockedError;
  late final ChatProvider _chatProvider;

  @override
  void initState() {
    super.initState();
    _chatProvider = context.read<ChatProvider>();
    _conversationId = widget.conversationId;

    if (_conversationId == null && widget.recipientId != null) {
      final existing = _chatProvider.findConversationByOtherUserId(
        widget.recipientId!,
      );
      if (existing != null) {
        _conversationId = existing.id;
      }
    }

    final initialListing = widget.initialListing;
    if (initialListing != null &&
        !initialListing.isAdminHidden &&
        (initialListing.status == 'AVAILABLE' ||
            initialListing.status == 'SOLD')) {
      _attachedListing = initialListing;
    }

    _scrollController.addListener(_onScroll);

    if (_conversationId != null) {
      _chatProvider.openRoom(_conversationId!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _conversationId != null) {
          _chatProvider.loadRoomMessages(_conversationId!);
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _textController.dispose();
    if (_conversationId != null) {
      _chatProvider.closeRoom(_conversationId!);
    }
    super.dispose();
  }

  void _onScroll() {
    final convId = _conversationId;
    if (convId == null || !_scrollController.hasClients) return;

    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 160 &&
        _chatProvider.hasMoreOlderMessages(convId) &&
        !_chatProvider.isLoadingRoom(convId)) {
      _chatProvider.loadRoomMessages(convId, loadOlder: true);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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

  Future<void> _pickImages() async {
    if (_sending || _pickedImages.length >= ChatService.maxImagesPerMessage) {
      return;
    }

    try {
      final selected = await _picker.pickMultiImage();
      if (!mounted) return;

      for (final file in selected) {
        if (_pickedImages.length >= ChatService.maxImagesPerMessage) {
          _notify(
            'Mỗi tin nhắn chỉ đính kèm tối đa ${ChatService.maxImagesPerMessage} ảnh.',
          );
          break;
        }
        final size = await file.length();
        if (!mounted) return;
        if (size <= 0 || size > ChatService.maxImageBytes) {
          _notify('Ảnh ${file.name} không hợp lệ hoặc vượt quá 3 MB.');
          continue;
        }
        setState(() {
          _pickedImages.add(file);
        });
      }
    } catch (_) {
      if (mounted) {
        _notify('Không thể chọn ảnh.');
      }
    }
  }

  Future<void> _send() async {
    if (_sending) return;

    final text = _textController.text.trim();
    if (text.length > ChatService.maxTextLength) {
      _notify(
        'Nội dung tin nhắn không vượt quá ${ChatService.maxTextLength} ký tự.',
      );
      return;
    }

    if (text.isEmpty && _pickedImages.isEmpty && _attachedListing == null) {
      return;
    }

    final imagesToSend = List<XFile>.from(_pickedImages);
    final listingToSend = _attachedListing;

    setState(() {
      _sending = true;
      _contactBlockedError = null;
      _textController.clear();
      _pickedImages.clear();
      _attachedListing = null;
    });

    final previewListing = listingToSend == null
        ? null
        : ChatSharedListing(
            id: listingToSend.id,
            currentTitle: listingToSend.title,
            status: listingToSend.status,
            isAccessible: true,
            thumbnailUrl: listingToSend.coverUrl,
          );

    try {
      final resolvedConvId = await _chatProvider.sendMessage(
        conversationId: _conversationId,
        recipientId: _conversationId == null ? widget.recipientId : null,
        textContent: text,
        images: imagesToSend,
        listingId: listingToSend?.id,
        previewListing: previewListing,
      );

      if (!mounted) return;

      if (_conversationId == null && resolvedConvId != null) {
        setState(() {
          _conversationId = resolvedConvId;
        });
        _chatProvider.openRoom(resolvedConvId);
        await _chatProvider.loadRoomMessages(resolvedConvId);
      }
    } catch (e) {
      if (!mounted) return;
      final isContactBlocked = ApiError.code(e) == 'CONTACT_INFO_NOT_ALLOWED';
      if (isContactBlocked) {
        setState(() {
          _contactBlockedError = ApiError.message(e);
          _textController.text = text;
          _textController.selection = TextSelection.collapsed(
            offset: text.length,
          );
          _pickedImages
            ..clear()
            ..addAll(imagesToSend);
          _attachedListing = listingToSend;
        });
      } else {
        _notify(ApiError.message(e));
        // Khôi phục nội dung nếu gửi tin nhắn đầu tiên (chưa có conversationId) bị lỗi.
        if (_conversationId == null) {
          setState(() {
            _textController.text = text;
            _pickedImages.addAll(imagesToSend);
            _attachedListing = listingToSend;
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  Future<void> _retry(ChatMessage message) async {
    if (_sending) return;
    setState(() {
      _sending = true;
    });
    try {
      await _chatProvider.retryMessage(
        failedMessage: message,
        conversationId: _conversationId,
        recipientId: widget.recipientId,
      );
    } catch (e) {
      if (mounted) {
        _notify(ApiError.message(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  void _viewImage(String url) {
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) {
        return Dialog(
          child: SizedBox(
            height: 420,
            width: double.infinity,
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close),
                  ),
                ),
                Expanded(
                  child: InteractiveViewer(
                    child: ListingPhoto(url: url, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sharedListingCard(ChatSharedListing listing, bool isMine) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: isMine
            ? Colors.white.withValues(alpha: 0.14)
            : AppColors.surfaceAlt,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(
            color: isMine
                ? Colors.white.withValues(alpha: 0.22)
                : AppColors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: !listing.isAccessible
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ListingDetailScreen(listingId: listing.id),
                    ),
                  );
                },
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: ListingPhoto(url: listing.thumbnailUrl),
                  ),
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          height: 1.3,
                          color: isMine ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        listing.isAccessible
                            ? 'Xem sản phẩm ›'
                            : 'Sản phẩm không còn khả dụng',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isMine
                              ? AppColors.logoAccent
                              : listing.isAccessible
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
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

  Widget _messageBubble(ChatMessage msg, int? currentUserId) {
    final isMine = currentUserId != null && msg.senderId == currentUserId;
    final bubbleColor = isMine ? AppColors.primary : AppColors.surface;
    final textColor = isMine ? Colors.white : AppColors.textPrimary;

    final hasRemoteImages = msg.imageUrls.isNotEmpty;
    final hasLocalImages = !hasRemoteImages && msg.localImagePaths.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.80,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isMine ? 16 : 4),
                  bottomRight: Radius.circular(isMine ? 4 : 16),
                ),
                border: isMine
                    ? null
                    : Border.all(color: AppColors.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (msg.listing != null)
                    _sharedListingCard(msg.listing!, isMine),
                  if (hasRemoteImages) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final url in msg.imageUrls)
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _viewImage(url),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 108,
                                height: 108,
                                child: ListingPhoto(url: url),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (msg.textContent != null && msg.textContent!.isNotEmpty)
                      const SizedBox(height: 8),
                  ] else if (hasLocalImages) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final path in msg.localImagePaths)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 108,
                              height: 108,
                              child: Image.file(
                                File(path),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (msg.textContent != null && msg.textContent!.isNotEmpty)
                      const SizedBox(height: 8),
                  ],
                  if (msg.textContent != null && msg.textContent!.isNotEmpty)
                    Text(
                      msg.textContent!,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                  if (msg.deliveryState == ChatDeliveryState.failed) ...[
                    const SizedBox(height: 6),
                    if (msg.errorMessage != null)
                      Text(
                        msg.errorMessage!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFFFFD8D6),
                        ),
                      ),
                    const SizedBox(height: 2),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _sending ? null : () => _retry(msg),
                      icon: const Icon(Icons.refresh, size: 15),
                      label: const Text(
                        'Thử lại',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatTransactionDate(msg.sentAt),
                  style: AppTheme.tabularStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                if (isMine) ...[
                  const SizedBox(width: 4),
                  if (msg.deliveryState == ChatDeliveryState.sending)
                    const Text(
                      '· Đang gửi...',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    )
                  else if (msg.deliveryState == ChatDeliveryState.failed)
                    const Text(
                      '· Gửi thất bại',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.dangerText,
                      ),
                    )
                  else
                    Text(
                      msg.isSeen ? '· Đã xem' : '· Đã gửi',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: msg.isSeen
                            ? AppColors.primary
                            : AppColors.textMuted,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _composer(ChatConversation? conversation, bool isRestrictedUser) {
    if (isRestrictedUser) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: const BoxDecoration(
          color: AppColors.warningBg,
          border: Border(
            top: BorderSide(color: AppColors.warningBorder, width: 1),
          ),
        ),
        child: const Row(
          children: [
            Icon(Icons.lock_outline, size: 19, color: AppColors.warningText),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'Tài khoản đang bị hạn chế nên không thể gửi tin nhắn mới. Bạn vẫn có thể xem lịch sử hội thoại.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.warningText,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (conversation != null && !conversation.otherUser.canMessage) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: const BoxDecoration(
          color: AppColors.neutralBg,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: const Row(
          children: [
            Icon(Icons.block, size: 18, color: AppColors.neutralText),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'Hiện không thể gửi tin nhắn mới trong hội thoại này.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.neutralText,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_contactBlockedError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.dangerBg,
                borderRadius: AppRadius.innerBorder,
                border: Border.all(color: AppColors.dangerBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 17,
                    color: AppColors.dangerText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _contactBlockedError!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.dangerText,
                        height: 1.35,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _contactBlockedError = null),
                    child: const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: AppColors.dangerText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_attachedListing != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: AppRadius.innerBorder,
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: ListingPhoto(url: _attachedListing!.coverUrl),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _attachedListing!.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatPrice(_attachedListing!.listedPrice),
                          style: AppTheme.tabularStyle(
                            fontSize: 12.5,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bỏ đính kèm sản phẩm',
                    onPressed: _sending
                        ? null
                        : () {
                            setState(() {
                              _attachedListing = null;
                            });
                          },
                    icon: const Icon(Icons.close, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
          if (_pickedImages.isNotEmpty)
            Container(
              height: 70,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _pickedImages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  return SizedBox(
                    width: 70,
                    height: 70,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(_pickedImages[index].path),
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          right: 3,
                          top: 3,
                          child: InkWell(
                            onTap: _sending
                                ? null
                                : () {
                                    setState(() {
                                      _pickedImages.removeAt(index);
                                    });
                                  },
                            child: Container(
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: AppColors.textPrimary.withValues(
                                  alpha: 0.72,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Chọn ảnh (tối đa 5 ảnh, ≤ 3 MB)',
                onPressed: _sending ? null : _pickImages,
                icon: const Icon(
                  Icons.add_photo_alternate_outlined,
                  color: AppColors.primary,
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _textController,
                  enabled: !_sending,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: ChatService.maxTextLength,
                  textInputAction: TextInputAction.newline,
                  style: const TextStyle(fontSize: 13.5),
                  onChanged: (_) {
                    if (_contactBlockedError != null) {
                      setState(() => _contactBlockedError = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Nhập tin nhắn...',
                    counterText: '',
                    filled: true,
                    fillColor: _contactBlockedError != null
                        ? AppColors.dangerBg.withValues(alpha: 0.4)
                        : AppColors.background,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(
                        color: _contactBlockedError != null
                            ? AppColors.dangerText
                            : AppColors.border,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(
                        color: _contactBlockedError != null
                            ? AppColors.dangerText
                            : AppColors.border,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(
                        color: _contactBlockedError != null
                            ? AppColors.dangerText
                            : AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 40,
                height: 40,
                child: IconButton.filled(
                  tooltip: 'Gửi tin nhắn',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send, size: 18),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final currentUser = context.watch<AuthProvider>().user;
    final convId = _conversationId;
    final conversation = convId == null
        ? null
        : chat.findConversationById(convId);

    final title =
        conversation?.otherUser.fullName ??
        widget.recipientName ??
        'Cuộc trò chuyện';

    final messages = convId == null
        ? const <ChatMessage>[]
        : chat.messagesFor(convId);
    final loading = convId != null && chat.isLoadingRoom(convId);
    final error = convId == null ? null : chat.roomError(convId);
    final hasMoreOlder = convId != null && chat.hasMoreOlderMessages(convId);
    final isRestricted = currentUser?.isRestricted == true;

    final connLabel = switch (chat.connectionStatus) {
      ChatConnectionStatus.connected => 'Đang kết nối · WebSocket',
      ChatConnectionStatus.connecting => 'Đang kết nối lại...',
      ChatConnectionStatus.disconnected => 'Mất kết nối realtime',
    };
    final connColor = switch (chat.connectionStatus) {
      ChatConnectionStatus.connected => AppColors.primary,
      ChatConnectionStatus.connecting => AppColors.warningText,
      ChatConnectionStatus.disconnected => AppColors.textMuted,
    };

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                _initials(title),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    connLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: connColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (convId != null)
            IconButton(
              tooltip: 'Làm mới',
              onPressed: loading
                  ? null
                  : () => chat.loadRoomMessages(convId),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (chat.connectionStatus == ChatConnectionStatus.connecting)
              const LinearProgressIndicator(minHeight: 2),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: AppColors.warningBg,
                border: Border(
                  bottom: BorderSide(color: AppColors.warningBorder, width: 1),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: AppColors.warningText,
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Giao dịch qua Revo để được bảo vệ. Không chia sẻ SĐT, Zalo, số tài khoản hay link ngoài nền tảng.',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.warningText,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: loading && messages.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : error != null && messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              error,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (convId != null)
                              OutlinedButton(
                                onPressed: () => chat.loadRoomMessages(convId),
                                child: const Text('Thử lại'),
                              ),
                          ],
                        ),
                      ),
                    )
                  : messages.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Hãy gửi tin nhắn để bắt đầu cuộc trò chuyện.',
                          style: TextStyle(color: AppColors.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      itemCount:
                          messages.length + (hasMoreOlder || loading ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == messages.length) {
                          return loading
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Center(
                                    child: SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                )
                              : Center(
                                  child: TextButton(
                                    onPressed: convId == null
                                        ? null
                                        : () => chat.loadRoomMessages(
                                            convId,
                                            loadOlder: true,
                                          ),
                                    child: const Text('Tải tin nhắn cũ hơn'),
                                  ),
                                );
                        }

                        final msg = messages[messages.length - 1 - index];
                        return _messageBubble(msg, currentUser?.id);
                      },
                    ),
            ),
            _composer(conversation, isRestricted),
          ],
        ),
      ),
    );
  }
}
