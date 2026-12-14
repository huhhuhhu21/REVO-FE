import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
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
  static const _primaryColor = Color(0xFF17664E);

  final _scrollController = ScrollController();
  final _textController = TextEditingController();
  final _picker = ImagePicker();

  int? _conversationId;
  Listing? _attachedListing;
  final List<XFile> _pickedImages = [];
  bool _sending = false;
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
      _notify(ApiError.message(e));
      // Khôi phục nội dung nếu gửi tin nhắn đầu tiên (chưa có conversationId) bị lỗi.
      if (_conversationId == null) {
        setState(() {
          _textController.text = text;
          _pickedImages.addAll(imagesToSend);
          _attachedListing = listingToSend;
        });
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
    return InkWell(
      onTap: !listing.isAccessible
          ? null
          : () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ListingDetailScreen(listingId: listing.id),
                ),
              );
            },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isMine ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFF5F8F6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 48,
              height: 48,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: ListingPhoto(url: listing.thumbnailUrl),
              ),
            ),
            const SizedBox(width: 10),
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
                      fontSize: 13,
                      color: isMine ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    listing.isAccessible
                        ? 'Xem sản phẩm'
                        : 'Sản phẩm không còn khả dụng',
                    style: TextStyle(
                      fontSize: 11,
                      color: isMine ? const Color(0xFFDCEDE1) : const Color(0xFF66756B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageBubble(ChatMessage msg, int? currentUserId) {
    final isMine = currentUserId != null && msg.senderId == currentUserId;
    final bubbleColor = isMine ? _primaryColor : Colors.white;
    final textColor = isMine ? Colors.white : Colors.black87;
    final metaColor = isMine ? const Color(0xFFDCEDE1) : Colors.grey;

    final hasRemoteImages = msg.imageUrls.isNotEmpty;
    final hasLocalImages = !hasRemoteImages && msg.localImagePaths.isNotEmpty;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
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
                : Border.all(color: const Color(0xFFDDE3DE)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (msg.listing != null) _sharedListingCard(msg.listing!, isMine),
              if (hasRemoteImages) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final url in msg.imageUrls)
                      InkWell(
                        onTap: () => _viewImage(url),
                        child: SizedBox(
                          width: 110,
                          height: 110,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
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
                      SizedBox(
                        width: 110,
                        height: 110,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(path),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Center(child: Icon(Icons.broken_image)),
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
                  style: TextStyle(color: textColor, fontSize: 15, height: 1.4),
                ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatTransactionDate(msg.sentAt),
                    style: TextStyle(fontSize: 11, color: metaColor),
                  ),
                  if (isMine) ...[
                    const SizedBox(width: 6),
                    if (msg.deliveryState == ChatDeliveryState.sending)
                      Text(
                        '· Đang gửi...',
                        style: TextStyle(fontSize: 11, color: metaColor),
                      )
                    else if (msg.deliveryState == ChatDeliveryState.failed)
                      const Icon(
                        Icons.error_outline,
                        size: 14,
                        color: Color(0xFFFFCDD2),
                      )
                    else
                      Text(
                        msg.isSeen ? '· Đã xem' : '· Đã gửi',
                        style: TextStyle(fontSize: 11, color: metaColor),
                      ),
                  ],
                ],
              ),
              if (msg.deliveryState == ChatDeliveryState.failed) ...[
                const SizedBox(height: 6),
                if (msg.errorMessage != null)
                  Text(
                    msg.errorMessage!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFFFCDD2),
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _sending ? null : () => _retry(msg),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Thử lại'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(ChatConversation? conversation, bool isRestrictedUser) {
    if (isRestrictedUser) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        color: const Color(0xFFFFF3E0),
        child: const Text(
          'Tài khoản của bạn đang bị hạn chế nên không thể gửi tin nhắn mới. '
          'Bạn vẫn có thể xem lịch sử hội thoại.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Color(0xFF946200)),
        ),
      );
    }

    if (conversation != null && !conversation.otherUser.canMessage) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        color: const Color(0xFFF3F4F6),
        child: const Text(
          'Hiện không thể gửi tin nhắn mới trong hội thoại này.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Color(0xFF66756B)),
        ),
      );
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_attachedListing != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F8F6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD8DFD9)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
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
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          formatPrice(_attachedListing!.listedPrice),
                          style: const TextStyle(
                            fontSize: 12,
                            color: _primaryColor,
                            fontWeight: FontWeight.bold,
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
                  ),
                ],
              ),
            ),
          if (_pickedImages.isNotEmpty)
            Container(
              height: 74,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _pickedImages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  return SizedBox(
                    width: 74,
                    height: 74,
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
                          right: 2,
                          top: 2,
                          child: InkWell(
                            onTap: _sending
                                ? null
                                : () {
                                    setState(() {
                                      _pickedImages.removeAt(index);
                                    });
                                  },
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 14,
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
                tooltip: 'Chọn ảnh (tối đa 5 ảnh, <= 3 MB)',
                onPressed: _sending ? null : _pickImages,
                icon: const Icon(
                  Icons.add_photo_alternate_outlined,
                  color: _primaryColor,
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
                  decoration: const InputDecoration(
                    hintText: 'Nhập tin nhắn...',
                    counterText: '',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: 'Gửi tin nhắn',
                style: IconButton.styleFrom(backgroundColor: _primaryColor),
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send, color: Colors.white),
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

    return Scaffold(
      appBar: AppBar(
        title: Text(title, overflow: TextOverflow.ellipsis),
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
                            Text(error, textAlign: TextAlign.center),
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
                          style: TextStyle(color: Color(0xFF66756B)),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount:
                          messages.length + (hasMoreOlder || loading ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == messages.length) {
                          return loading
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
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
            const Divider(height: 1),
            _composer(conversation, isRestricted),
          ],
        ),
      ),
    );
  }
}
