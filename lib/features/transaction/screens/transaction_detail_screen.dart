import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/receipt_row.dart';
import '../../../core/widgets/revo_section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/sticky_bottom_bar.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/report_form_bottom_sheet.dart';
import '../../../shared/widgets/reputation_widgets.dart';
import '../../../shared/widgets/video_media_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../listing/models/listing_models.dart';
import '../../listing/screens/listing_detail_screen.dart';
import '../../listing/screens/listing_list_screen.dart';
import '../../listing/widgets/listing_card.dart';
import '../../profile/services/profile_service.dart';
import '../models/transaction_models.dart';
import '../services/listing_thumbnail_cache.dart';
import '../services/transaction_service.dart';
import 'return_form_screen.dart';

class TransactionDetailScreen extends StatefulWidget {
  final int id;
  final bool isOrder;

  const TransactionDetailScreen({
    super.key,
    required this.id,
    required this.isOrder,
  });

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen>
    with WidgetsBindingObserver {
  final _service = TransactionService();
  final _profileService = ProfileService();

  TransactionRecord? _record;
  TransactionRecord? _linkedOrder;
  TransactionRecord? _returnRequest;
  UserReputation? _counterpartyReputation;

  bool _loading = true;
  bool _busy = false;
  bool _awaitingPaymentReturn = false;

  String? _error;
  String? _returnError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.isOrder &&
        !_loading &&
        !_busy &&
        (_awaitingPaymentReturn || _record?.status == 'PENDING_PAYMENT')) {
      _awaitingPaymentReturn = false;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _returnError = null;
      _linkedOrder = null;
      _returnRequest = null;
      _counterpartyReputation = null;
    });

    try {
      final record = widget.isOrder
          ? await _service.getOrderDetail(widget.id)
          : await _service.getPurchaseDetail(widget.id);

      if (!mounted) return;

      _record = record;

      final listingId = record.listingId;
      final directThumb = record.object('listing')['thumbnailUrl'] as String?;
      if (listingId != null &&
          (directThumb == null || directThumb.trim().isEmpty)) {
        await ListingThumbnailCache.fetch(listingId, forceRefresh: true);
        if (!mounted) return;
      }

      if (!widget.isOrder &&
          record.status == 'ACCEPTED' &&
          record.orderId != null) {
        try {
          final order = await _service.getOrderDetail(record.orderId!);
          if (!mounted) return;
          _linkedOrder = order;
        } catch (_) {
          // Không chặn hiển thị chi tiết yêu cầu nếu không đọc được đơn liên kết.
        }
      }

      if (widget.isOrder && record.number('returnRequestId') != null) {
        try {
          final result = await _service.getReturnRequest(widget.id);

          if (!mounted) return;

          _returnRequest = result;
        } catch (e) {
          if (!mounted) return;

          _returnError = ApiError.message(e);
        }
      }

      final currentUserId = context.read<AuthProvider>().user?.id;
      final isBuyer = _isBuyerRole(record, currentUserId);
      final isSeller = _isSellerRole(record, currentUserId);
      final buyerId = (record.object('buyer')['id'] as num?)?.toInt();
      final sellerId = (record.object('seller')['id'] as num?)?.toInt();
      final counterpartyId = isBuyer ? sellerId : (isSeller ? buyerId : null);

      final embeddedBuyerRep = record.object('buyerReputation');
      if (!widget.isOrder && isSeller && embeddedBuyerRep.isNotEmpty) {
        final buyerRep = BuyerReputation.fromJson(embeddedBuyerRep);
        _counterpartyReputation = UserReputation(
          totalCompletedOrders: buyerRep.completedPurchasesCount,
          seller: const SellerReputation(
            completedSalesCount: 0,
            returnedSalesCount: 0,
            sellerFaultCanceledCount: 0,
            fulfillmentRate: null,
          ),
          buyer: buyerRep,
        );
      } else if (counterpartyId != null) {
        try {
          final reputation = await _profileService.getUserReputation(
            counterpartyId,
          );
          if (!mounted) return;
          _counterpartyReputation = reputation;
        } catch (_) {
          // Không chặn hiển thị chi tiết giao dịch nếu lỗi tải chỉ số uy tín đối tác.
        }
      }
    } catch (e) {
      if (!mounted) return;

      _record = null;
      _error = ApiError.message(e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _resolvedCancelCodeLabel(String? code, {String? roleInOrder}) {
    if (code == 'PICKUP_FAILED') return 'Lấy hàng thất bại';
    return cancelCodeLabel(code, roleInOrder: roleInOrder);
  }

  bool _shouldShowCancelReason(String? cancelCode, String? cancelReason) {
    if (cancelReason == null || cancelReason.trim().isEmpty) return false;
    final normalized = cancelCode?.trim().toUpperCase();
    if (normalized == 'PAYMENT_EXPIRED' || normalized == 'PICKUP_EXPIRED') {
      return false;
    }
    return true;
  }

  String? _resolveRoleInOrder({required bool isBuyer, required bool isSeller}) {
    if (isBuyer) return 'BUYER';
    if (isSeller) return 'SELLER';
    return null;
  }

  bool _hasCancellationPending(TransactionRecord? record) {
    if (record == null) return false;
    return record.flag('hasCancellationPending') ||
        record.object('cancellation')['returnShippingPending'] == true;
  }

  String _resolvedEventLabel(
    String event, {
    String? actorType,
    String? roleInOrder,
  }) {
    if (event == 'PICKUP_FAILED') return 'Lấy hàng thất bại';
    return shippingEventLabel(
      event,
      actorType: actorType,
      roleInOrder: roleInOrder,
    );
  }

  Future<void> _openOrder(int orderId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TransactionDetailScreen(id: orderId, isOrder: true),
      ),
    );

    if (mounted) {
      await _load();
    }
  }

  Future<void> _openListing(TransactionRecord record) async {
    if (!record.listingAccessible || record.listingId == null) {
      _notify('Bài đăng không tồn tại.');
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListingDetailScreen(listingId: record.listingId!),
      ),
    );

    if (mounted) {
      await _load();
    }
  }

  void _openChat({required int counterpartyId, required String name}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          recipientId: counterpartyId,
          recipientName: name.isEmpty ? null : name,
        ),
      ),
    );
  }

  Future<void> _openCounterpartyProfile(int userId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ListingListScreen(sellerId: userId)),
    );
  }

  Future<void> _openComplaint({
    required int orderId,
    required int? counterpartyId,
    required String counterpartyName,
  }) async {
    await ReportFormBottomSheet.show(
      context,
      reportType: 'ORDER_COMPLAINT',
      orderId: orderId,
      reportedUserId: counterpartyId,
      reportedUserName: counterpartyName.isEmpty ? null : counterpartyName,
    );
  }

  Future<void> _openSellerReturnResponseSheet(TransactionRecord request) async {
    if (_busy) return;
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (_) => _SellerReturnResponseSheet(
        orderId: widget.id,
        returnRequest: request,
        service: _service,
      ),
    );
    if (submitted == true && mounted) {
      await _load();
    }
  }

  // Xử lý thao tác có xác nhận.
  Future<void> _execute(Future<void> Function() operation) async {
    if (_busy || _loading) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await operation();
    } catch (e) {
      if (!mounted) return;

      _notify(ApiError.message(e));
    } finally {
      if (mounted) {
        // Luôn lấy lại trạng thái thật từ server, kể cả khi thao tác thất bại.
        await _load();

        if (mounted) {
          setState(() {
            _busy = false;
          });
        }
      }
    }
  }

  Future<void> _payWithVnpay() async {
    if (_busy || _loading) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final payment = await _service.createVnpayPayment(widget.id);

      if (!mounted) return;

      final uri = Uri.tryParse(payment.paymentUrl);

      if (uri == null || !uri.hasScheme) {
        _notify('Đường dẫn thanh toán VNPay không hợp lệ.');
        return;
      }

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!mounted) return;

      if (!launched) {
        _notify(
          'Không thể mở trình duyệt để thanh toán VNPay. '
          'Vui lòng kiểm tra ứng dụng trình duyệt trên thiết bị.',
        );
        return;
      }

      _awaitingPaymentReturn = true;
      _notify(
        'Đang mở cổng VNPay Sandbox. Sau khi hoàn tất, '
        'hãy quay lại ứng dụng để cập nhật trạng thái đơn.',
      );
    } catch (e) {
      if (!mounted) return;

      _notify(ApiError.message(e));
      await _load();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _purchaseAction(String action) async {
    if (_busy) return;

    final title = switch (action) {
      'accept' => 'Chấp nhận yêu cầu?',
      'reject' => 'Từ chối yêu cầu?',
      _ => 'Rút yêu cầu mua?',
    };

    final isOnline = _record?.text('paymentMethod') == 'ONLINE';

    final message = switch (action) {
      'accept' =>
        isOnline
            ? 'Bạn có chắc chắn muốn chấp nhận yêu cầu mua này không? '
                  'Người mua sẽ thanh toán qua VNPay trước khi bạn giao hàng.'
            : 'Bạn có chắc chắn muốn chấp nhận yêu cầu mua này không? '
                  'Đơn hàng sẽ được tạo ngay sau đó.',
      'reject' => 'Bạn có chắc chắn muốn từ chối yêu cầu mua này không?',
      _ => 'Bạn có chắc chắn muốn rút lại yêu cầu mua này không?',
    };

    final confirmed = await showConfirmDialog(
      context,
      title: title,
      message: message,
      confirmText: switch (action) {
        'accept' => 'Chấp nhận',
        'reject' => 'Từ chối',
        _ => 'Rút yêu cầu',
      },
      destructive: action != 'accept',
    );

    if (!confirmed || !mounted) return;

    int? createdOrderId;

    await _execute(() async {
      if (action == 'accept') {
        createdOrderId = await _service.acceptPurchase(widget.id);

        if (mounted) {
          _notify('Đã chấp nhận yêu cầu mua.');
        }
      } else if (action == 'reject') {
        await _service.rejectPurchase(widget.id);

        if (mounted) {
          _notify('Đã từ chối yêu cầu mua.');
        }
      } else {
        await _service.withdrawPurchase(widget.id);

        if (mounted) {
          _notify('Đã rút yêu cầu mua.');
        }
      }
    });

    if (mounted && createdOrderId != null) {
      await _openOrder(createdOrderId!);
    }
  }

  Future<void> _confirmCompletion() async {
    if (_busy) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Xác nhận đã nhận hàng?',
      message:
          'Bạn có chắc chắn đã nhận được hàng và muốn hoàn thành đơn hàng này không?',
      confirmText: 'Xác nhận',
    );

    if (!confirmed || !mounted) return;

    await _execute(() async {
      await _service.confirmCompletion(widget.id);

      if (mounted) {
        _notify('Đã xác nhận hoàn thành đơn hàng.');
      }
    });
  }

  Future<String?> _askCancelReason() async {
    final formKey = GlobalKey<FormState>();
    String reason = '';

    return showDialog<String>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          title: const Text('Hủy đơn hàng'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Vui lòng nhập lý do hủy đơn.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    maxLines: 4,
                    maxLength: 2000,
                    onChanged: (value) {
                      reason = value.trim();
                    },
                    decoration: const InputDecoration(
                      labelText: 'Lý do hủy',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      if (value?.trim().isEmpty ?? true) {
                        return 'Vui lòng nhập lý do.';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Quay lại', maxLines: 1),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.dangerText,
                    ),
                    onPressed: () {
                      if (formKey.currentState!.validate()) {
                        Navigator.pop(dialogContext, reason);
                      }
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Hủy đơn', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _cancelOrder() async {
    if (_busy) return;

    final reason = await _askCancelReason();

    if (reason == null || !mounted) return;

    await _execute(() async {
      final message = await _service.cancelOrder(widget.id, reason);

      if (mounted) {
        _notify(message);
      }
    });
  }

  Future<void> _openReturnForm() async {
    if (_busy) return;

    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ReturnFormScreen(orderId: widget.id)),
    );

    if (mounted) {
      await _load();
    }
  }

  String _effectiveStatus(TransactionRecord record) {
    if (widget.isOrder) {
      if (_hasCancellationPending(record)) {
        return 'CANCEL_PENDING';
      }
      return record.status;
    }
    if (record.status == 'ACCEPTED') {
      if (_hasCancellationPending(_linkedOrder)) {
        return 'CANCEL_PENDING';
      }
      final orderStatus = _linkedOrder?.status ?? record.text('orderStatus');
      if (orderStatus != null && orderStatus.isNotEmpty) {
        return orderStatus;
      }
      if (record.text('cancelCode') == 'PAYMENT_EXPIRED') {
        return 'CANCELED';
      }
    }
    return record.status;
  }

  bool _isBuyerRole(TransactionRecord record, int? currentUserId) {
    final role = record.text('roleInOrder');
    if (role == 'BUYER') return true;
    if (role == 'SELLER') return false;
    final buyerId = (record.object('buyer')['id'] as num?)?.toInt();
    return currentUserId != null && currentUserId == buyerId;
  }

  bool _isSellerRole(TransactionRecord record, int? currentUserId) {
    final role = record.text('roleInOrder');
    if (role == 'SELLER') return true;
    if (role == 'BUYER') return false;
    final sellerId = (record.object('seller')['id'] as num?)?.toInt();
    return currentUserId != null && currentUserId == sellerId;
  }

  static const Set<String> _activeReturnStatuses = {
    'PENDING_SELLER_RESPONSE',
    'PENDING',
    'AWAITING_HANDOVER',
    'RETURNING',
  };

  String? _activeReturnStatus(TransactionRecord record) {
    if (!widget.isOrder) return null;
    if (record.status == 'RETURNED' || record.status == 'CANCELED') {
      return null;
    }
    final returnStatus = _returnRequest?.status;
    if (returnStatus != null && _activeReturnStatuses.contains(returnStatus)) {
      return returnStatus;
    }
    return null;
  }

  String _bannerTitle(TransactionRecord record) {
    final activeReturn = _activeReturnStatus(record);
    if (activeReturn != null) {
      return switch (activeReturn) {
        'PENDING_SELLER_RESPONSE' => 'Trả hàng · Chờ người bán phản hồi',
        'PENDING' => 'Trả hàng · Chờ ADMIN xử lý',
        'AWAITING_HANDOVER' => 'Chờ bàn giao hàng trả',
        'RETURNING' => 'Đang chuyển hoàn hàng trả',
        _ => returnStatusLabel(activeReturn),
      };
    }
    return transactionStatusLabel(_effectiveStatus(record));
  }

  Color _bannerColor(TransactionRecord record) {
    final activeReturn = _activeReturnStatus(record);
    if (activeReturn != null) {
      return switch (activeReturn) {
        'RETURNING' => AppColors.infoText,
        _ => AppColors.warningBanner,
      };
    }
    return switch (_effectiveStatus(record)) {
      'COMPLETED' || 'DELIVERED' || 'ACCEPTED' => AppColors.primary,
      'IN_TRANSIT' || 'PENDING_PICKUP' => AppColors.infoText,
      'CANCEL_PENDING' ||
      'PENDING_PAYMENT' ||
      'PENDING' ||
      'RETURNED' => AppColors.warningBanner,
      'CANCELED' || 'REJECTED' => AppColors.dangerText,
      _ => AppColors.neutralText,
    };
  }

  IconData _bannerIcon(TransactionRecord record) {
    final activeReturn = _activeReturnStatus(record);
    if (activeReturn != null) {
      return switch (activeReturn) {
        'RETURNING' => Icons.local_shipping_outlined,
        _ => Icons.assignment_return_outlined,
      };
    }
    return switch (_effectiveStatus(record)) {
      'COMPLETED' || 'ACCEPTED' => Icons.check_circle_outline,
      'DELIVERED' => Icons.inventory_2_outlined,
      'IN_TRANSIT' => Icons.local_shipping_outlined,
      'CANCEL_PENDING' => Icons.undo_outlined,
      'PENDING_PAYMENT' => Icons.account_balance_wallet_outlined,
      'PENDING_PICKUP' || 'PENDING' => Icons.schedule_outlined,
      'CANCELED' || 'REJECTED' => Icons.cancel_outlined,
      'RETURNED' => Icons.assignment_return_outlined,
      _ => Icons.info_outline,
    };
  }

  String _bannerSubtitle(
    TransactionRecord record, {
    required bool isBuyer,
    required bool isSeller,
  }) {
    final status = _effectiveStatus(record);
    final roleInOrder = _resolveRoleInOrder(
      isBuyer: isBuyer,
      isSeller: isSeller,
    );

    if (status == 'CANCEL_PENDING') {
      final orderSource = widget.isOrder ? record : _linkedOrder;
      final timeline = orderSource?.objects('shippingTimeline') ?? const [];
      final hasDeliveryFailed = timeline.any(
        (e) => e['eventType'] == 'DELIVERY_FAILED',
      );
      if (hasDeliveryFailed) {
        return 'Giao hàng thất bại. Đang chờ hàng được chuyển hoàn về người bán.';
      }
      String? cancelActor;
      for (final e in timeline) {
        if (e['eventType'] == 'CANCEL_REQUESTED') {
          cancelActor = (e['actorType'] as String?)?.trim().toUpperCase();
        }
      }
      if (cancelActor == 'SYSTEM') {
        return 'Đơn hàng đang được chuyển hoàn về người bán theo xử lý của hệ thống.';
      }
      return 'Đã yêu cầu hủy. Đang chờ hàng được chuyển hoàn về người bán.';
    }

    if (widget.isOrder) {
      final activeReturn = _activeReturnStatus(record);
      if (activeReturn != null && _returnRequest != null) {
        final req = _returnRequest!;
        if (activeReturn == 'PENDING_SELLER_RESPONSE') {
          final dl = req.text('sellerResponseDeadline');
          if (dl != null && dl.isNotEmpty) {
            return isSeller
                ? 'Vui lòng phản hồi yêu cầu trả hàng trước ${formatTransactionDate(dl)}.'
                : 'Đang chờ người bán phản hồi trước ${formatTransactionDate(dl)}.';
          }
          return 'Yêu cầu trả hàng #${req.id} đang chờ người bán phản hồi.';
        }
        if (activeReturn == 'PENDING') {
          final respondedAt = req.text('sellerRespondedAt');
          if (respondedAt != null && respondedAt.isNotEmpty) {
            return 'Chuyển quản trị viên xét duyệt lúc ${formatTransactionDate(respondedAt)}.';
          }
          final createdAt = req.text('createdAt');
          if (createdAt != null && createdAt.isNotEmpty) {
            return 'Yêu cầu lúc ${formatTransactionDate(createdAt)} · Đang chờ quản trị viên xét duyệt.';
          }
          return 'Yêu cầu trả hàng #${req.id} đang chờ quản trị viên xét duyệt.';
        }
        if (activeReturn == 'AWAITING_HANDOVER') {
          final dl = req.text('returnDeadline');
          if (dl != null && dl.isNotEmpty) {
            return isBuyer
                ? 'Vui lòng bàn giao hàng trả trước ${formatTransactionDate(dl)}.'
                : 'Chờ người mua bàn giao hàng trả trước ${formatTransactionDate(dl)}.';
          }
          return 'Yêu cầu trả hàng #${req.id} đã được duyệt, chờ bàn giao hàng trả.';
        }
        if (activeReturn == 'RETURNING') {
          final handedOverAt = req.text('handedOverAt');
          if (handedOverAt != null && handedOverAt.isNotEmpty) {
            return 'Đã bàn giao hàng trả lúc ${formatTransactionDate(handedOverAt)} · Đang chuyển hoàn về người bán.';
          }
          return 'Hàng trả đang được chuyển hoàn về người bán.';
        }
      }

      if (status == 'CANCELED') {
        final cancelLabel = _resolvedCancelCodeLabel(
          record.text('cancelCode'),
          roleInOrder: roleInOrder,
        );
        return cancelLabel.isNotEmpty ? cancelLabel : 'Đơn hàng đã bị hủy.';
      }
      if (status == 'PENDING_PAYMENT') {
        final exp = record.text('paymentExpiresAt');
        if (exp != null && exp.isNotEmpty) {
          return isSeller
              ? 'Đang chờ người mua thanh toán VNPay trước ${formatTransactionDate(exp)}.'
              : 'Hoàn tất thanh toán VNPay trước ${formatTransactionDate(exp)}.';
        }
      }
      if (status == 'PENDING_PICKUP') {
        final dl = record.text('pickupDeadline');
        if (dl != null && dl.isNotEmpty) {
          return isSeller
              ? 'Hạn bàn giao vận chuyển: ${formatTransactionDate(dl)}.'
              : 'Người bán cần bàn giao hàng trước ${formatTransactionDate(dl)}.';
        }
      }
      if (status == 'IN_TRANSIT') {
        final pickedUpAt = record.text('pickedUpAt');
        if (pickedUpAt != null && pickedUpAt.isNotEmpty) {
          return 'Đã lấy hàng lúc ${formatTransactionDate(pickedUpAt)} · Đơn hàng #${record.id} · ${paymentMethodShortLabel(record.text('paymentMethod'))}';
        }
      }
      if (status == 'DELIVERED') {
        final deliveredAt = record.text('deliveredAt');
        if (deliveredAt != null && deliveredAt.isNotEmpty) {
          return 'Đã giao hàng lúc ${formatTransactionDate(deliveredAt)} · Đơn hàng #${record.id} · ${paymentMethodShortLabel(record.text('paymentMethod'))}';
        }
      }
      if (status == 'RETURNED') {
        final returnedAt = _returnRequest?.text('returnedAt');
        if (returnedAt != null && returnedAt.isNotEmpty) {
          return 'Hoàn tất trả hàng lúc ${formatTransactionDate(returnedAt)} · Đơn hàng #${record.id} · ${paymentMethodShortLabel(record.text('paymentMethod'))}';
        }
      }
      if (status == 'COMPLETED') {
        if (isSeller) {
          final settled = record.text('codSettledAt');
          if (settled != null && settled.isNotEmpty) {
            return 'Đã quyết toán lúc ${formatTransactionDate(settled)}.';
          }
        }
        final completedAt = record.text('completedAt');
        if (completedAt != null && completedAt.isNotEmpty) {
          return 'Đơn hàng đã hoàn thành lúc ${formatTransactionDate(completedAt)}.';
        }
        return 'Đơn hàng đã hoàn thành.';
      }
      return 'Đơn hàng #${record.id} · ${paymentMethodShortLabel(record.text('paymentMethod'))}';
    } else {
      if (status == 'CANCELED') {
        final linkedCancel = _resolvedCancelCodeLabel(
          _linkedOrder?.text('cancelCode') ?? record.text('cancelCode'),
          roleInOrder: roleInOrder,
        );
        if (linkedCancel.isNotEmpty) {
          return 'Đơn hàng liên kết đã bị hủy: $linkedCancel.';
        }
        return 'Đơn hàng liên kết đã bị hủy.';
      }
      final exp = record.text('expiresAt');
      if (status == 'PENDING' && exp != null && exp.isNotEmpty) {
        return 'Hạn phản hồi: ${formatTransactionDate(exp)}.';
      }
      return paymentMethodLabel(record.text('paymentMethod'));
    }
  }

  Widget _statusBanner(
    TransactionRecord record, {
    required bool isBuyer,
    required bool isSeller,
  }) {
    final effectiveStatus = _effectiveStatus(record);
    final rawCancelCode = widget.isOrder
        ? record.text('cancelCode')
        : (_linkedOrder?.text('cancelCode') ?? record.text('cancelCode'));
    final rawCancelReason = widget.isOrder
        ? record.text('cancelReason')
        : (_linkedOrder?.text('cancelReason') ?? record.text('cancelReason'));
    final showCancelReason =
        effectiveStatus == 'CANCELED' &&
        _shouldShowCancelReason(rawCancelCode, rawCancelReason);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _bannerColor(record),
        borderRadius: AppRadius.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_bannerIcon(record), color: Colors.white, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _bannerTitle(record),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _bannerSubtitle(record, isBuyer: isBuyer, isSeller: isSeller),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (showCancelReason) ...[
            const SizedBox(height: 4),
            Text(
              'Lý do: ${rawCancelReason!.trim()}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Thanh tiến trình ngang (Order Stepper) cho đơn hàng
  Widget _orderStepper(TransactionRecord record) {
    final status = record.status;
    final isOnline = record.paymentMethod == 'ONLINE';

    if (status == 'CANCELED') {
      return const SizedBox.shrink();
    }

    if (status == 'RETURNED') {
      return const RevoSectionCard(
        backgroundColor: AppColors.warningBg,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.assignment_return_outlined,
              size: 20,
              color: AppColors.warningText,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Đơn hàng đã hoàn tất trả hàng',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.warningText,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final activeReturn = _activeReturnStatus(record);
    if (activeReturn != null) {
      const returnSteps = [
        'Yêu cầu trả',
        'Chờ bàn giao',
        'Chuyển hoàn',
        'Đã trả hàng',
      ];
      final int returnActiveIndex = switch (activeReturn) {
        'PENDING_SELLER_RESPONSE' || 'PENDING' => 0,
        'AWAITING_HANDOVER' => 1,
        'RETURNING' => 2,
        _ => 0,
      };
      return RevoSectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < returnSteps.length; i++)
              Expanded(
                child: _stepperNode(
                  index: i,
                  total: returnSteps.length,
                  label: returnSteps[i],
                  done: i < returnActiveIndex,
                  active: i == returnActiveIndex,
                  prevDone: i > 0 && (i - 1) < returnActiveIndex,
                ),
              ),
          ],
        ),
      );
    }

    final steps = isOnline
        ? const ['Thanh toán', 'Lấy hàng', 'Đang giao', 'Đã giao', 'Hoàn thành']
        : const ['Lấy hàng', 'Đang giao', 'Đã giao', 'Hoàn thành'];

    final int activeIndex = isOnline
        ? switch (status) {
            'PENDING_PAYMENT' => 0,
            'PENDING_PICKUP' => 1,
            'IN_TRANSIT' => 2,
            'DELIVERED' => 3,
            'COMPLETED' => 5, // Tất cả đều done
            _ => 0,
          }
        : switch (status) {
            'PENDING_PICKUP' => 0,
            'IN_TRANSIT' => 1,
            'DELIVERED' => 2,
            'COMPLETED' => 4, // Tất cả đều done
            _ => 0,
          };

    return RevoSectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < steps.length; i++)
            Expanded(
              child: _stepperNode(
                index: i,
                total: steps.length,
                label: steps[i],
                done: i < activeIndex,
                active: i == activeIndex,
                prevDone: i > 0 && (i - 1) < activeIndex,
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepperNode({
    required int index,
    required int total,
    required String label,
    required bool done,
    required bool active,
    required bool prevDone,
  }) {
    final leftLineColor = prevDone ? AppColors.primary : AppColors.borderStrong;
    final rightLineColor = done ? AppColors.primary : AppColors.borderStrong;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 24,
          child: Row(
            children: [
              Expanded(
                child: index == 0
                    ? const SizedBox.shrink()
                    : Container(height: 2, color: leftLineColor),
              ),
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AppColors.primary : AppColors.surface,
                  border: Border.all(
                    color: done || active
                        ? AppColors.primary
                        : AppColors.borderStrong,
                    width: active ? 2.4 : 2,
                  ),
                ),
                alignment: Alignment.center,
                child: done
                    ? const Icon(Icons.check, size: 13, color: Colors.white)
                    : Text(
                        '${index + 1}',
                        style: AppTheme.tabularStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
                      ),
              ),
              Expanded(
                child: index == total - 1
                    ? const SizedBox.shrink()
                    : Container(height: 2, color: rightLineColor),
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              height: 1.2,
              fontWeight: active
                  ? FontWeight.w700
                  : done
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: active
                  ? AppColors.textPrimary
                  : done
                  ? AppColors.textSecondary
                  : AppColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _kvRow(String label, String? value, {bool tabular = false}) {
    if (value == null || value.trim().isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: tabular
                  ? AppTheme.tabularStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    )
                  : const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateRow(TransactionRecord record, String key, String label) {
    final value = record.text(key);
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return _kvRow(label, formatTransactionDate(value), tabular: true);
  }

  Widget _productAndCounterpartyCard({
    required TransactionRecord record,
    required bool isBuyer,
    required bool isSeller,
    required int? counterpartyId,
    required String counterpartyName,
    required bool canChatCounterparty,
  }) {
    final directThumb = record.object('listing')['thumbnailUrl'] as String?;
    final thumbUrl = (directThumb != null && directThumb.trim().isNotEmpty)
        ? directThumb
        : ListingThumbnailCache.getCached(record.listingId);
    final showPurchasedChip =
        widget.isOrder &&
        const {
          'PENDING_PICKUP',
          'IN_TRANSIT',
          'DELIVERED',
          'COMPLETED',
        }.contains(_effectiveStatus(record));

    return RevoSectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _busy ? null : () => _openListing(record),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: AppRadius.innerBorder,
                  child: SizedBox(
                    width: showPurchasedChip ? 72 : 56,
                    height: showPurchasedChip ? 72 : 56,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (thumbUrl != null && thumbUrl.trim().isNotEmpty)
                          ListingPhoto(
                            url: thumbUrl,
                            onImageError: () async {
                              final lid = record.listingId;
                              if (lid == null) return;
                              final refreshed =
                                  await ListingThumbnailCache.refreshAfterImageError(
                                    lid,
                                    thumbUrl,
                                  );
                              if (refreshed && mounted) {
                                setState(() {});
                              }
                            },
                          )
                        else
                          const ColoredBox(
                            color: AppColors.primarySoft,
                            child: Icon(
                              Icons.inventory_2_outlined,
                              size: 24,
                              color: AppColors.primary,
                            ),
                          ),
                        if (showPurchasedChip)
                          Positioned(
                            left: 3,
                            right: 3,
                            top: 3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.92,
                                ),
                                borderRadius: AppRadius.pillBorder,
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Đã hết hàng',
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.listingTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        record.listingAccessible
                            ? 'Xem bài đăng ›'
                            : 'Bài đăng không tồn tại',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: record.listingAccessible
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

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 11),
            child: Divider(height: 1),
          ),

          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _buildCounterpartyInfo(
                  record: record,
                  isBuyer: isBuyer,
                  isSeller: isSeller,
                  counterpartyId: counterpartyId,
                  counterpartyName: counterpartyName,
                ),
              ),
              if (canChatCounterparty && counterpartyId != null) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: _busy
                      ? null
                      : () => _openChat(
                          counterpartyId: counterpartyId,
                          name: counterpartyName,
                        ),
                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                  label: const Text('Nhắn tin'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCounterpartyInfo({
    required TransactionRecord record,
    required bool isBuyer,
    required bool isSeller,
    required int? counterpartyId,
    required String counterpartyName,
  }) {
    if (!isBuyer && !isSeller) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kvRow('Người mua', record.buyerName),
          _kvRow('Người bán', record.sellerName),
        ],
      );
    }

    final reputation = _counterpartyReputation;
    ReputationTier? partnerTier;
    String? partnerSummary;

    if (reputation != null) {
      if (isBuyer) {
        final seller = reputation.seller;
        partnerTier = resolveRoleTier(
          seller.fulfillmentRate,
          seller.denominator,
          roleLabel: 'bán',
        );
        partnerSummary =
            'Giao thành công ${formatReputationRate(seller.fulfillmentRate)} '
            '(${seller.denominator} đơn bán)';
      } else {
        final buyer = reputation.buyer;
        partnerTier = resolveRoleTier(
          buyer.receiveRate,
          buyer.denominator,
          roleLabel: 'mua',
        );
        final failSuffix = buyer.deliveryFailedCount > 0
            ? ' · ${buyer.deliveryFailedCount} giao thất bại'
            : '';
        partnerSummary =
            'Nhận hàng ${formatReputationRate(buyer.receiveRate)} '
            '(${buyer.denominator} đơn mua)$failSuffix';
      }
    }

    final infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              isBuyer ? 'Người bán' : 'Người mua',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
            if (counterpartyId != null) ...[
              const Text(
                ' · ',
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
              const Text(
                'Xem hồ sơ ›',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              counterpartyName.isEmpty ? '—' : counterpartyName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (partnerTier != null)
              StatusBadge(
                label: partnerTier.label,
                tone: partnerTier.tone,
                showDot: false,
                fontSize: 10,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              ),
          ],
        ),
        if (partnerSummary != null) ...[
          const SizedBox(height: 3),
          Text(
            partnerSummary,
            style: AppTheme.tabularStyle(
              fontSize: 11.5,
              color: partnerTier?.tone == StatusTone.danger
                  ? AppColors.dangerText
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );

    if (counterpartyId == null) return infoColumn;

    return InkWell(
      onTap: _busy ? null : () => _openCounterpartyProfile(counterpartyId),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: infoColumn,
      ),
    );
  }

  Widget _deliveryCard(TransactionRecord record, {required bool isSeller}) {
    final delivery = record.deliveryContact;
    final rawAddressLine = (delivery['deliveryAddressLine'] as String?)?.trim();
    final ward = (delivery['deliveryWard'] as String?)?.trim();
    final province = (delivery['deliveryProvince'] as String?)?.trim();

    final areaText = [
      ward,
      province,
    ].whereType<String>().where((value) => value.isNotEmpty).join(', ');

    final fullAddress = [
      if (!isSeller) rawAddressLine,
      ward,
      province,
    ].whereType<String>().where((value) => value.isNotEmpty).join(', ');

    return RevoSectionCard(
      title: isSeller ? 'Thông tin giao hàng' : 'Địa chỉ nhận hàng',
      icon: Icons.location_on_outlined,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _kvRow('Người nhận', delivery['recipientName'] as String?),
          _kvRow(
            'Số điện thoại',
            delivery['recipientPhone'] as String?,
            tabular: true,
          ),
          if (isSeller) ...[
            _kvRow('Khu vực giao', areaText),
          ] else
            _kvRow('Địa chỉ', fullAddress),
        ],
      ),
    );
  }

  Widget _purchaseReceiptCard(
    TransactionRecord record, {
    required bool isSeller,
  }) {
    final offeredPrice = record.number('offeredPrice');
    final shippingFee = record.number('shippingFee');
    final totalAmount = record.number('totalAmount');
    final estimatedFee = record.number('estimatedPlatformFeeAmount');
    final estimatedPayout = record.number('estimatedSellerPayoutAmount');
    final method = record.text('paymentMethod');
    final isOnline = method == 'ONLINE';

    return RevoSectionCard(
      title: isSeller
          ? 'Chi tiết đề nghị & dự tính nhận'
          : 'Chi tiết yêu cầu mua',
      icon: Icons.receipt_long_outlined,
      accentTop: true,
      trailing: StatusBadge(
        label: paymentMethodShortLabel(method),
        tone: isOnline ? StatusTone.info : StatusTone.neutral,
        showDot: false,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (offeredPrice != null)
            ReceiptRow(label: 'Giá đề xuất', value: formatPrice(offeredPrice)),
          if (!isSeller && shippingFee != null)
            ReceiptRow(label: 'Phí giao hàng', value: formatPrice(shippingFee)),
          if (isSeller && estimatedFee != null)
            ReceiptRow(
              label: 'Phí sàn dự tính',
              value: '−${formatPrice(estimatedFee)}',
              valueColor: AppColors.dangerText,
            ),
          const ReceiptDivider(),
          if (isSeller && estimatedPayout != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: AppRadius.innerBorder,
                border: Border.all(color: AppColors.successBorder, width: 1.2),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Thực nhận dự tính',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatPrice(estimatedPayout),
                    style: AppTheme.tabularStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            )
          else if (totalAmount != null)
            ReceiptRow(
              label: 'Tổng thanh toán',
              value: formatPrice(totalAmount),
              emphasize: true,
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          _kvRow('Phương thức', paymentMethodLabel(method)),
          _dateRow(record, 'createdAt', 'Ngày gửi'),
          _dateRow(record, 'expiresAt', 'Hạn phản hồi'),
          _dateRow(record, 'respondedAt', 'Ngày phản hồi'),
          _kvRow('Ghi chú', record.text('note')),
        ],
      ),
    );
  }

  // Góc nhìn Người mua: chỉ hiển thị thông tin thanh toán của người mua,
  // không hiển thị phí sàn hay tiền thực nhận của người bán.
  Widget _buyerPaymentCard(TransactionRecord record) {
    final method = record.text('paymentMethod') ?? 'COD';
    final isOnline = method == 'ONLINE';
    final transactionPrice = record.number('transactionPrice');
    final shippingFee = record.number('shippingFee');
    final codAmount = record.number('codAmount');
    final codStatus = record.text('codStatus') ?? '';

    return RevoSectionCard(
      title: 'Chi tiết thanh toán',
      icon: Icons.receipt_long_outlined,
      trailing: StatusBadge(
        label: paymentMethodShortLabel(method),
        tone: isOnline ? StatusTone.info : StatusTone.neutral,
        showDot: false,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (transactionPrice != null)
            ReceiptRow(
              label: 'Giá sản phẩm',
              value: formatPrice(transactionPrice),
            ),
          if (shippingFee != null)
            ReceiptRow(label: 'Phí giao hàng', value: formatPrice(shippingFee)),
          if (codAmount != null) ...[
            const ReceiptDivider(),
            ReceiptRow(
              label: 'Tổng tiền cần thanh toán',
              value: formatPrice(codAmount),
              emphasize: true,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          if (codStatus.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Trạng thái thanh toán',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: StatusBadge.fromStatus(
                    codStatus,
                    label: record.codLabel,
                    showDot: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          _kvRow('Phương thức', paymentMethodLabel(method)),
          _dateRow(record, 'paymentExpiresAt', 'Hạn thanh toán'),
          _dateRow(record, 'codCollectedAt', 'Thời điểm thanh toán'),
          _dateRow(record, 'codRefundedAt', 'Hoàn tiền lúc'),
        ],
      ),
    );
  }

  // Góc nhìn Người bán: đối soát giá giao dịch, phí sàn, thực nhận người bán,
  // hạn bàn giao vận chuyển và trạng thái quyết toán.
  Widget _sellerSettlementCard(TransactionRecord record) {
    final method = record.text('paymentMethod') ?? 'COD';
    final transactionPrice = record.number('transactionPrice');
    final feeRate = record.decimal('platformFeeRate');
    final feeAmount = record.number('platformFeeAmount');
    final sellerPayout = record.number('sellerPayoutAmount');
    final codStatus = record.text('codStatus') ?? '';

    final feeTitle = feeRate == null
        ? 'Phí sàn Revo'
        : 'Phí sàn Revo (${formatRatePercent(feeRate)})';

    final bool isFeeCapped =
        feeAmount != null &&
        feeAmount == 150000 &&
        transactionPrice != null &&
        feeRate != null &&
        (transactionPrice * feeRate / 100.0).round() > 150000;

    return RevoSectionCard(
      title: 'Đối soát tiền người bán',
      icon: Icons.receipt_long_outlined,
      accentTop: true,
      trailing: codStatus.isNotEmpty
          ? StatusBadge.fromStatus(
              codStatus,
              label: record.codLabel,
              showDot: false,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (transactionPrice != null)
            ReceiptRow(
              label: 'Giá giao dịch',
              value: formatPrice(transactionPrice),
            ),
          if (feeAmount != null)
            ReceiptRow(
              label: feeTitle,
              value: '−${formatPrice(feeAmount)}',
              valueColor: AppColors.dangerText,
              badge: isFeeCapped
                  ? const StatusBadge(
                      label: 'Trần 150.000 đ',
                      tone: StatusTone.success,
                      showDot: false,
                      fontSize: 10,
                      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    )
                  : null,
            ),
          if (sellerPayout != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: AppRadius.innerBorder,
                border: Border.all(color: AppColors.successBorder, width: 1.5),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Thực nhận của bạn',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatPrice(sellerPayout),
                    style: AppTheme.tabularStyle(
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          if (codStatus.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Trạng thái quyết toán',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: StatusBadge.fromStatus(
                    codStatus,
                    label: record.codLabel,
                    showDot: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          _kvRow('Phương thức', paymentMethodLabel(method)),
          _dateRow(record, 'pickupDeadline', 'Hạn bàn giao vận chuyển'),
          _dateRow(record, 'codCollectedAt', 'Thời điểm thu tiền'),
          _dateRow(record, 'codSettledAt', 'Quyết toán lúc'),
          _dateRow(record, 'codRefundedAt', 'Hoàn tiền lúc'),
        ],
      ),
    );
  }

  Widget _shippingTimelineCard(
    TransactionRecord record, {
    required String? roleInOrder,
  }) {
    final rawEvents = record.objects('shippingTimeline');
    // Sắp xếp mới nhất lên trên nếu danh sách đang tăng dần theo thời gian
    final events = List<Map<String, dynamic>>.from(rawEvents);
    if (events.length > 1) {
      final firstDate = DateTime.tryParse(
        events.first['recordedAt'] as String? ?? '',
      );
      final lastDate = DateTime.tryParse(
        events.last['recordedAt'] as String? ?? '',
      );
      if (firstDate != null &&
          lastDate != null &&
          firstDate.isBefore(lastDate)) {
        final reversed = events.reversed.toList();
        events
          ..clear()
          ..addAll(reversed);
      }
    }

    final rawCancelCode = record.text('cancelCode');
    final cancelCode = _resolvedCancelCodeLabel(
      rawCancelCode,
      roleInOrder: roleInOrder,
    );
    final rawCancelReason = record.text('cancelReason');

    return RevoSectionCard(
      title: 'Tiến trình giao vận',
      icon: Icons.timeline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dateRow(record, 'createdAt', 'Ngày tạo đơn'),
          _dateRow(record, 'paymentExpiresAt', 'Hạn thanh toán'),
          _dateRow(record, 'pickedUpAt', 'Đã bàn giao'),
          _dateRow(record, 'deliveredAt', 'Đã giao hàng'),
          _dateRow(record, 'completedAt', 'Hoàn thành'),
          _dateRow(record, 'canceledAt', 'Đã hủy lúc'),
          if (cancelCode.isNotEmpty) _kvRow('Phân loại hủy', cancelCode),
          if (_shouldShowCancelReason(rawCancelCode, rawCancelReason))
            _kvRow('Lý do hủy', rawCancelReason),

          if (events.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            for (int i = 0; i < events.length; i++)
              _verticalTimelineItem(
                title: _resolvedEventLabel(
                  events[i]['eventType'] as String? ?? '',
                  actorType: events[i]['actorType'] as String?,
                  roleInOrder: roleInOrder,
                ),
                actualAt: formatTransactionDate(
                  events[i]['actualAt'] as String?,
                ),
                recordedAt: formatTransactionDate(
                  events[i]['recordedAt'] as String?,
                ),
                isLatest: i == 0,
                isLast: i == events.length - 1,
              ),
          ],
        ],
      ),
    );
  }

  Widget _verticalTimelineItem({
    required String title,
    required String actualAt,
    required String recordedAt,
    required bool isLatest,
    required bool isLast,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isLatest
                        ? AppColors.primary
                        : const Color(0xFFB8C8C0),
                    boxShadow: isLatest
                        ? const [
                            BoxShadow(
                              color: AppColors.primarySoft,
                              spreadRadius: 3,
                            ),
                          ]
                        : null,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.only(top: 3),
                      color: AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isLatest ? FontWeight.w700 : FontWeight.w600,
                      color: isLatest
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Thực tế: $actualAt · Ghi nhận: $recordedAt',
                    style: AppTheme.tabularStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _evidenceGallery(List<String> images) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final url in images)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              showDialog<void>(
                context: context,
                useRootNavigator: false,
                builder: (dialogContext) {
                  return Dialog(
                    child: SizedBox(
                      height: 360,
                      child: InteractiveViewer(
                        child: ListingPhoto(url: url, fit: BoxFit.contain),
                      ),
                    ),
                  );
                },
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 82,
                height: 82,
                child: ListingPhoto(url: url),
              ),
            ),
          ),
      ],
    );
  }

  Widget _returnInfoCard(TransactionRecord request, {required bool isSeller}) {
    final images = request.strings('evidenceImages');
    final evidenceVideoUrl = request.text('evidenceVideoUrl');
    final sellerAction = request.text('sellerResponseAction');
    final sellerResponse = request.text('sellerResponse');
    final sellerEvidenceImages = request.strings('sellerEvidenceImages');
    final sellerEvidenceVideoUrl = request.text('sellerEvidenceVideoUrl');
    final canSellerRespond = isSeller && request.flag('canSellerRespond');

    return RevoSectionCard(
      title: 'Yêu cầu trả hàng',
      icon: Icons.assignment_return_outlined,
      trailing: StatusBadge.fromStatus(
        request.status,
        label: returnStatusLabel(request.status),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _kvRow('Mã yêu cầu', '#${request.id}', tabular: true),
          _kvRow('Lý do người mua', request.text('reason')),
          _dateRow(request, 'createdAt', 'Ngày yêu cầu'),
          if (request.status == 'PENDING_SELLER_RESPONSE')
            _dateRow(request, 'sellerResponseDeadline', 'Hạn phản hồi (24h)'),
          _dateRow(request, 'processedAt', 'Ngày duyệt'),
          _kvRow('Phản hồi ADMIN', request.text('adminReason')),
          _dateRow(request, 'returnDeadline', 'Hạn bàn giao trả'),
          _dateRow(request, 'handedOverAt', 'Đã bàn giao trả'),
          _dateRow(request, 'returnedAt', 'Đã hoàn tất trả hàng'),

          if (images.isNotEmpty ||
              (evidenceVideoUrl != null && evidenceVideoUrl.isNotEmpty)) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            const Text(
              'Bằng chứng của người mua',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (images.isNotEmpty) ...[
              const SizedBox(height: 8),
              _evidenceGallery(images),
            ],
            if (evidenceVideoUrl != null && evidenceVideoUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              VideoPreviewCard(
                videoUrl: evidenceVideoUrl,
                label: 'Video bằng chứng người mua',
                subtitle: 'Bấm để phát video (Presigned URL 30 phút)',
              ),
            ],
          ],

          if (sellerAction != null && sellerAction.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Phản hồi của người bán',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                StatusBadge(
                  label: sellerAction == 'AGREE'
                      ? 'Đồng ý nhận lại'
                      : 'Phản biện (chuyển ADMIN)',
                  tone: sellerAction == 'AGREE'
                      ? StatusTone.success
                      : StatusTone.warning,
                  showDot: false,
                  fontSize: 10.5,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _dateRow(request, 'sellerRespondedAt', 'Thời điểm phản hồi'),
            if (sellerResponse != null && sellerResponse.trim().isNotEmpty)
              _kvRow('Nội dung', sellerResponse),
            if (sellerEvidenceImages.isNotEmpty) ...[
              const SizedBox(height: 8),
              _evidenceGallery(sellerEvidenceImages),
            ],
            if (sellerEvidenceVideoUrl != null &&
                sellerEvidenceVideoUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              VideoPreviewCard(
                videoUrl: sellerEvidenceVideoUrl,
                label: 'Video phản biện người bán',
                subtitle: 'Bấm để phát video',
              ),
            ],
          ],

          if (canSellerRespond) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: AppRadius.innerBorder,
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.schedule_outlined,
                        size: 17,
                        color: AppColors.warningText,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Cần phản hồi trong 24 giờ',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warningText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Bạn có thể đồng ý nhận lại hàng hoặc gửi phản biện kèm bằng chứng để quản trị viên xét duyệt. Quá 24h hệ thống sẽ tự chuyển quản trị viên.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.warningText,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _openSellerReturnResponseSheet(request),
                    icon: const Icon(Icons.reply_outlined, size: 18),
                    label: const Text('Phản hồi yêu cầu trả hàng'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openOrderActionsSheet(
    List<({String label, IconData icon, bool danger, VoidCallback onTap})>
    actions,
  ) async {
    final chosenIndex = await showModalBottomSheet<int>(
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
                    'Thao tác khác',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                for (int i = 0; i < actions.length; i++)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: Icon(
                      actions[i].icon,
                      color: actions[i].danger
                          ? AppColors.dangerText
                          : AppColors.textPrimary,
                    ),
                    title: Text(
                      actions[i].label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: actions[i].danger
                            ? AppColors.dangerText
                            : AppColors.textPrimary,
                      ),
                    ),
                    onTap: () => Navigator.pop(sheetContext, i),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (chosenIndex != null && mounted) {
      actions[chosenIndex].onTap();
    }
  }

  Widget? _buildBottomBar(TransactionRecord? record) {
    if (record == null || _loading) return null;

    final currentUser = context.watch<AuthProvider>().user;
    final buyerId = (record.object('buyer')['id'] as num?)?.toInt();
    final sellerId = (record.object('seller')['id'] as num?)?.toInt();
    final isBuyer = _isBuyerRole(record, currentUser?.id);
    final isSeller = _isSellerRole(record, currentUser?.id);
    final counterpartyId = isBuyer ? sellerId : buyerId;
    final counterpartyName = isBuyer ? record.sellerName : record.buyerName;
    final canChatCounterparty =
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.emailVerified &&
        (isBuyer || isSeller) &&
        counterpartyId != null;

    // 1. Yêu cầu mua
    if (!widget.isOrder) {
      final canAccept = record.flag('canAccept');
      final canReject = record.flag('canReject');
      final canWithdraw = record.flag('canWithdraw');

      if (canAccept && canReject) {
        return StickyBottomBar(
          leading: canChatCounterparty
              ? SizedBox(
                  width: AppSpacing.buttonHeight,
                  height: AppSpacing.buttonHeight,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      side: const BorderSide(color: AppColors.borderStrong),
                      foregroundColor: AppColors.primary,
                    ),
                    onPressed: _busy
                        ? null
                        : () => _openChat(
                            counterpartyId: counterpartyId,
                            name: counterpartyName,
                          ),
                    child: const Icon(Icons.chat_bubble_outline, size: 20),
                  ),
                )
              : null,
          secondary: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.dangerText,
              side: const BorderSide(color: AppColors.dangerBorder),
            ),
            onPressed: _busy ? null : () => _purchaseAction('reject'),
            child: const Text('Từ chối'),
          ),
          primary: FilledButton(
            onPressed: _busy ? null : () => _purchaseAction('accept'),
            child: const Text('Chấp nhận'),
          ),
        );
      }

      if (canAccept || canReject || canWithdraw) {
        return StickyBottomBar(
          secondary: canChatCounterparty
              ? OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _openChat(
                          counterpartyId: counterpartyId,
                          name: counterpartyName,
                        ),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('Nhắn tin'),
                )
              : null,
          primary: canAccept
              ? FilledButton(
                  onPressed: _busy ? null : () => _purchaseAction('accept'),
                  child: const Text('Chấp nhận'),
                )
              : OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.dangerText,
                    side: const BorderSide(color: AppColors.dangerBorder),
                  ),
                  onPressed: _busy
                      ? null
                      : () =>
                            _purchaseAction(canReject ? 'reject' : 'withdraw'),
                  child: Text(canReject ? 'Từ chối yêu cầu' : 'Rút yêu cầu'),
                ),
        );
      }

      if (record.orderId != null) {
        return StickyBottomBar(
          secondary: canChatCounterparty
              ? OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _openChat(
                          counterpartyId: counterpartyId,
                          name: counterpartyName,
                        ),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('Nhắn tin'),
                )
              : null,
          primary: FilledButton.icon(
            onPressed: _busy ? null : () => _openOrder(record.orderId!),
            icon: const Icon(Icons.shopping_bag_outlined, size: 18),
            label: const Text('Xem đơn hàng'),
          ),
        );
      }

      if (canChatCounterparty) {
        return StickyBottomBar(
          primary: OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _openChat(
                    counterpartyId: counterpartyId,
                    name: counterpartyName,
                  ),
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: Text(isBuyer ? 'Nhắn tin người bán' : 'Nhắn tin người mua'),
          ),
        );
      }

      return null;
    }

    // 2. Đơn hàng
    final canPay = record.flag('canPay');
    final canConfirm = record.flag('canConfirmCompletion');
    final canReturn = record.flag('canRequestReturn');
    final canCancel =
        record.flag('canCancel') &&
        !(isSeller && record.status == 'PENDING_PAYMENT');
    final canSellerRespondReturn =
        isSeller && (_returnRequest?.flag('canSellerRespond') ?? false);
    final canFileComplaint =
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.emailVerified &&
        isBuyer;

    // Các thao tác phụ ngoài nút chính (Thanh toán VNPay / Xác nhận hoàn thành / Phản hồi trả hàng)
    final secondaryActions =
        <({String label, IconData icon, bool danger, VoidCallback onTap})>[
          if (canReturn)
            (
              label: 'Yêu cầu trả hàng',
              icon: Icons.assignment_return_outlined,
              danger: false,
              onTap: _openReturnForm,
            ),
          if (canCancel)
            (
              label: 'Hủy đơn hàng',
              icon: Icons.cancel_outlined,
              danger: true,
              onTap: _cancelOrder,
            ),
          if (canChatCounterparty)
            (
              label: isBuyer ? 'Nhắn tin người bán' : 'Nhắn tin người mua',
              icon: Icons.chat_bubble_outline,
              danger: false,
              onTap: () => _openChat(
                counterpartyId: counterpartyId,
                name: counterpartyName,
              ),
            ),
          if (canFileComplaint)
            (
              label: 'Khiếu nại đơn hàng',
              icon: Icons.flag_outlined,
              danger: true,
              onTap: () => _openComplaint(
                orderId: record.id,
                counterpartyId: counterpartyId,
                counterpartyName: counterpartyName,
              ),
            ),
        ];

    // Có nút chính nổi bật (VNPay, Xác nhận hoàn thành hoặc Phản hồi trả hàng 24h)
    if (canPay || canConfirm || canSellerRespondReturn) {
      final primaryBtn = canPay
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.warningBanner,
                foregroundColor: Colors.white,
              ),
              onPressed: _busy ? null : _payWithVnpay,
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
              label: const Text('Thanh toán VNPay'),
            )
          : canConfirm
          ? FilledButton.icon(
              onPressed: _busy ? null : _confirmCompletion,
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Xác nhận hoàn thành'),
            )
          : FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _openSellerReturnResponseSheet(_returnRequest!),
              icon: const Icon(Icons.reply_outlined, size: 18),
              label: const Text('Phản hồi trả hàng'),
            );

      return StickyBottomBar(
        leading: secondaryActions.isEmpty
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
                      : () => _openOrderActionsSheet(secondaryActions),
                  child: const Icon(Icons.more_horiz, size: 22),
                ),
              ),
        primary: primaryBtn,
      );
    }

    if (secondaryActions.isEmpty) return null;

    if (secondaryActions.length == 1) {
      final only = secondaryActions.first;
      return StickyBottomBar(
        primary: OutlinedButton.icon(
          style: only.danger
              ? OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerBorder),
                )
              : null,
          onPressed: _busy ? null : only.onTap,
          icon: Icon(only.icon, size: 18),
          label: Text(only.label),
        ),
      );
    }

    if (secondaryActions.length == 2) {
      final first = secondaryActions[0];
      final second = secondaryActions[1];
      return StickyBottomBar(
        secondaryFlex: 12,
        primaryFlex: 9,
        secondary: OutlinedButton.icon(
          style: first.danger
              ? OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerBorder),
                )
              : null,
          onPressed: _busy ? null : first.onTap,
          icon: Icon(first.icon, size: 17),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(first.label, maxLines: 1),
          ),
        ),
        primary: OutlinedButton.icon(
          style: second.danger
              ? OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerBorder),
                )
              : null,
          onPressed: _busy ? null : second.onTap,
          icon: Icon(second.icon, size: 17),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              second.label == 'Khiếu nại đơn hàng' ? 'Khiếu nại' : second.label,
              maxLines: 1,
            ),
          ),
        ),
      );
    }

    // Từ 3 thao tác phụ trở lên: 1 nút chính phụ + menu mở rộng
    final first = secondaryActions.first;
    final rest = secondaryActions.skip(1).toList();
    return StickyBottomBar(
      leading: SizedBox(
        width: AppSpacing.buttonHeight,
        height: AppSpacing.buttonHeight,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            side: const BorderSide(color: AppColors.borderStrong),
            foregroundColor: AppColors.textPrimary,
          ),
          onPressed: _busy ? null : () => _openOrderActionsSheet(rest),
          child: const Icon(Icons.more_horiz, size: 22),
        ),
      ),
      primary: OutlinedButton.icon(
        style: first.danger
            ? OutlinedButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                side: const BorderSide(color: AppColors.dangerBorder),
              )
            : null,
        onPressed: _busy ? null : first.onTap,
        icon: Icon(first.icon, size: 18),
        label: Text(first.label),
      ),
    );
  }

  Widget _content(TransactionRecord record) {
    final currentUser = context.watch<AuthProvider>().user;
    final buyerId = (record.object('buyer')['id'] as num?)?.toInt();
    final sellerId = (record.object('seller')['id'] as num?)?.toInt();
    final isBuyer = _isBuyerRole(record, currentUser?.id);
    final isSeller = _isSellerRole(record, currentUser?.id);
    final counterpartyId = isBuyer ? sellerId : buyerId;
    final counterpartyName = isBuyer ? record.sellerName : record.buyerName;
    final canChatCounterparty =
        currentUser != null &&
        !currentUser.isAdmin &&
        currentUser.emailVerified &&
        (isBuyer || isSeller) &&
        counterpartyId != null;

    return RefreshIndicator(
      onRefresh: _busy ? () async {} : _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _statusBanner(record, isBuyer: isBuyer, isSeller: isSeller),

          if (widget.isOrder && record.status != 'CANCELED') ...[
            const SizedBox(height: 12),
            _orderStepper(record),
          ],

          const SizedBox(height: 12),

          _productAndCounterpartyCard(
            record: record,
            isBuyer: isBuyer,
            isSeller: isSeller,
            counterpartyId: counterpartyId,
            counterpartyName: counterpartyName,
            canChatCounterparty: canChatCounterparty,
          ),

          const SizedBox(height: 12),

          _deliveryCard(record, isSeller: isSeller),

          const SizedBox(height: 12),

          if (widget.isOrder)
            isSeller ? _sellerSettlementCard(record) : _buyerPaymentCard(record)
          else
            _purchaseReceiptCard(record, isSeller: isSeller),

          if (widget.isOrder) ...[
            const SizedBox(height: 12),
            _shippingTimelineCard(
              record,
              roleInOrder: _resolveRoleInOrder(
                isBuyer: isBuyer,
                isSeller: isSeller,
              ),
            ),
          ],

          if (widget.isOrder && _returnRequest != null) ...[
            const SizedBox(height: 12),
            _returnInfoCard(_returnRequest!, isSeller: isSeller),
          ],

          if (widget.isOrder && _returnError != null) ...[
            const SizedBox(height: 12),
            RevoSectionCard(
              title: 'Yêu cầu trả hàng',
              icon: Icons.assignment_return_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _returnError!,
                    style: const TextStyle(
                      color: AppColors.dangerText,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: _busy ? null : _load,
                      child: const Text('Thử lại'),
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
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final record = _record;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.isOrder ? 'Đơn hàng #${widget.id}' : 'Chi tiết yêu cầu mua',
          ),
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
              : record == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 46,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error ?? 'Không tìm thấy giao dịch.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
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
              : _content(record),
        ),
        bottomNavigationBar: _buildBottomBar(record),
      ),
    );
  }
}

