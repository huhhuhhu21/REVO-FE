import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/login_screen.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../transaction/screens/purchase_form_screen.dart';
import '../../transaction/screens/transaction_detail_screen.dart';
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
  ListingSeller? _sellerProfile;
  bool _loading = true;
  bool _busy = false;
  bool _notFound = false;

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
      _notFound = false;
    });

    try {
      final result = await _service.getDetail(widget.listingId);
      if (!mounted) return;

      final currentUserId = context.read<AuthProvider>().user?.id;
      final isOwner =
          result.seller?.id != null && result.seller?.id == currentUserId;

      ListingSeller? sellerProfile = result.seller;
      if (!isOwner &&
          sellerProfile != null &&
          sellerProfile.reputation == null) {
        try {
          sellerProfile = await _service.getSeller(sellerProfile.id);
        } catch (_) {
          // Giữ thông tin người bán cơ bản từ chi tiết bài đăng nếu lỗi tải hồ sơ công khai.
        }
      }

      if (!mounted) return;

      setState(() {
        _listing = result;
        _sellerProfile = sellerProfile;
        _imageIndex = 0;
      });
    } catch (e) {
      if (!mounted) return;

      final code = ApiError.code(e);
      final status = ApiError.statusCode(e);
      final notFound = code == 'LISTING_NOT_FOUND' || status == 404;

      setState(() {
        _listing = null;
        _sellerProfile = null;
        _notFound = notFound;
        _error = notFound ? 'Bài đăng không tồn tại.' : ApiError.message(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<bool> _ensureLoggedIn() async {
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) return true;

    final loggedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const LoginScreen(allowBack: true)),
    );

    if (!mounted) return false;
    if (loggedIn == true && context.read<AuthProvider>().isAuthenticated) {
      await _load();
      return mounted;
    }
    return false;
  }

  Future<void> _openChatWithSeller(Listing listing, ListingSeller seller) async {
    if (_busy) return;
    final ok = await _ensureLoggedIn();
    if (!ok || !mounted) return;

    final currentUser = context.read<AuthProvider>().user;
    if (currentUser == null ||
        currentUser.role != 'USER' ||
        !currentUser.emailVerified ||
        currentUser.id == seller.id) {
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          recipientId: seller.id,
          recipientName: seller.fullName,
          initialListing: listing,
        ),
      ),
    );
  }

  Future<void> _requestPurchase() async {
    if (_busy) return;
    final ok = await _ensureLoggedIn();
    if (!ok || !mounted) return;

    final listing = _listing;
    final currentUser = context.read<AuthProvider>().user;
    if (listing == null ||
        currentUser == null ||
        currentUser.role != 'USER' ||
        currentUser.status != 'ACTIVE' ||
        !currentUser.emailVerified ||
        listing.seller?.id == currentUser.id ||
        listing.status != 'AVAILABLE' ||
        listing.isAdminHidden) {
      return;
    }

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

  Future<void> _openOwnerOverflowSheet(
    List<({String key, String label, IconData icon, bool danger})> actions,
  ) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Quản lý bài đăng',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                for (final item in actions)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: Icon(
                      item.icon,
                      color: item.danger
                          ? AppColors.dangerText
                          : AppColors.textPrimary,
                    ),
                    title: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: item.danger
                            ? AppColors.dangerText
                            : AppColors.textPrimary,
                      ),
                    ),
                    onTap: () => Navigator.pop(sheetContext, item.key),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen == null || !mounted) return;

    if (chosen == 'edit') {
      await _edit();
    } else {
      await _action(chosen);
    }
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'R';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _gallery(Listing listing) {
    final total = listing.images.length;

    return Container(
      height: 270,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: total == 0
          ? ListingPhoto(url: listing.coverUrl)
          : Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  key: ValueKey(listing.images.map((image) => image.url).join()),
                  itemCount: total,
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
                  right: 14,
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary.withValues(alpha: 0.72),
                      borderRadius: AppRadius.pillBorder,
                    ),
                    child: Text(
                      '${_imageIndex + 1}/$total',
                      style: AppTheme.tabularStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sellerCard(ListingSeller seller, bool isOwner) {
    final reputation = isOwner ? null : seller.reputation;
    final sellerDenom = reputation?.seller.denominator ?? 0;
    final buyerDenom = reputation?.buyer.denominator ?? 0;
    final sellerTier = reputation == null
        ? null
        : resolveRoleTier(
            reputation.seller.fulfillmentRate,
            sellerDenom,
            roleLabel: 'bán',
          );

    Widget? alert;
    if (reputation != null && sellerTier != null) {
      if (sellerTier.tone == StatusTone.danger) {
        alert = ReputationAlertBanner(
          tone: StatusTone.danger,
          icon: Icons.warning_amber_rounded,
          message:
              'Người bán có tỷ lệ hoàn trả hoặc hủy đơn cao '
              '(${reputation.seller.returnedSalesCount} trả hàng, '
              '${reputation.seller.sellerFaultCanceledCount} hủy lỗi bán). '
              'Hãy kiểm tra kỹ thông tin sản phẩm trước khi đặt.',
        );
      } else if (sellerDenom == 0 && buyerDenom == 0) {
        alert = const ReputationAlertBanner(
          tone: StatusTone.neutral,
          icon: Icons.info_outline,
          message: 'Tài khoản chưa có lịch sử giao dịch để tính tỷ lệ uy tín.',
        );
      } else if (sellerDenom < kMinReputationSampleOrders &&
          reputation.buyer.completedPurchasesCount > 0) {
        alert = ReputationAlertBanner(
          tone: StatusTone.neutral,
          icon: Icons.info_outline,
          message:
              'Tài khoản chủ yếu có lịch sử mua hàng '
              '(${reputation.buyer.completedPurchasesCount} đơn mua), '
              'mới có $sellerDenom đơn bán.',
        );
      } else if (sellerDenom < kMinReputationSampleOrders) {
        alert = ReputationAlertBanner(
          tone: StatusTone.neutral,
          icon: Icons.info_outline,
          message:
              'Người bán hiện mới có $sellerDenom đơn bán, '
              'chưa đủ $kMinReputationSampleOrders đơn để xếp hạng.',
        );
      }
    }

    return RevoSectionCard(
      onTap: _busy
          ? null
          : () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ListingListScreen(sellerId: seller.id),
                ),
              );
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: seller.avatarUrl != null && seller.avatarUrl!.isNotEmpty
                    ? Image.network(
                        seller.avatarUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Text(
                            _initials(seller.fullName),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          _initials(seller.fullName),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      seller.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isOwner
                          ? 'Bài đăng của bạn · Xem hồ sơ ›'
                          : seller.joinedAt != null
                          ? 'Tham gia: ${seller.joinedAt!.split('T').first} · Xem hồ sơ ›'
                          : 'Xem hồ sơ thành viên ›',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (sellerTier != null) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    StatusBadge(
                      label: sellerTier.label,
                      tone: sellerTier.tone,
                      fontSize: 11,
                    ),
                    const SizedBox(height: 5),
                    const ReputationInfoButton(),
                  ],
                ),
              ] else
                const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: AppColors.textMuted,
                ),
            ],
          ),
          if (reputation != null) ...[
            ReputationMetricGrid(reputation: reputation),
            if (sellerDenom > 0) ...[
              const SizedBox(height: 10),
              SellerReputationMiniRow(seller: reputation.seller),
            ],
            if (alert != null) ...[const SizedBox(height: 10), alert],
          ],
        ],
      ),
    );
  }

  Widget _content(Listing listing) {
    final currentUser = context.watch<AuthProvider>().user;
    final isOwner = listing.seller?.id == currentUser?.id;
    final seller = _sellerProfile ?? listing.seller;

    return ListView(
      children: [
        _gallery(listing),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Khối thông tin giá & vị trí
              RevoSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusBadge.fromStatus(
                          listing.status,
                          label: listing.statusLabel,
                          showDot: false,
                        ),
                        StatusBadge(
                          label: listing.conditionLabel,
                          tone: StatusTone.neutral,
                          showDot: false,
                        ),
                        if (listing.isAdminHidden)
                          StatusBadge.fromStatus(
                            'ADMIN_HIDDEN',
                            label: 'ADMIN đã ẩn',
                            showDot: false,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      listing.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      formatPrice(listing.listedPrice),
                      style: AppTheme.tabularStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Giá niêm yết · Có thể đề xuất giá khi gửi yêu cầu mua',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 11),
                      child: Divider(height: 1),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            listing.location,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              if (seller != null) ...[
                const SizedBox(height: 12),
                _sellerCard(seller, isOwner),
              ],

              const SizedBox(height: 12),

              // Khối mô tả sản phẩm
              RevoSectionCard(
                title: 'Mô tả sản phẩm',
                icon: Icons.description_outlined,
                child: Text(
                  (listing.description ?? '').trim().isEmpty
                      ? 'Người bán chưa bổ sung mô tả.'
                      : listing.description!.trim(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    height: 1.6,
                  ),
                ),
              ),

              if (isOwner && listing.lockReason != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: AppRadius.innerBorder,
                    border: Border.all(color: AppColors.warningBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: AppColors.warningText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          listing.lockReason!,
                          style: const TextStyle(
                            color: AppColors.warningText,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_busy) ...[
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: AppRadius.innerBorder,
                    border: Border.all(color: AppColors.dangerBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 18,
                        color: AppColors.dangerText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.dangerText,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget? _buildBottomBar(Listing? listing) {
    if (listing == null || _loading) return null;

    final currentUser = context.watch<AuthProvider>().user;
    final seller = listing.seller;
    final isOwner = seller?.id == currentUser?.id;

    // 1. Góc nhìn người mua hoặc khách chưa đăng nhập
    if (!isOwner) {
      final isGuest = currentUser == null;
      final isAvailablePublic =
          seller != null &&
          listing.status == 'AVAILABLE' &&
          !listing.isAdminHidden;

      final canChatSeller = isGuest
          ? seller != null && !listing.isAdminHidden
          : (currentUser.role == 'USER' &&
                currentUser.emailVerified &&
                seller != null);
      final canRequestPurchase = isGuest
          ? isAvailablePublic
          : (currentUser.role == 'USER' &&
                currentUser.status == 'ACTIVE' &&
                currentUser.emailVerified &&
                isAvailablePublic);

      if (!canChatSeller && !canRequestPurchase) return null;

      return StickyBottomBar(
        secondaryFlex: 9,
        primaryFlex: 12,
        secondary: canChatSeller
            ? OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _openChatWithSeller(listing, seller),
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Nhắn tin'),
              )
            : null,
        primary: canRequestPurchase
            ? FilledButton.icon(
                onPressed: _busy ? null : _requestPurchase,
                icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                label: const Text('Yêu cầu mua'),
              )
            : null,
      );
    }

    // 2. Góc nhìn chủ bài đăng (Sửa, Đánh dấu đã bán B12, Ẩn, Khôi phục, Xóa)
    final allOwnerActions =
        <({String key, String label, IconData icon, bool danger})>[
          if (listing.canEdit)
            (
              key: 'edit',
              label: 'Chỉnh sửa',
              icon: Icons.edit_outlined,
              danger: false,
            ),
          if (listing.canMarkSold)
            (
              key: 'mark_sold',
              label: 'Đánh dấu đã bán',
              icon: Icons.sell_outlined,
              danger: false,
            ),
          if (listing.canRestore)
            (
              key: 'restore',
              label: 'Khôi phục bài đăng',
              icon: Icons.visibility_outlined,
              danger: false,
            ),
          if (listing.canHide)
            (
              key: 'hide',
              label: 'Ẩn bài đăng',
              icon: Icons.visibility_off_outlined,
              danger: false,
            ),
          if (listing.canDelete)
            (
              key: 'delete',
              label: 'Xóa bài đăng',
              icon: Icons.delete_outline,
              danger: true,
            ),
        ];

    if (allOwnerActions.isEmpty) return null;

    void invoke(String key) {
      if (key == 'edit') {
        _edit();
      } else {
        _action(key);
      }
    }

    // Chỉ có 1 hành động (VD: bài SOLD chỉ còn Xóa)
    if (allOwnerActions.length == 1) {
      final only = allOwnerActions.first;
      return StickyBottomBar(
        primary: only.danger
            ? OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerBorder),
                ),
                onPressed: _busy ? null : () => invoke(only.key),
                icon: Icon(only.icon, size: 18),
                label: Text(only.label),
              )
            : FilledButton.icon(
                onPressed: _busy ? null : () => invoke(only.key),
                icon: Icon(only.icon, size: 18),
                label: Text(only.label),
              ),
      );
    }

    // Có từ 2 hành động trở lên: Primary + Secondary + nút menu phụ (nếu còn)
    final primaryAct = allOwnerActions[0];
    final secondaryAct = allOwnerActions[1];
    final overflowActs = allOwnerActions.skip(2).toList();

    final secondaryShortLabel = switch (secondaryAct.key) {
      'mark_sold' => 'Đã bán',
      'restore' => 'Khôi phục',
      'hide' => 'Ẩn bài',
      'delete' => 'Xóa bài',
      _ => secondaryAct.label,
    };

    return StickyBottomBar(
      leading: overflowActs.isEmpty
          ? null
          : SizedBox(
              width: AppSpacing.buttonHeight,
              height: AppSpacing.buttonHeight,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  side: const BorderSide(color: AppColors.borderStrong),
                  foregroundColor: AppColors.textPrimary,
                ),
                onPressed: _busy
                    ? null
                    : () => _openOwnerOverflowSheet(overflowActs),
                child: const Icon(Icons.more_horiz, size: 22),
              ),
            ),
      secondary: OutlinedButton.icon(
        style: secondaryAct.danger
            ? OutlinedButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                side: const BorderSide(color: AppColors.dangerBorder),
              )
            : null,
        onPressed: _busy ? null : () => invoke(secondaryAct.key),
        icon: Icon(secondaryAct.icon, size: 18),
        label: Text(secondaryShortLabel),
      ),
      primary: FilledButton.icon(
        onPressed: _busy ? null : () => invoke(primaryAct.key),
        icon: Icon(primaryAct.icon, size: 18),
        label: Text(primaryAct.label),
      ),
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
            tooltip: 'Làm mới',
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
                      Icon(
                        _notFound
                            ? Icons.inventory_2_outlined
                            : Icons.error_outline,
                        size: 46,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _error ?? 'Bài đăng không tồn tại.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_notFound)
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: const Text('Quay lại'),
                        )
                      else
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
      bottomNavigationBar: _buildBottomBar(listing),
    );
  }
}
