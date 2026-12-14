import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../transaction/screens/purchase_form_screen.dart';
import '../../transaction/screens/transaction_detail_screen.dart';
import '../../../core/network/api_error.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../models/listing_models.dart';
import '../services/listing_service.dart';
import '../widgets/listing_card.dart';
import 'listing_editor_screen.dart';
import 'listing_list_screen.dart';

class ListingDetailScreen extends StatefulWidget {
  final int listingId;

  const ListingDetailScreen({super.key, required this.listingId});

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  final _service = ListingService();

  Listing? _listing;
  bool _loading = true;
  bool _busy = false;

  String? _error;
  int _imageIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.getDetail(widget.listingId);

      if (!mounted) return;

      setState(() {
        _listing = result;
        _imageIndex = 0;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _listing = null;
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _requestPurchase() async {
    final listing = _listing;

    if (listing == null || _busy) return;

    final requestId = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => PurchaseFormScreen(listing: listing)),
    );

    if (!mounted) return;

    if (requestId != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              TransactionDetailScreen(id: requestId, isOrder: false),
        ),
      );
    }

    if (mounted) {
      await _load();
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ListingEditorScreen(listing: _listing!),
      ),
    );

    if (mounted && changed == true) {
      await _load();
    }
  }

  Future<void> _action(String action) async {
    if (_busy) return;

    final listing = _listing!;

    final title = switch (action) {
      'hide' => 'Ẩn bài đăng',
      'restore' => 'Khôi phục bài đăng',
      'mark_sold' => 'Đánh dấu đã bán',
      'delete' => 'Xóa bài đăng',
      _ => '',
    };

    final message = switch (action) {
      'hide' => 'Bài đăng sẽ không còn hiển thị công khai.',
      'restore' => 'Bài đăng sẽ được mở bán trở lại.',
      'mark_sold' =>
        'Bài đăng sẽ chuyển sang trạng thái Đã bán. '
            'Tất cả yêu cầu mua đang chờ xác nhận (PENDING) sẽ tự động kết thúc.',
      'delete' => 'Bài đăng sẽ bị xóa khỏi danh sách quản lý.',
      _ => '',
    };

    final confirmed = await showConfirmDialog(
      context,
      title: '$title?',
      message: message,
      confirmText: switch (action) {
        'hide' => 'Ẩn bài',
        'restore' => 'Khôi phục',
        'mark_sold' => 'Đánh dấu đã bán',
        _ => 'Xóa bài',
      },
      destructive: action == 'delete',
    );

    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (action == 'delete') {
        await _service.deleteListing(listing.id);

        if (!mounted) return;

        Navigator.pop(context, true);
        return;
      }

      final result = switch (action) {
        'hide' => await _service.hideListing(listing.id),
        'restore' => await _service.restoreListing(listing.id),
        'mark_sold' => await _service.markSold(listing.id),
        _ => throw ArgumentError('Unsupported action: $action'),
      };

      if (!mounted) return;

      setState(() {
        _listing = result;
        _imageIndex = 0;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$title thành công.')));
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Widget _heading(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
      ),
    );
  }

  Widget _gallery(Listing listing) {
    if (listing.images.isEmpty) {
      return SizedBox(height: 300, child: ListingPhoto(url: listing.coverUrl));
    }

    return SizedBox(
      height: 320,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            key: ValueKey(listing.images.map((image) => image.url).join()),
            itemCount: listing.images.length,
            onPageChanged: (index) {
              setState(() {
                _imageIndex = index;
              });
            },
            itemBuilder: (_, index) {
              return ListingPhoto(
                url: listing.images[index].url,
                fit: BoxFit.contain,
              );
            },
          ),

          Positioned(
            right: 16,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '${_imageIndex + 1}/${listing.images.length}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(Listing listing) {
    final currentUser = context.watch<AuthProvider>().user;

    final isOwner = listing.seller?.id == currentUser?.id;

    final seller = listing.seller;
    final canChatSeller =
        currentUser != null &&
        currentUser.role == 'USER' &&
        currentUser.emailVerified &&
        seller != null &&
        !isOwner;
    final canRequestPurchase =
        currentUser != null &&
        currentUser.role == 'USER' &&
        currentUser.status == 'ACTIVE' &&
        currentUser.emailVerified &&
        seller != null &&
        !isOwner &&
        listing.status == 'AVAILABLE' &&
        !listing.isAdminHidden;

    return ListView(
      children: [
        _gallery(listing),

        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                listing.title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                formatPrice(listing.listedPrice),
                style: const TextStyle(
                  color: Color(0xFF17664E),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const Text('Giá niêm yết', style: TextStyle(color: Colors.grey)),

              const SizedBox(height: 12),

              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Chip(label: Text(listing.conditionLabel)),
                  Chip(label: Text(listing.statusLabel)),
                  if (listing.isAdminHidden)
                    const Chip(label: Text('ADMIN đã ẩn')),
                ],
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  const Icon(Icons.location_on_outlined),

                  const SizedBox(width: 8),

                  Expanded(child: Text(listing.location)),
                ],
              ),

              _heading('Thông tin sản phẩm'),

              Text('Danh mục: ${listing.category.name}'),

              const SizedBox(height: 12),

              Text(
                listing.description ?? '',
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),

              if (seller != null) ...[
                _heading('Người bán'),

                Card(
                  color: Colors.white,
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(seller.fullName),
                    subtitle: Text(
                      isOwner ? 'Bài đăng của bạn' : 'Xem hồ sơ người bán',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ListingListScreen(sellerId: seller.id),
                              ),
                            );
                          },
                  ),
                ),

                if (canChatSeller) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatRoomScreen(
                                    recipientId: seller.id,
                                    recipientName: seller.fullName,
                                    initialListing: listing,
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Nhắn tin người bán'),
                    ),
                  ),
                ],
              ],
              if (canRequestPurchase) ...[
                const SizedBox(height: 24),

                SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _requestPurchase,
                    icon: const Icon(Icons.shopping_bag_outlined),
                    label: const Text(
                      'Yêu cầu mua',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  'đề xuất mức giá mong muốn.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],

              if (isOwner) ...[
                _heading('Quản lý bài đăng'),

                if (listing.lockReason != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      listing.lockReason!,
                      style: const TextStyle(color: Color(0xFF946200)),
                    ),
                  ),

                if (listing.canEdit)
                  FilledButton.icon(
                    onPressed: _busy ? null : _edit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Chỉnh sửa bài đăng'),
                  ),

                if (listing.canMarkSold) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _action('mark_sold'),
                    icon: const Icon(Icons.sell_outlined),
                    label: const Text('Đánh dấu đã bán'),
                  ),
                ],

                if (listing.canHide) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _action('hide'),
                    icon: const Icon(Icons.visibility_off),
                    label: const Text('Ẩn bài đăng'),
                  ),
                ],

                if (listing.canRestore) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _action('restore'),
                    icon: const Icon(Icons.visibility),
                    label: const Text('Khôi phục bài đăng'),
                  ),
                ],

                if (listing.canDelete) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB3261E),
                    ),
                    onPressed: _busy ? null : () => _action('delete'),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Xóa bài đăng'),
                  ),
                ],
              ],

              if (_busy) const Center(child: CircularProgressIndicator()),

              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final listing = _listing;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết sản phẩm'),
        actions: [
          IconButton(
            onPressed: _loading || _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : listing == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error ?? 'Không có dữ liệu sản phẩm.',
                        textAlign: TextAlign.center,
                      ),

                      const SizedBox(height: 16),

                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            : _content(listing),
      ),
    );
  }
}