/// Bottom sheet `D01b` cho người bán phản hồi yêu cầu trả hàng trong 24h (`AGREE` hoặc `DISPUTE`).
class _SellerReturnResponseSheet extends StatefulWidget {
  final int orderId;
  final TransactionRecord returnRequest;
  final TransactionService service;

  const _SellerReturnResponseSheet({
    required this.orderId,
    required this.returnRequest,
    required this.service,
  });

  @override
  State<_SellerReturnResponseSheet> createState() =>
      _SellerReturnResponseSheetState();
}

class _SellerReturnResponseSheetState
    extends State<_SellerReturnResponseSheet> {
  static const int _maxImages = 5;

  final _picker = ImagePicker();
  final _videoService = VideoMediaService();
  final _responseController = TextEditingController();
  final List<XFile> _images = [];

  String _action = 'AGREE'; // 'AGREE' | 'DISPUTE'
  SelectedVideoData? _video;
  bool _busy = false;
  String? _error;
  String _progress = '';

  @override
  void dispose() {
    _responseController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_busy || _images.length >= _maxImages) return;
    try {
      final selected = await _picker.pickMultiImage();
      if (!mounted) return;
      for (final file in selected) {
        if (_images.length >= _maxImages) break;
        final size = await file.length();
        if (!mounted) return;
        if (size <= 0 || size > 3 * 1024 * 1024) {
          setState(() {
            _error = 'Ảnh ${file.name} không hợp lệ hoặc vượt quá 3 MB.';
          });
          continue;
        }
        setState(() {
          _images.add(file);
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể chọn ảnh. Vui lòng thử lại.';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final text = _responseController.text.trim();
    final isDispute = _action == 'DISPUTE';

    if (isDispute && text.isEmpty) {
      setState(() {
        _error = 'Vui lòng nhập nội dung phản biện khi chuyển quản trị viên.';
      });
      return;
    }
    if (text.length > 2000) {
      setState(() {
        _error = 'Nội dung phản hồi không được vượt quá 2.000 ký tự.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _busy = true;
      _error = null;
      _progress = isDispute && _images.isNotEmpty
          ? 'Đang tải bằng chứng...'
          : 'Đang gửi phản hồi...';
    });

    try {
      final imageTokens = <String>[];
      String? videoToken;

      if (isDispute) {
        for (int i = 0; i < _images.length; i++) {
          if (!mounted) return;
          setState(() {
            _progress = 'Đang tải ảnh ${i + 1}/${_images.length}...';
          });
          final token = await widget.service.uploadReturnEvidence(_images[i]);
          imageTokens.add(token);
        }

        if (_video != null) {
          if (_video!.hasUploadToken) {
            videoToken = _video!.ticket!.uploadToken;
          } else if (_video!.localFile != null) {
            if (!mounted) return;
            setState(() {
              _progress = 'Đang tải video phản biện...';
            });
            final ticket = await _videoService.uploadVideo(
              _video!.localFile!,
              purpose: VideoUploadPurpose.returnEvidenceVideo,
            );
            videoToken = ticket.uploadToken;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _progress = 'Đang gửi phản hồi...';
      });

      await widget.service.respondReturnRequest(
        orderId: widget.orderId,
        action: _action,
        responseText: text.isEmpty ? null : text,
        imageTokens: isDispute ? imageTokens : const [],
        evidenceVideoUploadToken: isDispute ? videoToken : null,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isDispute
                ? 'Đã gửi phản biện. Yêu cầu đã chuyển quản trị viên xét duyệt.'
                : 'Đã đồng ý nhận lại hàng. Người mua có 48h để bàn giao hàng trả.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = VideoMediaService.friendlyErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Widget _choiceCard({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
    required StatusTone tone,
  }) {
    final selected = _action == value;
    final palette = AppColors.paletteFor(tone);
    return Material(
      color: selected ? palette.background : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? palette.foreground : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _busy
            ? null
            : () {
                setState(() {
                  _action = value;
                  _error = null;
                });
              },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? palette.foreground : AppColors.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? palette.foreground
                            : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 20,
                color: selected ? palette.foreground : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDispute = _action == 'DISPUTE';
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Phản hồi trả hàng đơn #${widget.orderId}',
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Lý do người mua: ${widget.returnRequest.text('reason') ?? '—'}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),

              _choiceCard(
                value: 'AGREE',
                title: 'Đồng ý',
                subtitle:
                    'Người mua sẽ nhận lại tiền và Sản phẩm sẽ được trả về cho bạn',
                icon: Icons.check_circle_outline,
                tone: StatusTone.success,
              ),
              const SizedBox(height: 8),
              _choiceCard(
                value: 'DISPUTE',
                title: 'Phản đối',
                subtitle:
                    'Gửi bằng chứng của bạn và quản trị viên sẽ tiến hành phân xử',
                icon: Icons.gavel_outlined,
                tone: StatusTone.warning,
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _responseController,
                enabled: !_busy,
                maxLines: 4,
                maxLength: 2000,
                decoration: InputDecoration(
                  labelText: isDispute
                      ? 'Nội dung phản biện *'
                      : 'Ghi chú cho người mua (không bắt buộc)',
                  hintText: isDispute
                      ? 'Trình bày bằng chứng đóng gói, tình trạng sản phẩm trước khi giao...'
                      : 'Nhập hướng dẫn nhận lại hàng nếu cần...',
                  alignLabelWithHint: true,
                ),
                onChanged: (_) {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
              ),

              if (isDispute) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'Ảnh phản biện (${_images.length}/$_maxImages)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    if (_images.length < _maxImages)
                      TextButton.icon(
                        onPressed: _busy ? null : _pickImages,
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 16,
                        ),
                        label: const Text('Thêm ảnh'),
                      ),
                  ],
                ),
                if (_images.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (int i = 0; i < _images.length; i++)
                        Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 68,
                                height: 68,
                                child: Image.file(
                                  File(_images[i].path),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 2,
                              top: 2,
                              child: InkWell(
                                onTap: _busy
                                    ? null
                                    : () => setState(() => _images.removeAt(i)),
                                child: Container(
                                  width: 20,
                                  height: 20,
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
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                VideoUploadTile(
                  purpose: VideoUploadPurpose.returnEvidenceVideo,
                  value: _video,
                  enabled: !_busy,
                  emptyLabel: 'Video phản biện',
                  onChanged: (v) {
                    setState(() {
                      _video = v;
                      _error = null;
                    });
                  },
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: AppRadius.innerBorder,
                    border: Border.all(color: AppColors.dangerBorder),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.dangerText,
                    ),
                  ),
                ),
              ],

              if (_busy) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
                if (_progress.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    _progress,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],

              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(
                  isDispute ? 'Gửi phản biện lên ADMIN' : 'Xác nhận đồng ý',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
