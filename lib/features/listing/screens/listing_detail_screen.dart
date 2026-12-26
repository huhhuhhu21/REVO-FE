import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/report_form_bottom_sheet.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/login_screen.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../transaction/screens/purchase_form_screen.dart';
import '../../transaction/screens/transaction_detail_screen.dart';
import '../../transaction/services/transaction_service.dart';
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
  final _transactionService = TransactionService();

  Listing? _listing;
  ListingSeller? _sellerProfile;
  int? _pendingPurchaseRequestId;
  bool _loading = true;
  bool _busy = false;
  bool _notFound = false;

  String? _error;
  int _mediaIndex = 0;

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

      final currentUser = context.read<AuthProvider>().user;
      final currentUserId = currentUser?.id;
      final isOwner =
          result.seller?.id != null && result.seller?.id == currentUserId;

      ListingSeller? sellerProfile = result.seller;
      if (!isOwner &&
          sellerProfile != null &&
          (sellerProfile.effectiveSellerReputation == null ||
              sellerProfile.status == null)) {
        try {
          sellerProfile = await _service.getSeller(sellerProfile.id);
        } catch (_) {
          // Giữ thông tin người bán cơ bản từ chi tiết bài đăng nếu lỗi tải hồ sơ công khai.
        }
      }

      int? pendingRequestId = result.myPendingPurchaseRequestId;
      if (!isOwner &&
          pendingRequestId == null &&
          currentUser != null &&
          currentUser.role == 'USER' &&
          result.status == 'AVAILABLE') {
        try {
          final sentPage = await _transactionService.getPurchaseRequests(
            received: false,
            status: 'PENDING',
            size: 50,
          );
          for (final req in sentPage.items) {
            if (req.listingId == result.id && req.status == 'PENDING') {
              pendingRequestId = req.id;
              break;
            }
          }
        } catch (_) {
          // Không chặn hiển thị chi tiết bài đăng nếu lỗi tra cứu yêu cầu mua đang chờ.
        }
      }

      if (!mounted) return;

      setState(() {
        _listing = result;
        _sellerProfile = sellerProfile;
        _pendingPurchaseRequestId = pendingRequestId;
        _mediaIndex = 0;
      });
    } catch (e) {
      if (!mounted) return;

      final code = ApiError.code(e);
      final status = ApiError.statusCode(e);
      final notFound = code == 'LISTING_NOT_FOUND' || status == 404;

      setState(() {
        _listing = null;
        _sellerProfile = null;
        _pendingPurchaseRequestId = null;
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

  Future<void> _openChatWithSeller(
    Listing listing,
    ListingSeller seller,
  ) async {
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

    final submitResult = await Navigator.of(context).push<PurchaseSubmitResult>(
      MaterialPageRoute(builder: (_) => PurchaseFormScreen(listing: listing)),
    );

    if (!mounted) return;

    if (submitResult != null) {
      if (submitResult.orderId != null) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TransactionDetailScreen(
              id: submitResult.orderId!,
              isOrder: true,
            ),
          ),
        );
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TransactionDetailScreen(
              id: submitResult.requestId,
              isOrder: false,
            ),
          ),
        );
      }
    }

    if (mounted) {
      await _load();
    }
  }

  Future<void> _withdrawPurchaseRequest() async {
    final requestId = _pendingPurchaseRequestId;
    if (_busy || requestId == null) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Rút yêu cầu mua?',
      message: 'Bạn có chắc chắn muốn rút lại yêu cầu mua sản phẩm này không?',
      confirmText: 'Rút yêu cầu',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await _transactionService.withdrawPurchase(requestId);
      if (!mounted) return;

      setState(() {
        _pendingPurchaseRequestId = null;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã rút yêu cầu mua.')));
      await _load();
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

  Future<void> _reportSeller(ListingSeller seller) async {
    if (_busy) return;
    final ok = await _ensureLoggedIn();
    if (!ok || !mounted) return;

    final currentUser = context.read<AuthProvider>().user;
    if (currentUser == null ||
        currentUser.isAdmin ||
        currentUser.status != 'ACTIVE' ||
        !currentUser.emailVerified ||
        currentUser.id == seller.id) {
      return;
    }

    final submitted = await ReportFormBottomSheet.show(
      context,
      reportType: 'USER_REPORT',
      reportedUserId: seller.id,
      reportedUserName: seller.fullName,
    );

    if (submitted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi báo cáo người dùng thành công.')),
      );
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
      'restore' => 'Mở bán lại',
      'delete' => 'Xóa bài đăng',
      _ => '',
    };

    final message = switch (action) {
      'hide' => 'Bạn có chắc chắn muốn ẩn bài đăng này khỏi trang công khai không?',
      'restore' => 'Bạn có chắc chắn muốn mở bán lại bài đăng này không?',
      'delete' =>
        'Bạn có chắc chắn muốn xóa bài đăng này không? Thao tác này không thể hoàn tác.',
      _ => '',
    };

    final confirmed = await showConfirmDialog(
      context,
      title: '$title?',
      message: message,
      confirmText: switch (action) {
        'hide' => 'Ẩn bài',
        'restore' => 'Mở bán lại',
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
        _ => throw ArgumentError('Unsupported action: $action'),
      };

      if (!mounted) return;

      setState(() {
        _listing = result;
        _mediaIndex = 0;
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

  void _openVideo(Listing listing) {
    final url = listing.videoUrl;
    if (url == null || url.trim().isEmpty) return;
    VideoPlayerDialog.show(context, title: listing.title, videoUrl: url);
  }

  Widget _gallery(Listing listing) {
    final hasVideo =
        listing.videoUrl != null && listing.videoUrl!.trim().isNotEmpty;
    final imageCount = listing.images.length;
    final totalSlides = imageCount + (hasVideo ? 1 : 0);

    return Container(
      height: 274,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: totalSlides == 0
          ? ListingPhoto(url: listing.coverUrl)
          : Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  key: ValueKey(
                    '${listing.images.map((i) => i.url).join()}|${listing.videoUrl ?? ''}',
                  ),
                  itemCount: totalSlides,
                  onPageChanged: (index) {
                    setState(() {
                      _mediaIndex = index;
                    });
                  },
                  itemBuilder: (_, index) {
                    if (index < imageCount) {
                      return ListingPhoto(
                        url: listing.images[index].url,
                        fit: BoxFit.contain,
                      );
                    }
                    // Slide video cuối cùng
                    return GestureDetector(
                      onTap: () => _openVideo(listing),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (listing.coverUrl != null)
                            Opacity(
                              opacity: 0.35,
                              child: ListingPhoto(
                                url: listing.coverUrl,
                                fit: BoxFit.cover,
                              ),
                            )
                          else
                            const ColoredBox(color: Color(0xFF14211C)),
                          const ColoredBox(color: Color(0x660F1915)),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 60,
                                  height: 60,
                                  decoration: BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 36,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Chạm để phát video sản phẩm',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (hasVideo && _mediaIndex < imageCount)
                  Positioned(
                    left: 14,
                    bottom: 12,
                    child: Material(
                      color: AppColors.primary,
                      borderRadius: AppRadius.pillBorder,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openVideo(listing),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.play_circle_fill,
                                size: 16,
                                color: Colors.white,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Xem video',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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
                      hasVideo && _mediaIndex == imageCount
                          ? 'Video'
                          : '${_mediaIndex + 1}/$totalSlides',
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

  Widget _specRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: AppTheme.tabularStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _specsCard(Listing listing) {
    final warrantyDisplay = listing.warrantyType == 'NONE'
        ? warrantyTypeLabel('NONE')
        : listing.warrantyUntil != null &&
              listing.warrantyUntil!.trim().isNotEmpty
        ? '${warrantyTypeLabel(listing.warrantyType)} (đến ${formatIsoDateOnly(listing.warrantyUntil)})'
        : warrantyTypeLabel(listing.warrantyType);

    return RevoSectionCard(
      title: 'Thông số & tình trạng',
      icon: Icons.fact_check_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _specRow('Phân loại', listing.conditionLabel),
          _specRow(
            'Mức độ mới',
            conditionGradeLongLabel(listing.conditionGrade),
          ),
          _specRow(
            'Thương hiệu',
            (listing.brand != null && listing.brand!.trim().isNotEmpty)
                ? listing.brand!.trim()
                : 'Không rõ',
          ),
          _specRow('Danh mục', listing.category.name),
          _specRow('Bảo hành', warrantyDisplay),
          if (listing.warrantyType != 'NONE' &&
              listing.warrantyUntil != null &&
              listing.warrantyUntil!.trim().isNotEmpty)
            _specRow('Hạn bảo hành', formatIsoDateOnly(listing.warrantyUntil)),
          _specRow(
            'Phụ kiện đi kèm',
            (listing.includedAccessories != null &&
                    listing.includedAccessories!.trim().isNotEmpty)
                ? listing.includedAccessories!.trim()
                : 'Không có',
          ),
          _specRow(
            'Thương lượng giá',
            listing.allowNegotiation
                ? 'Cho phép trả giá'
                : 'Giá cố định (không trả giá)',
            valueColor: listing.allowNegotiation
                ? AppColors.primary
                : AppColors.textPrimary,
          ),
          _specRow(
            'Lỗi / trầy xước',
            listing.hasDefects ? 'Có lỗi' : 'Không có lỗi',
            valueColor: listing.hasDefects
                ? AppColors.warningText
                : AppColors.successText,
          ),
          if (listing.hasDefects &&
              listing.knownDefects != null &&
              listing.knownDefects!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: AppColors.warningText,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      listing.knownDefects!.trim(),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.warningText,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sellerCard(ListingSeller seller, bool isOwner) {
    final currentUser = context.watch<AuthProvider>().user;
    final canReportSeller =
        !isOwner &&
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.status == 'ACTIVE' &&
        currentUser.emailVerified;

    final fullRep = isOwner ? null : seller.reputation;
    final sellerRep = isOwner ? null : seller.effectiveSellerReputation;
    final sellerDenom = sellerRep?.denominator ?? 0;
    final sellerTier = sellerRep == null
        ? null
        : resolveRoleTier(
            sellerRep.fulfillmentRate,
            sellerDenom,
            roleLabel: 'bán',
          );

    Widget? alert;
    if (sellerRep != null && sellerTier != null) {
      if (sellerTier.tone == StatusTone.danger) {
        alert = ReputationAlertBanner(
          tone: StatusTone.danger,
          icon: Icons.warning_amber_rounded,
          message:
              'Người bán có tỷ lệ hoàn trả hoặc hủy đơn cao '
              '(${sellerRep.returnedSalesCount} trả hàng, '
              '${sellerRep.sellerFaultCanceledCount} hủy lỗi bán). '
              'Hãy kiểm tra kỹ thông tin sản phẩm trước khi đặt.',
        );
      } else if (sellerDenom == 0) {
        alert = const ReputationAlertBanner(
          tone: StatusTone.neutral,
          icon: Icons.info_outline,
          message: 'Người bán chưa có lịch sử đơn bán để tính tỷ lệ uy tín.',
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
                    if (seller.isRestricted) ...[
                      const SizedBox(height: 4),
                      const StatusBadge(
                        label: 'Tài khoản bị hạn chế',
                        tone: StatusTone.danger,
                        fontSize: 10.5,
                        padding: EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      isOwner
                          ? 'Bài đăng của bạn · Xem hồ sơ ›'
                          : seller.joinedAt != null
                          ? 'Tham gia: ${formatIsoDateOnly(seller.joinedAt!.split('T').first)} · Hồ sơ công khai ›'
                          : 'Xem hồ sơ công khai ›',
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
          if (fullRep != null) ...[
            ReputationMetricGrid(reputation: fullRep),
            if (sellerDenom > 0) ...[
              const SizedBox(height: 10),
              SellerReputationMiniRow(seller: fullRep.seller),
            ],
          ] else if (sellerRep != null) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Text(
                          formatReputationRate(sellerRep.fulfillmentRate),
                          style: AppTheme.tabularStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Giao thành công ($sellerDenom đơn)',
                          style: AppTheme.tabularStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: AppRadius.innerBorder,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${sellerRep.completedSalesCount}',
                          style: AppTheme.tabularStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Đơn bán hoàn thành',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (sellerDenom > 0) ...[
              const SizedBox(height: 10),
              SellerReputationMiniRow(seller: sellerRep),
            ],
          ],
          if (seller.isRestricted) ...[
            const SizedBox(height: 10),
            const ReputationAlertBanner(
              tone: StatusTone.danger,
              icon: Icons.block_outlined,
              message:
                  'Tài khoản người bán này hiện đang bị hạn chế hoạt động bởi quản trị viên.',
            ),
          ],
          if (alert != null) ...[const SizedBox(height: 10), alert],
          if (canReportSeller) ...[
            const Padding(
              padding: EdgeInsets.only(top: 10, bottom: 8),
              child: Divider(height: 1),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy ? null : () => _reportSeller(seller),
                icon: const Icon(Icons.flag_outlined, size: 16),
                label: const Text(
                  'Báo cáo người bán',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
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
                          listing.isAdminHidden
                              ? 'ADMIN_HIDDEN'
                              : listing.status,
                          label: listing.statusLabel,
                          showDot: false,
                        ),
                        StatusBadge(
                          label: listing.conditionGradeShortLabel,
                          tone: StatusTone.neutral,
                          showDot: false,
                        ),
                        if (!listing.allowNegotiation)
                          const StatusBadge(
                            label: 'Giá cố định',
                            tone: StatusTone.neutral,
                            showDot: false,
                          ),
                        if (listing.hasVideoMedia)
                          const StatusBadge(
                            label: 'Có video',
                            tone: StatusTone.info,
                            icon: Icons.videocam_outlined,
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
                    Text(
                      listing.allowNegotiation
                          ? 'Giá niêm yết · Hỗ trợ mua ngay VNPay hoặc đề xuất giá'
                          : 'Giá cố định · Người bán chỉ chấp nhận mua đúng giá niêm yết',
                      style: const TextStyle(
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
                    if (isOwner &&
                        listing.pickupAddressLine != null &&
                        listing.pickupAddressLine!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.home_outlined,
                            size: 17,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Địa chỉ lấy hàng: ${listing.pickupAddressLine!.trim()} (chỉ hiển thị với bạn)',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 8 thông số chi tiết sản phẩm
              _specsCard(listing),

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

              if (isOwner &&
                  (listing.isAdminHidden || listing.lockReason != null)) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: listing.isAdminHidden
                        ? AppColors.dangerBg
                        : AppColors.warningBg,
                    borderRadius: AppRadius.innerBorder,
                    border: Border.all(
                      color: listing.isAdminHidden
                          ? AppColors.dangerBorder
                          : AppColors.warningBorder,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        listing.isAdminHidden
                            ? Icons.shield_outlined
                            : Icons.lock_outline,
                        size: 18,
                        color: listing.isAdminHidden
                            ? AppColors.dangerText
                            : AppColors.warningText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          listing.lockReason ??
                              'Quản trị viên đã ẩn bài đăng này. Không thể tự mở bán lại.',
                          style: TextStyle(
                            color: listing.isAdminHidden
                                ? AppColors.dangerText
                                : AppColors.warningText,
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

      final hasPendingRequest = _pendingPurchaseRequestId != null;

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
            ? (hasPendingRequest
                  ? OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.dangerText,
                        side: const BorderSide(color: AppColors.dangerBorder),
                      ),
                      onPressed: _busy ? null : _withdrawPurchaseRequest,
                      icon: const Icon(Icons.undo_outlined, size: 18),
                      label: const Text('Rút yêu cầu'),
                    )
                  : FilledButton.icon(
                      onPressed: _busy ? null : _requestPurchase,
                      icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                      label: Text(
                        listing.allowNegotiation
                            ? 'Đặt mua'
                            : 'Mua ngay đúng giá',
                      ),
                    ))
            : null,
      );
    }

    // 2. Góc nhìn chủ bài đăng (Sửa, Ẩn, Mở bán lại nếu không ADMIN_HIDDEN, Xóa)
    final allOwnerActions =
        <({String key, String label, IconData icon, bool danger})>[
          if (listing.canEdit)
            (
              key: 'edit',
              label: 'Chỉnh sửa',
              icon: Icons.edit_outlined,
              danger: false,
            ),
          if (listing.canRestore && !listing.isAdminHidden)
            (
              key: 'restore',
              label: 'Mở bán lại',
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

    final primaryAct = allOwnerActions[0];
    final secondaryAct = allOwnerActions[1];
    final overflowActs = allOwnerActions.skip(2).toList();

    final secondaryShortLabel = switch (secondaryAct.key) {
      'restore' => 'Mở bán lại',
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
