import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:revo/core/config/api_config.dart';
import 'package:revo/core/network/api_error.dart';
import 'package:revo/core/theme/app_colors.dart';
import 'package:revo/core/utils/thousands_dot_formatter.dart';
import 'package:revo/core/utils/uuid_v4.dart';
import 'package:revo/features/admin/models/admin_models.dart';
import 'package:revo/features/admin/models/admin_statistics.dart';
import 'package:revo/features/auth/models/auth_session.dart';
import 'package:revo/features/bank/models/bank_models.dart';
import 'package:revo/features/bank/utils/vietqr_builder.dart';
import 'package:revo/features/chat/models/chat_models.dart';
import 'package:revo/features/listing/models/listing_models.dart';
import 'package:revo/features/location/models/location_models.dart';
import 'package:revo/features/notification/models/notification_models.dart';
import 'package:revo/features/profile/models/user_profile.dart';
import 'package:revo/features/profile/models/user_statistics.dart';
import 'package:revo/features/report/models/report_models.dart';
import 'package:revo/features/shipper/models/shipper_models.dart';
import 'package:revo/features/transaction/models/transaction_models.dart';

void main() {
  group('Listing Model', () {
    test('Định dạng giá tiền VND', () {
      expect(formatPrice(1000), '1.000 đ');
      expect(formatPrice(1500000), '1.500.000 đ');
      expect(formatPrice(0), '0 đ');
    });

    test('UploadTicket chấp nhận previewUrl null', () {
      final ticket = UploadTicket.fromJson({
        'uploadToken': 'test-token',
        'previewUrl': null,
        'expiresAt': DateTime.now()
            .add(const Duration(minutes: 30))
            .toUtc()
            .toIso8601String(),
      });

      expect(ticket.uploadToken, 'test-token');
      expect(ticket.previewUrl, isNull);
      expect(ticket.isExpired, isFalse);
    });

    test('UploadTicket phát hiện token hết hạn', () {
      final ticket = UploadTicket.fromJson({
        'uploadToken': 'expired-token',
        'previewUrl': null,
        'expiresAt': DateTime.now()
            .subtract(const Duration(minutes: 1))
            .toUtc()
            .toIso8601String(),
      });

      expect(ticket.isExpired, isTrue);
    });

    test('Đọc gợi ý AI từ JSON', () {
      final suggestion = ListingSuggestion.fromJson({
        'suggestedTitle': 'Tai nghe Bluetooth',
        'suggestedCategory': {'id': 1, 'name': 'Phụ kiện điện tử'},
        'listedPrice': 350000,
        'itemCondition': 'USED',
        'warnings': [],
      });

      expect(suggestion.suggestedTitle, 'Tai nghe Bluetooth');
      expect(suggestion.suggestedCategory?.id, 1);
      expect(suggestion.listedPrice, 350000);
      expect(suggestion.itemCondition, 'USED');
    });
  });

  group('Transaction Model', () {
    test('Đọc trạng thái đơn hàng', () {
      expect(transactionStatusLabel('PENDING_PICKUP'), 'Chờ lấy hàng');

      expect(transactionStatusLabel('COMPLETED'), 'Hoàn thành');

      expect(transactionStatusLabel('CANCELED'), 'Đã hủy');
    });

    test('Đọc trạng thái thanh toán theo vai trò', () {
      expect(codStatusLabel('HELD'), 'Đang tạm giữ');
      expect(codStatusLabel('REFUND_PENDING'), 'Chờ hoàn tiền');
      expect(codStatusLabel('REFUNDED'), 'Đã hoàn tiền');
      expect(codStatusLabel('SETTLED'), 'Đã quyết toán');
      expect(
        codStatusLabel('HELD', paymentMethod: 'ONLINE', roleInOrder: 'BUYER'),
        'Đã thanh toán',
      );
      expect(
        codStatusLabel('NOT_COLLECTED', paymentMethod: 'COD', roleInOrder: 'BUYER'),
        'Thanh toán khi nhận hàng',
      );
      expect(
        codStatusLabel('HELD', paymentMethod: 'ONLINE', roleInOrder: 'SELLER'),
        'Chờ quyết toán',
      );
    });

    test('Không truy cập bài đã bị xóa', () {
      final record = TransactionRecord({
        'id': 1,
        'status': 'CANCELED',
        'listing': {'id': 10, 'currentTitle': null, 'detailAccessible': false},
      });

      expect(record.listingAccessible, isFalse);

      expect(record.listingTitle, 'Sản phẩm không còn tồn tại');
    });

    test('Quyền thao tác mặc định là false', () {
      final record = TransactionRecord({'id': 1, 'status': 'COMPLETED'});

      expect(record.flag('canCancel'), isFalse);
      expect(record.flag('canRequestReturn'), isFalse);
    });

    test('Đọc TransactionPage, decimal, trạng thái và nhãn hủy/sự kiện', () {
      final page = TransactionPage.fromJson({
        'items': [
          {
            'id': 31,
            'status': 'PENDING_PAYMENT',
            'paymentMethod': 'ONLINE',
            'transactionPrice': 500000,
            'shippingFee': 25000,
            'codAmount': 525000,
            'platformFeeRate': 5.00,
            'platformFeeAmount': 25000,
            'sellerPayoutAmount': 475000,
            'canPay': true,
          },
        ],
        'page': 0,
        'size': 20,
        'totalElements': 1,
        'hasNext': false,
      });

      expect(page.items, hasLength(1));
      expect(page.page, 0);
      expect(page.size, 20);
      expect(page.totalElements, 1);
      expect(page.hasNext, isFalse);

      final order = page.items.first;
      expect(order.statusLabel, 'Chờ thanh toán');
      expect(order.decimal('platformFeeRate'), 5.0);
      expect(order.flag('canPay'), isTrue);
      expect(paymentMethodLabel('COD'), 'Thanh toán khi nhận hàng');
      expect(paymentMethodLabel('ONLINE'), 'Thanh toán qua VNPay');
      expect(
        cancelCodeLabel('SELLER_CANCEL_BEFORE_PICKUP'),
        'Người bán hủy trước khi lấy hàng',
      );
      expect(cancelCodeLabel('DELIVERY_FAILED'), 'Giao hàng thất bại');
      expect(
        shippingEventLabel('PAYMENT_SUCCEEDED'),
        'Thanh toán VNPay thành công',
      );
      expect(shippingEventLabel('DELIVERY_FAILED'), 'Giao hàng thất bại');
      expect(
        shippingEventLabel('LATE_PAYMENT_RECEIVED'),
        'Ghi nhận thanh toán VNPay muộn, chờ hoàn tiền',
      );
      expect(
        shippingEventLabel('PICKED_UP', roleInOrder: 'BUYER'),
        'Đơn vị vận chuyển đã nhận hàng từ người bán',
      );
      expect(
        shippingEventLabel('PICKED_UP', roleInOrder: 'SELLER'),
        'Đơn vị vận chuyển đã lấy hàng từ bạn',
      );
      expect(
        shippingEventLabel('DELIVERED', roleInOrder: 'BUYER'),
        'Đơn hàng đã được giao đến bạn',
      );
      expect(
        shippingEventLabel('DELIVERED', roleInOrder: 'SELLER'),
        'Đơn hàng đã giao thành công đến người mua',
      );
      expect(returnStatusLabel('PENDING', roleInOrder: 'BUYER'), 'Đang xem xét');
      expect(returnStatusLabel('PENDING', roleInOrder: 'ADMIN'), 'Chờ duyệt');
    });

    test('Đọc VnpayPaymentSession từ JSON P01', () {
      final session = VnpayPaymentSession.fromJson({
        'orderId': 32,
        'txnRef': 'REVO32T123',
        'provider': 'VNPAY',
        'amount': 6035000,
        'paymentUrl': 'https://sandbox.vnpayment.vn/paymentv2/vpcpay.html',
        'expiresAt': '2026-12-13T07:35:00Z',
      });

      expect(session.orderId, 32);
      expect(session.txnRef, 'REVO32T123');
      expect(session.amount, 6035000);
      expect(session.paymentUrl, contains('vnpayment.vn'));
    });

    test('cancelCodeLabel phân biệt đúng góc nhìn BUYER, SELLER và ADMIN', () {
      // PAYMENT_EXPIRED
      expect(
        cancelCodeLabel('PAYMENT_EXPIRED', roleInOrder: 'BUYER'),
        'Bạn đã quá hạn thanh toán',
      );
      expect(
        cancelCodeLabel('PAYMENT_EXPIRED', roleInOrder: ' buyer '),
        'Bạn đã quá hạn thanh toán',
      );
      expect(
        cancelCodeLabel('PAYMENT_EXPIRED', roleInOrder: 'SELLER'),
        'Người mua quá hạn thanh toán',
      );
      expect(
        cancelCodeLabel('PAYMENT_EXPIRED', roleInOrder: 'ADMIN'),
        'Quá hạn thanh toán',
      );
      expect(cancelCodeLabel('PAYMENT_EXPIRED'), 'Quá hạn thanh toán');

      // PICKUP_EXPIRED
      expect(
        cancelCodeLabel('PICKUP_EXPIRED', roleInOrder: 'SELLER'),
        'Bạn quá hạn bàn giao vận chuyển',
      );
      expect(
        cancelCodeLabel('PICKUP_EXPIRED', roleInOrder: 'BUYER'),
        'Người bán quá hạn bàn giao vận chuyển',
      );
      expect(
        cancelCodeLabel('PICKUP_EXPIRED', roleInOrder: 'ADMIN'),
        'Quá hạn bàn giao vận chuyển',
      );
      expect(cancelCodeLabel('PICKUP_EXPIRED'), 'Quá hạn bàn giao vận chuyển');

      // BUYER_CANCEL_BEFORE_PICKUP
      expect(
        cancelCodeLabel('BUYER_CANCEL_BEFORE_PICKUP', roleInOrder: 'BUYER'),
        'Bạn đã hủy trước khi lấy hàng',
      );
      expect(
        cancelCodeLabel('BUYER_CANCEL_BEFORE_PICKUP', roleInOrder: 'SELLER'),
        'Người mua hủy trước khi lấy hàng',
      );
      expect(
        cancelCodeLabel('BUYER_CANCEL_BEFORE_PICKUP', roleInOrder: 'ADMIN'),
        'Người mua hủy trước khi lấy hàng',
      );
      expect(
        cancelCodeLabel('BUYER_CANCEL_BEFORE_PICKUP'),
        'Người mua hủy trước khi lấy hàng',
      );

      // SELLER_CANCEL_BEFORE_PICKUP
      expect(
        cancelCodeLabel('SELLER_CANCEL_BEFORE_PICKUP', roleInOrder: 'SELLER'),
        'Bạn đã hủy trước khi lấy hàng',
      );
      expect(
        cancelCodeLabel('SELLER_CANCEL_BEFORE_PICKUP', roleInOrder: 'BUYER'),
        'Người bán hủy trước khi lấy hàng',
      );
      expect(
        cancelCodeLabel('SELLER_CANCEL_BEFORE_PICKUP', roleInOrder: 'ADMIN'),
        'Người bán hủy trước khi lấy hàng',
      );
      expect(
        cancelCodeLabel('SELLER_CANCEL_BEFORE_PICKUP'),
        'Người bán hủy trước khi lấy hàng',
      );

      // BUYER_CANCEL_IN_TRANSIT
      expect(
        cancelCodeLabel('BUYER_CANCEL_IN_TRANSIT', roleInOrder: 'BUYER'),
        'Bạn đã hủy khi đang giao hàng',
      );
      expect(
        cancelCodeLabel('BUYER_CANCEL_IN_TRANSIT', roleInOrder: 'SELLER'),
        'Người mua hủy khi đang giao hàng',
      );
      expect(
        cancelCodeLabel('BUYER_CANCEL_IN_TRANSIT', roleInOrder: 'ADMIN'),
        'Người mua hủy khi đang giao hàng',
      );
      expect(
        cancelCodeLabel('BUYER_CANCEL_IN_TRANSIT'),
        'Người mua hủy khi đang giao hàng',
      );

      // Các mã trung lập
      expect(
        cancelCodeLabel('DELIVERY_FAILED', roleInOrder: 'BUYER'),
        'Giao hàng thất bại',
      );
      expect(
        cancelCodeLabel('ADMIN_HIDE', roleInOrder: 'SELLER'),
        'Bài đăng bị quản trị viên ẩn',
      );
      expect(
        cancelCodeLabel('USER_RESTRICTED', roleInOrder: 'ADMIN'),
        'Tài khoản bị hạn chế',
      );
      expect(cancelCodeLabel(null), '');
      expect(cancelCodeLabel(''), '');
    });

    test(
      'transactionStatusLabel và AppColors.toneForStatus hỗ trợ đầy đủ trạng thái đơn hàng',
      () {
        expect(transactionStatusLabel('CANCEL_PENDING'), 'Chờ chuyển hoàn');
        expect(transactionStatusLabel('PENDING_PAYMENT'), 'Chờ thanh toán');
        expect(transactionStatusLabel('PENDING_PICKUP'), 'Chờ lấy hàng');
        expect(transactionStatusLabel('IN_TRANSIT'), 'Đang vận chuyển');
        expect(transactionStatusLabel('DELIVERED'), 'Giao hàng thành công');
        expect(transactionStatusLabel('COMPLETED'), 'Hoàn thành');
        expect(transactionStatusLabel('CANCELED'), 'Đã hủy');
        expect(transactionStatusLabel('RETURNED'), 'Đã trả hàng');

        expect(AppColors.toneForStatus('COMPLETED'), StatusTone.success);
        expect(AppColors.toneForStatus('DELIVERED'), StatusTone.success);
        expect(AppColors.toneForStatus('CANCELED'), StatusTone.danger);
        expect(AppColors.toneForStatus('RETURNED'), StatusTone.warning);
        expect(AppColors.toneForStatus('CANCEL_PENDING'), StatusTone.warning);
        expect(AppColors.toneForStatus('PENDING_PAYMENT'), StatusTone.warning);
        expect(AppColors.toneForStatus('IN_TRANSIT'), StatusTone.info);
        expect(AppColors.toneForStatus('PENDING_PICKUP'), StatusTone.info);
      },
    );
  });

  group('Location Model', () {
    test('Đọc ServiceWard và ServiceWardList từ L01', () {
      final list = ServiceWardList.fromJson({
        'province': 'Thành phố Hồ Chí Minh',
        'totalWards': 2,
        'items': [
          {
            'id': 12,
            'code': 'phuong-an-dong',
            'name': 'Phường An Đông',
            'unitType': 'PHUONG',
            'zone': 'INNER',
          },
          {
            'id': 83,
            'code': 'xa-binh-chanh',
            'name': 'Xã Bình Chánh',
            'unitType': 'XA',
            'zone': 'OUTER',
          },
        ],
      });

      expect(list.province, 'Thành phố Hồ Chí Minh');
      expect(list.totalWards, 2);
      expect(list.items[0].isInner, isTrue);
      expect(list.items[0].zoneLabel, 'Nội thành');
      expect(list.items[1].isInner, isFalse);
      expect(list.items[1].zoneLabel, 'Ngoại thành');
    });

    test('Đọc ShippingFeeQuote từ L02', () {
      final quote = ShippingFeeQuote.fromJson({
        'fromWard': 'Phường Bến Thành',
        'fromZone': 'INNER',
        'toWard': 'Xã Bình Chánh',
        'toZone': 'OUTER',
        'sameWard': false,
        'shippingFee': 35000,
      });

      expect(quote.fromWard, 'Phường Bến Thành');
      expect(quote.toWard, 'Xã Bình Chánh');
      expect(quote.sameWard, isFalse);
      expect(quote.shippingFee, 35000);
      expect(quote.routeLabel, 'Nội thành → Ngoại thành');
    });
  });

  group('Reputation, Listing B12 & Admin Model', () {
    test('Đọc UserReputation có số liệu và trường hợp rate == null', () {
      final seller = ListingSeller.fromJson({
        'id': 12,
        'fullName': 'Nguyễn Văn A',
        'avatarUrl': null,
        'joinedAt': '2026-12-13T07:00:00Z',
        'reputation': {
          'totalCompletedOrders': 2,
          'seller': {
            'completedSalesCount': 2,
            'returnedSalesCount': 1,
            'sellerFaultCanceledCount': 1,
            'fulfillmentRate': 50.0,
          },
          'buyer': {
            'completedPurchasesCount': 0,
            'deliveryFailedCount': 0,
            'buyerFaultCanceledCount': 0,
            'receiveRate': null,
          },
        },
      });

      expect(seller.reputation, isNotNull);
      expect(seller.reputation!.totalCompletedOrders, 2);
      expect(seller.reputation!.seller.fulfillmentRate, 50.0);
      expect(seller.reputation!.buyer.receiveRate, isNull);

      final newUserReputation = UserReputation.fromJson({
        'totalCompletedOrders': 0,
        'seller': {
          'completedSalesCount': 0,
          'returnedSalesCount': 0,
          'sellerFaultCanceledCount': 0,
          'fulfillmentRate': null,
        },
        'buyer': {
          'completedPurchasesCount': 0,
          'deliveryFailedCount': 0,
          'buyerFaultCanceledCount': 0,
          'receiveRate': null,
        },
      });

      expect(newUserReputation.seller.fulfillmentRate, isNull);
      expect(newUserReputation.buyer.receiveRate, isNull);
    });

    test('Đọc cờ canMarkSold trên Listing', () {
      final listing = Listing.fromJson({
        'id': 15,
        'title': 'Tai nghe Sony',
        'listedPrice': 4500000,
        'itemCondition': 'USED',
        'category': {'id': 1, 'name': 'Điện tử'},
        'province': 'Thành phố Hồ Chí Minh',
        'ward': 'Phường Bến Thành',
        'status': 'AVAILABLE',
        'canMarkSold': true,
      });

      expect(listing.canMarkSold, isTrue);
    });

    test(
      'AdminAction đã tách thao tác vận chuyển và ShipperAction giữ đủ 8 thao tác',
      () {
        expect(AdminAction.rejectReturn.requiresReason, isTrue);
        expect(AdminAction.rejectReturn.maxLength, 2000);
        expect(AdminAction.restrictUser.maxLength, 2000);
        expect(AdminAction.releaseRestriction.maxLength, 2000);
        expect(AdminAction.hideListing.maxLength, 2000);
        expect(AdminAction.settleCod.requiresTime, isFalse);

        expect(ShipperAction.values, hasLength(8));
        expect(ShipperAction.deliveryFailed.requiresReason, isTrue);
        expect(ShipperAction.deliveryFailed.destructive, isTrue);
        expect(ShipperAction.deliveryFailed.maxLength, 2000);
        expect(ShipperAction.pickup.requiresReason, isFalse);
        expect(ShipperAction.deliver.destructive, isFalse);
      },
    );

    test(
      'AuthUser, UserProfile, AdminUserItem và Shipper models hỗ trợ vai trò SHIPPER',
      () {
        final shipperAuth = AuthUser.fromJson({
          'id': 9,
          'role': 'SHIPPER',
          'status': 'ACTIVE',
          'fullName': 'Shipper 01',
          'emailVerified': true,
          'phoneVerified': true,
        });
        expect(shipperAuth.isShipper, isTrue);
        expect(shipperAuth.isAdmin, isFalse);

        final shipperProfile = UserProfile.fromJson({
          'id': 9,
          'role': 'SHIPPER',
          'status': 'ACTIVE',
          'fullName': 'Shipper 01',
          'email': 'shipper01@revo.local',
          'phone': '0981234567',
          'emailVerified': true,
          'phoneVerified': true,
          'avatarUrl': null,
          'addressLine': null,
          'province': null,
          'ward': null,
          'createdAt': '2026-12-13T07:00:00Z',
          'updatedAt': '2026-12-13T07:00:00Z',
        });
        expect(shipperProfile.isShipper, isTrue);

        expect(
          shippingEventLabel('CANCEL_REQUESTED', actorType: 'SHIPPER'),
          'Đơn vị vận chuyển chuyển đơn sang chờ hoàn',
        );

        final orderPage = ShipperOrderPage.fromJson({
          'items': [
            {
              'id': 88,
              'listingId': 12,
              'listingTitle': 'iPhone 13',
              'buyerId': 3,
              'buyerName': 'Người Mua',
              'sellerId': 2,
              'sellerName': 'Người Bán',
              'sellerPhone': '0901112222',
              'pickupAddressLine': '45 Nguyễn Huệ',
              'pickupProvince': 'Thành phố Hồ Chí Minh',
              'pickupWard': 'Phường Bến Nghé',
              'recipientName': 'Người Nhận',
              'recipientPhone': '0903334444',
              'deliveryAddressLine': '123 Lê Lợi',
              'deliveryProvince': 'Thành phố Hồ Chí Minh',
              'deliveryWard': 'Phường Bến Thành',
              'shipperId': null,
              'status': 'PENDING_PICKUP',
              'codStatus': 'NOT_COLLECTED',
              'paymentMethod': 'COD',
              'transactionPrice': 5000000,
              'shippingFee': 25000,
              'codAmount': 5025000,
              'hasCancellationPending': false,
              'canPickup': true,
              'canMarkPickupFailed': true,
              'canDeliver': false,
              'canMarkDeliveryFailed': false,
              'canCompleteReturnShipping': false,
            },
          ],
          'page': 0,
          'size': 20,
          'totalElements': 1,
          'hasNext': false,
        });
        expect(orderPage.items, hasLength(1));
        expect(orderPage.items.first.cashToCollect, 5025000);
        expect(orderPage.items.first.pickupAddress, contains('45 Nguyễn Huệ'));
        expect(orderPage.items.first.canPickup, isTrue);

        final returnPage = ShipperReturnPage.fromJson({
          'items': [
            {
              'id': 19,
              'orderId': 88,
              'listingId': 12,
              'listingTitle': 'iPhone 13',
              'buyerId': 3,
              'buyerName': 'Người Mua',
              'buyerPickupPhone': '0903334444',
              'buyerPickupAddressLine': '123 Lê Lợi',
              'buyerPickupProvince': 'Thành phố Hồ Chí Minh',
              'buyerPickupWard': 'Phường Bến Thành',
              'sellerId': 2,
              'sellerName': 'Người Bán',
              'sellerPhone': '0901112222',
              'sellerReturnAddressLine': '45 Nguyễn Huệ',
              'sellerReturnProvince': 'Thành phố Hồ Chí Minh',
              'sellerReturnWard': 'Phường Bến Nghé',
              'returnShipperId': 9,
              'status': 'RETURNING',
              'reason': 'Lỗi màn hình',
              'canRecordHandover': false,
              'canRecordHandoverFailed': false,
              'canRecordReceipt': true,
            },
          ],
          'page': 0,
          'size': 20,
          'totalElements': 1,
          'hasNext': false,
        });
        expect(returnPage.items, hasLength(1));
        expect(returnPage.items.first.returnShipperId, 9);
        expect(returnPage.items.first.canRecordReceipt, isTrue);
      },
    );

    test('ApiError.statusCode và lọc message rỗng', () {
      final err = DioException(
        requestOptions: RequestOptions(path: '/test'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 422,
          data: {
            'error': {'code': 'LOCATION_NOT_SUPPORTED', 'message': '   '},
          },
        ),
      );

      expect(ApiError.statusCode(err), 422);
      expect(ApiError.code(err), 'LOCATION_NOT_SUPPORTED');
      expect(ApiError.message(err), 'Máy chủ không thể xử lý yêu cầu.');
    });

    test('AuthUser và UserProfile tương thích JSON không có phoneVerified', () {
      final authUser = AuthUser.fromJson({
        'id': 1,
        'role': 'USER',
        'status': 'ACTIVE',
        'fullName': 'Nguyễn Văn A',
        'emailVerified': true,
      });
      expect(authUser.phoneVerified, isFalse);

      final profile = UserProfile.fromJson({
        'id': 1,
        'role': 'USER',
        'status': 'ACTIVE',
        'fullName': 'Nguyễn Văn A',
        'email': 'a@example.com',
        'phone': '0912345678',
        'emailVerified': true,
        'avatarUrl': null,
        'addressLine': '123 Lê Lợi',
        'province': 'Thành phố Hồ Chí Minh',
        'ward': 'Phường Bến Thành',
        'createdAt': '2026-12-13T07:00:00Z',
        'updatedAt': '2026-12-13T07:05:00Z',
      });
      expect(profile.phoneVerified, isFalse);
      expect(profile.emailVerified, isTrue);
      expect(profile.reputation, isNull);

      final profileWithReputation = UserProfile.fromJson({
        'id': 2,
        'role': 'USER',
        'status': 'ACTIVE',
        'fullName': 'Trần Thị B',
        'email': 'b@example.com',
        'phone': '0912345678',
        'emailVerified': true,
        'avatarUrl': null,
        'addressLine': '123 Lê Lợi',
        'province': 'Thành phố Hồ Chí Minh',
        'ward': 'Phường Bến Thành',
        'createdAt': '2026-12-13T07:00:00Z',
        'updatedAt': '2026-12-13T07:05:00Z',
        'reputation': {
          'totalCompletedOrders': 5,
          'seller': {
            'completedSalesCount': 3,
            'returnedSalesCount': 0,
            'sellerFaultCanceledCount': 1,
            'fulfillmentRate': 75.0,
          },
          'buyer': {
            'completedPurchasesCount': 2,
            'deliveryFailedCount': 0,
            'buyerFaultCanceledCount': 0,
            'receiveRate': 100.0,
          },
        },
      });
      expect(profileWithReputation.reputation, isNotNull);
      expect(profileWithReputation.reputation!.totalCompletedOrders, 5);
      expect(profileWithReputation.reputation!.seller.fulfillmentRate, 75.0);
      expect(profileWithReputation.reputation!.buyer.receiveRate, 100.0);
    });
  });

  group('Admin Stage 2 Models (G04, E09-E12, G01-G03)', () {
    test('Đọc AdminStatistics đủ 5 khối và khớp bất biến kế toán', () {
      final stats = AdminStatistics.fromJson({
        'users': {'total': 120, 'restricted': 8},
        'listings': {
          'total': 130,
          'byStatus': {
            'AVAILABLE': 80,
            'IN_TRANSACTION': 10,
            'HIDDEN': 15,
            'SOLD': 25,
          },
          'deletedCount': 4,
        },
        'orders': {
          'total': 130,
          'byGroup': {
            'PROCESSING': 15,
            'COMPLETED': 90,
            'CANCELED': 20,
            'RETURNED': 5,
          },
        },
        'cod': {
          'HELD': {'orderCount': 12, 'amountVnd': 6700000},
          'SETTLED': {'orderCount': 85, 'amountVnd': 45200000},
          'REFUNDED': {'orderCount': 5, 'amountVnd': 1800000},
        },
        'revenue': {
          'recognized': {
            'orderCount': 85,
            'gmvVnd': 43075000,
            'platformFeeVnd': 1850000,
            'shippingFeeVnd': 2125000,
            'sellerPayoutVnd': 41225000,
          },
          'pendingSettlement': {
            'orderCount': 12,
            'gmvVnd': 6400000,
            'estimatedPlatformFeeVnd': 280000,
            'shippingFeeVnd': 300000,
            'estimatedSellerPayoutVnd': 6120000,
          },
          'refunded': {'orderCount': 5, 'refundedAmountVnd': 1800000},
        },
      });

      expect(stats.users.total, 120);
      expect(stats.users.restricted, 8);
      expect(stats.users.active, 112);

      expect(stats.listings.total, 130);
      expect(stats.listings.byStatus.available, 80);
      expect(stats.listings.byStatus.inTransaction, 10);
      expect(stats.listings.byStatus.hidden, 15);
      expect(stats.listings.byStatus.sold, 25);
      expect(stats.listings.deletedCount, 4);

      expect(stats.orders.total, 130);
      expect(stats.orders.byGroup.processing, 15);
      expect(stats.orders.byGroup.completed, 90);
      expect(stats.orders.byGroup.canceled, 20);
      expect(stats.orders.byGroup.returned, 5);

      expect(
        stats.cod.settled.amountVnd,
        stats.revenue.recognized.platformFeeVnd +
            stats.revenue.recognized.shippingFeeVnd +
            stats.revenue.recognized.sellerPayoutVnd,
      );
      expect(
        stats.cod.held.amountVnd,
        stats.revenue.pendingSettlement.estimatedPlatformFeeVnd +
            stats.revenue.pendingSettlement.shippingFeeVnd +
            stats.revenue.pendingSettlement.estimatedSellerPayoutVnd,
      );
      expect(
        stats.cod.refunded.amountVnd,
        stats.revenue.refunded.refundedAmountVnd,
      );

      final emptyStats = AdminStatistics.fromJson(const {});
      expect(emptyStats.users.total, 0);
      expect(emptyStats.revenue.recognized.platformFeeVnd, 0);
    });

    test(
      'Đọc AdminListingPage (E09), AdminListingDetail (E10) và unhideListing',
      () {
        final page = AdminListingPage.fromJson({
          'items': [
            {
              'id': 15,
              'sellerId': 12,
              'sellerName': 'Nguyễn Văn A',
              'title': 'Tai nghe Sony WH-1000XM5',
              'listedPrice': 4500000,
              'itemCondition': 'USED',
              'category': {'id': 1, 'name': 'Điện tử', 'status': 'ACTIVE'},
              'province': 'Thành phố Hồ Chí Minh',
              'ward': 'Phường Bến Thành',
              'thumbnailUrl': 'https://example.com/thumb.jpg',
              'status': 'AVAILABLE',
              'hiddenReasonType': null,
              'isAdminHidden': true,
              'isDeleted': false,
              'currentModeration': {
                'id': 9,
                'action': 'HIDE',
                'reason': 'Ảnh không rõ ràng',
                'adminId': 1,
                'createdAt': '2026-12-13T07:30:00Z',
              },
              'createdAt': '2026-12-13T07:10:00Z',
              'updatedAt': '2026-12-13T07:30:00Z',
            },
          ],
          'page': 0,
          'size': 20,
          'totalElements': 1,
          'hasNext': false,
        });

        expect(page.items, hasLength(1));
        expect(page.items.first.isAdminHidden, isTrue);
        expect(page.items.first.currentModeration?.actionLabel, 'Ẩn bài đăng');

        final detail = AdminListingDetail.fromJson({
          'id': 15,
          'seller': {
            'id': 12,
            'fullName': 'Nguyễn Văn A',
            'avatarUrl': null,
            'status': 'ACTIVE',
          },
          'category': {'id': 1, 'name': 'Điện tử', 'status': 'ACTIVE'},
          'title': 'Tai nghe Sony WH-1000XM5',
          'description': 'Còn mới 98%',
          'listedPrice': 4500000,
          'itemCondition': 'USED',
          'province': 'Thành phố Hồ Chí Minh',
          'ward': 'Phường Bến Thành',
          'images': [
            {'id': 101, 'url': 'https://example.com/1.jpg', 'sortOrder': 1},
          ],
          'status': 'AVAILABLE',
          'hiddenReasonType': null,
          'isAdminHidden': true,
          'isDeleted': false,
          'currentModeration': {
            'id': 9,
            'action': 'HIDE',
            'reason': 'Ảnh không rõ ràng',
            'adminId': 1,
            'createdAt': '2026-12-13T07:30:00Z',
          },
          'moderationHistory': [
            {
              'id': 9,
              'action': 'HIDE',
              'reason': 'Ảnh không rõ ràng',
              'adminId': 1,
              'createdAt': '2026-12-13T07:30:00Z',
            },
          ],
          'canHide': false,
          'canUnhide': true,
          'createdAt': '2026-12-13T07:10:00Z',
          'updatedAt': '2026-12-13T07:30:00Z',
        });

        expect(detail.canHide, isFalse);
        expect(detail.canUnhide, isTrue);
        expect(detail.moderationHistory, hasLength(1));
        expect(AdminAction.unhideListing.requiresReason, isTrue);
        expect(AdminAction.unhideListing.destructive, isFalse);
        expect(AdminAction.unhideListing.maxLength, 2000);
      },
    );

    test('Đọc AdminCategoryPage và AdminCategory (G01-G03)', () {
      final page = AdminCategoryPage.fromJson({
        'items': [
          {
            'id': 1,
            'name': 'Điện tử',
            'status': 'ACTIVE',
            'createdAt': '2026-12-13T07:00:00Z',
            'updatedAt': '2026-12-13T07:00:00Z',
          },
          {
            'id': 2,
            'name': 'Đồ cổ',
            'status': 'INACTIVE',
            'createdAt': '2026-12-13T07:00:00Z',
            'updatedAt': '2026-12-13T07:10:00Z',
          },
        ],
        'page': 0,
        'size': 20,
        'totalElements': 2,
        'hasNext': false,
      });

      expect(page.totalElements, 2);
      expect(page.items[0].isActive, isTrue);
      expect(page.items[0].statusLabel, 'Đang dùng');
      expect(page.items[1].isActive, isFalse);
      expect(page.items[1].statusLabel, 'Ngừng sử dụng');
    });
  });

  group('Notification & Report Models (F05-F07, E01-E05)', () {
    test('Đọc AppNotification và NotificationPage (chưa đọc & đã đọc)', () {
      final page = NotificationPage.fromJson({
        'items': [
          {
            'id': 101,
            'type': 'COD_SETTLED',
            'content': 'COD của đơn hàng đã được quyết toán.',
            'refType': 'ORDER',
            'refId': 31,
            'readAt': null,
            'createdAt': '2026-12-13T08:00:00Z',
          },
          {
            'id': 102,
            'type': 'PAYMENT_REFUND_REQUIRED',
            'content': 'Phát hiện thanh toán VNPay muộn cần đối soát.',
            'refType': 'ORDER',
            'refId': 32,
            'readAt': '2026-12-13T08:10:00Z',
            'createdAt': '2026-12-13T08:05:00Z',
          },
        ],
        'page': 0,
        'size': 20,
        'totalElements': 2,
        'hasNext': false,
      });

      expect(page.items, hasLength(2));
      expect(page.totalElements, 2);
      expect(page.hasNext, isFalse);

      final unread = page.items[0];
      expect(unread.isRead, isFalse);
      expect(unread.refType, 'ORDER');
      expect(unread.refId, 31);
      expect(unread.typeLabel, 'Đã quyết toán tiền bán hàng');

      final marked = unread.copyWith(readAt: '2026-12-13T08:15:00Z');
      expect(marked.isRead, isTrue);

      final refundAlert = page.items[1];
      expect(refundAlert.isRead, isTrue);
      expect(refundAlert.typeLabel, 'Cần đối soát hoàn tiền VNPay');
    });

    test(
      'Đọc UserReportRecord, ReportPage và ResolveReportResult (nullable & resolved)',
      () {
        final page = ReportPage.fromJson({
          'items': [
            {
              'id': 50,
              'type': 'USER_REPORT',
              'status': 'PENDING',
              'reporterId': 20,
              'reportedUserId': 12,
              'orderId': null,
              'content': 'Có dấu hiệu gian lận',
              'evidenceImages': [],
              'resolutionAction': null,
              'resolutionReason': null,
              'resolvedBy': null,
              'createdAt': '2026-12-13T09:00:00Z',
              'resolvedAt': null,
            },
            {
              'id': 51,
              'type': 'ORDER_COMPLAINT',
              'status': 'RESOLVED',
              'reporterId': 20,
              'reportedUserId': 12,
              'orderId': 31,
              'content': 'Hàng giao sai mô tả',
              'evidenceImages': ['https://example.com/e1.jpg'],
              'resolutionAction': 'RESTRICT_USER',
              'resolutionReason': 'Xác minh vi phạm chính sách',
              'resolvedBy': 1,
              'createdAt': '2026-12-13T09:00:00Z',
              'resolvedAt': '2026-12-13T10:00:00Z',
            },
          ],
          'page': 0,
          'size': 20,
          'totalElements': 2,
          'hasNext': false,
        });

        expect(page.items, hasLength(2));
        expect(page.totalElements, 2);

        final pending = page.items[0];
        expect(pending.isPending, isTrue);
        expect(pending.isResolved, isFalse);
        expect(pending.orderId, isNull);
        expect(pending.resolutionAction, isNull);
        expect(pending.resolutionReason, isNull);
        expect(pending.resolvedBy, isNull);
        expect(pending.resolvedAt, isNull);
        expect(pending.typeLabel, 'Báo cáo người dùng');
        expect(pending.statusLabel, 'Chờ xử lý');

        final resolved = page.items[1];
        expect(resolved.isResolved, isTrue);
        expect(resolved.isOrderComplaint, isTrue);
        expect(resolved.evidenceImages, hasLength(1));
        expect(resolved.resolutionActionLabel, 'Hạn chế tài khoản');

        final resolveResult = ResolveReportResult.fromJson({
          'report': {
            'id': 51,
            'type': 'ORDER_COMPLAINT',
            'status': 'RESOLVED',
            'reporterId': 20,
            'reportedUserId': 12,
            'orderId': 31,
            'content': 'Hàng giao sai mô tả',
            'evidenceImages': [],
            'resolutionAction': 'RESTRICT_USER',
            'resolutionReason': 'Xác minh vi phạm',
            'resolvedBy': 1,
            'createdAt': '2026-12-13T09:00:00Z',
            'resolvedAt': '2026-12-13T10:00:00Z',
          },
          'restrictionEffect': 'CREATED',
          'restrictionId': 7,
        });

        expect(resolveResult.restrictionEffect, 'CREATED');
        expect(resolveResult.restrictionId, 7);
        expect(
          restrictionEffectLabel(resolveResult.restrictionEffect),
          'Đã tạo hạn chế tài khoản mới',
        );
      },
    );
  });

  group('Chat, WebSocket, UuidV4 & ApiConfig (F01-F04, /ws/chat)', () {
    test('UuidV4.generate tạo chuỗi chuẩn RFC-4122 v4 không trùng lặp', () {
      final uuidV4Pattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );

      final generated = <String>{};
      for (int i = 0; i < 100; i++) {
        final value = UuidV4.generate();
        expect(uuidV4Pattern.hasMatch(value), isTrue);
        generated.add(value);
      }
      expect(generated.length, 100);
    });

    test('ApiConfig.buildWsChatUri chuyển đổi đúng http/https sang ws/wss', () {
      expect(
        ApiConfig.buildWsChatUri('http://10.0.2.2:8080/api/v1').toString(),
        'ws://10.0.2.2:8080/ws/chat',
      );
      expect(
        ApiConfig.buildWsChatUri('https://api.revo.vn/api/v1').toString(),
        'wss://api.revo.vn/ws/chat',
      );
      expect(
        ApiConfig.buildWsChatUri('https://api.revo.vn/sub/api/v1/').toString(),
        'wss://api.revo.vn/sub/ws/chat',
      );
      expect(ApiConfig.wsChatUri.path, endsWith('/ws/chat'));
    });

    test('Đọc ChatConversationPage (F01) và ChatMessagePage (F02)', () {
      final convPage = ChatConversationPage.fromJson({
        'items': [
          {
            'id': 1,
            'otherUser': {
              'id': 12,
              'fullName': 'Nguyễn Văn A',
              'avatarUrl': null,
              'canMessage': true,
            },
            'lastMessage': {
              'id': 10,
              'senderId': 20,
              'preview': 'Sản phẩm còn không bạn?',
              'sentAt': '2026-12-13T07:19:00Z',
              'seenAt': null,
            },
            'unreadCount': 2,
            'createdAt': '2026-12-13T07:00:00Z',
            'updatedAt': '2026-12-13T07:19:00Z',
          },
        ],
        'hasNext': true,
        'nextCursor': 'cursor-abc',
      });

      expect(convPage.items, hasLength(1));
      expect(convPage.hasNext, isTrue);
      expect(convPage.nextCursor, 'cursor-abc');
      expect(convPage.items.first.otherUser.canMessage, isTrue);
      expect(convPage.items.first.unreadCount, 2);

      final msgPage = ChatMessagePage.fromJson({
        'items': [
          {
            'id': 10,
            'conversationId': 1,
            'senderId': 20,
            'clientMessageId': '550e8400-e29b-41d4-a716-446655440000',
            'textContent': 'Sản phẩm còn không bạn?',
            'imageUrls': ['https://example.com/chat1.jpg'],
            'listing': {
              'id': 15,
              'currentTitle': 'Tai nghe Sony WH-1000XM5',
              'status': 'AVAILABLE',
              'isAccessible': true,
              'thumbnailUrl': 'https://example.com/thumb.jpg',
            },
            'sentAt': '2026-12-13T07:19:00Z',
            'seenAt': null,
            'status': 'SENT',
          },
        ],
        'hasMore': false,
        'nextBeforeId': null,
        'nextAfterId': null,
        'lastId': 10,
      });

      expect(msgPage.items, hasLength(1));
      expect(msgPage.lastId, 10);
      final msg = msgPage.items.first;
      expect(msg.listing?.isAccessible, isTrue);
      expect(msg.imageUrls, hasLength(1));
      expect(msg.isSeen, isFalse);
    });

    test('ChatWsEvent.tryParse parse đúng 3 sự kiện và bỏ qua JSON lỗi/lạ', () {
      final created = ChatWsEvent.tryParse(
        '{"type":"message.created","conversationId":1,"messageId":10,"senderId":20,"sentAt":"2026-12-13T07:19:00Z"}',
      );
      expect(created?.type, 'message.created');
      expect(created?.conversationId, 1);
      expect(created?.messageId, 10);
      expect(created?.senderId, 20);

      final updated = ChatWsEvent.tryParse(
        '{"type":"conversation.updated","conversationId":1}',
      );
      expect(updated?.type, 'conversation.updated');
      expect(updated?.conversationId, 1);

      final seen = ChatWsEvent.tryParse(
        '{"type":"message.seen","conversationId":1,"upToMessageId":10,"readerId":12,"seenAt":"2026-12-13T07:20:00Z"}',
      );
      expect(seen?.type, 'message.seen');
      expect(seen?.upToMessageId, 10);
      expect(seen?.readerId, 12);

      final unknown = ChatWsEvent.tryParse('{"type":"future.event","foo":1}');
      expect(unknown?.type, 'future.event');

      expect(ChatWsEvent.tryParse('not-json'), isNull);
      expect(ChatWsEvent.tryParse('{"noType":true}'), isNull);
    });

    test('ChatMessage.mergeMessages khử trùng theo id và clientMessageId', () {
      const clientId = '550e8400-e29b-41d4-a716-446655440000';
      final optimistic = ChatMessage(
        conversationId: 1,
        senderId: 20,
        clientMessageId: clientId,
        textContent: 'Xin chào',
        sentAt: '2026-12-13T07:19:00Z',
        deliveryState: ChatDeliveryState.sending,
      );
      final serverConfirmed = ChatMessage(
        id: 10,
        conversationId: 1,
        senderId: 20,
        clientMessageId: clientId,
        textContent: 'Xin chào',
        sentAt: '2026-12-13T07:19:00Z',
        status: 'SENT',
        deliveryState: ChatDeliveryState.sent,
      );
      final duplicateById = serverConfirmed.copyWith(
        status: 'SEEN',
        seenAt: '2026-12-13T07:20:00Z',
      );

      final step1 = ChatMessage.mergeMessages([optimistic], [serverConfirmed]);
      expect(step1, hasLength(1));
      expect(step1.first.id, 10);
      expect(step1.first.deliveryState, ChatDeliveryState.sent);

      final step2 = ChatMessage.mergeMessages(step1, [duplicateById]);
      expect(step2, hasLength(1));
      expect(step2.first.isSeen, isTrue);
    });
  });

  group('ThousandsDotInputFormatter', () {
    test(
      'Định dạng và phân tích giá tiền có dấu chấm phân cách hàng nghìn',
      () {
        final formatter = ThousandsDotInputFormatter();

        expect(ThousandsDotInputFormatter.formatInt(500), '500');
        expect(ThousandsDotInputFormatter.formatInt(1000), '1.000');
        expect(ThousandsDotInputFormatter.formatInt(1500000), '1.500.000');
        expect(ThousandsDotInputFormatter.parse('1.500.000'), 1500000);
        expect(ThousandsDotInputFormatter.parse('  250.000 đ '), 250000);
        expect(ThousandsDotInputFormatter.parse(''), isNull);

        final result = formatter.formatEditUpdate(
          const TextEditingValue(text: '100'),
          const TextEditingValue(
            text: '1000000',
            selection: TextSelection.collapsed(offset: 7),
          ),
        );
        expect(result.text, '1.000.000');
        expect(result.selection.baseOffset, 9);
      },
    );
  });

  group('API V1.2 Models & Labels', () {
    test(
      'Listing đọc đủ 7 trường chi tiết, videoUrl và SellerReputation của B03',
      () {
        final listing = Listing.fromJson({
          'id': 15,
          'category': {'id': 1, 'name': 'Điện tử', 'status': 'ACTIVE'},
          'title': 'Tai nghe Sony WH-1000XM5',
          'description': 'Âm thanh tốt, pin còn khỏe',
          'listedPrice': 4500000,
          'itemCondition': 'USED',
          'conditionGrade': 'LIKE_NEW',
          'brand': 'Sony',
          'warrantyType': 'MANUFACTURER',
          'warrantyUntil': '2027-06-30',
          'includedAccessories': 'Hộp đựng và cáp sạc zin',
          'hasDefects': false,
          'knownDefects': null,
          'province': 'Thành phố Hồ Chí Minh',
          'ward': 'Phường Bến Thành',
          'status': 'AVAILABLE',
          'videoUrl': 'https://r2.example.com/listing-15.mp4',
          'seller': {
            'id': 12,
            'fullName': 'Nguyễn Văn A',
            'joinedAt': '2026-12-13T07:00:00Z',
            'reputation': {
              'completedSalesCount': 5,
              'returnedSalesCount': 0,
              'sellerFaultCanceledCount': 0,
              'fulfillmentRate': 100.0,
            },
          },
        });

        expect(listing.conditionGrade, 'LIKE_NEW');
        expect(listing.brand, 'Sony');
        expect(listing.warrantyType, 'MANUFACTURER');
        expect(listing.warrantyUntil, '2027-06-30');
        expect(listing.includedAccessories, 'Hộp đựng và cáp sạc zin');
        expect(listing.hasDefects, isFalse);
        expect(listing.knownDefects, isNull);
        expect(listing.hasVideo, isTrue);
        expect(listing.seller?.sellerReputation?.completedSalesCount, 5);
        expect(listing.seller?.sellerReputation?.fulfillmentRate, 100.0);
      },
    );

    test('ListingSuggestion (B13) đọc đủ 11 trường và warnings', () {
      final s = ListingSuggestion.fromJson({
        'suggestedTitle': 'Tai nghe Sony WH-1000XM5 đen',
        'suggestedCategory': {'id': 1, 'name': 'Điện tử'},
        'listedPrice': 4500000,
        'itemCondition': 'USED',
        'conditionGrade': 'LIKE_NEW',
        'brand': 'Sony',
        'warrantyType': 'MANUFACTURER',
        'warrantyUntil': '2027-06-23',
        'includedAccessories': 'Hộp đựng và cáp sạc',
        'hasDefects': true,
        'knownDefects': 'Xước nhẹ nắp hộp',
        'warnings': ['Hạn bảo hành ước tính theo mô tả.'],
      });

      expect(s.conditionGrade, 'LIKE_NEW');
      expect(s.brand, 'Sony');
      expect(s.warrantyType, 'MANUFACTURER');
      expect(s.warrantyUntil, '2027-06-23');
      expect(s.includedAccessories, 'Hộp đựng và cáp sạc');
      expect(s.hasDefects, isTrue);
      expect(s.knownDefects, 'Xước nhẹ nắp hộp');
      expect(s.warnings, hasLength(1));
    });

    test('UserStatistics (U01) và PhoneOtpChallenge (A12) đọc đúng JSON', () {
      final stats = UserStatistics.fromJson({
        'period': '30D',
        'fromAt': '2026-11-23T09:30:00Z',
        'toAt': '2026-12-23T09:30:00Z',
        'selling': {
          'listings': {
            'total': 10,
            'available': 4,
            'inTransaction': 1,
            'hidden': 1,
            'sold': 4,
          },
          'orders': {
            'total': 5,
            'processing': 1,
            'completed': 3,
            'canceled': 1,
            'returned': 0,
          },
          'finance': {
            'settledPayoutVnd': 2890000,
            'pendingPayoutVnd': 665000,
            'totalPlatformFeeVnd': 110000,
            'completedGmvVnd': 3500000,
          },
        },
        'buying': {
          'orders': {
            'total': 4,
            'processing': 1,
            'completed': 1,
            'canceled': 1,
            'returned': 1,
          },
          'finance': {
            'completedSpentVnd': 1025000,
            'heldAmountVnd': 325000,
            'refundedAmountVnd': 1050000,
          },
        },
      });

      expect(stats.period, '30D');
      expect(stats.selling.listings.available, 4);
      expect(stats.selling.finance.settledPayoutVnd, 2890000);
      expect(stats.buying.orders.total, 4);
      expect(stats.buying.finance.refundedAmountVnd, 1050000);

      final otp = PhoneOtpChallenge.fromJson({
        'verification': {
          'channel': 'SMS',
          'maskedTarget': '09******78',
          'expiresInSeconds': 300,
          'resendAfterSeconds': 60,
        },
      });
      expect(otp.channel, 'SMS');
      expect(otp.maskedTarget, '09******78');
      expect(otp.expiresInSeconds, 300);
      expect(otp.resendAfterSeconds, 60);
    });

    test(
      'AdminUserPage (E13), AdminListingDetail (E10) và Report videoUrl (E04)',
      () {
        final userPage = AdminUserPage.fromJson({
          'items': [
            {
              'id': 25,
              'role': 'USER',
              'status': 'RESTRICTED',
              'fullName': 'Nguyễn Văn B',
              'email': 'b@example.com',
              'phone': '0912345678',
              'emailVerified': true,
              'phoneVerified': true,
              'province': 'Thành phố Hồ Chí Minh',
              'ward': 'Phường Bến Thành',
              'createdAt': '2026-12-13T07:00:00Z',
              'activeRestriction': {
                'restrictionId': 7,
                'reportId': 14,
                'reason': 'Vi phạm quy định giao dịch',
                'restrictedBy': 1,
                'restrictedAt': '2026-12-23T08:00:00Z',
              },
              'moderation': {
                'pendingUserReportsCount': 0,
                'pendingReportsCount': 1,
                'totalReportsAgainstCount': 3,
                'totalRestrictionsCount': 2,
                'totalListingsCount': 5,
                'activeListingsCount': 2,
                'adminHiddenListingsCount': 1,
              },
              'canRestrict': false,
              'canReleaseRestriction': true,
            },
          ],
          'page': 0,
          'size': 20,
          'totalElements': 1,
          'hasNext': false,
        });

        expect(userPage.items, hasLength(1));
        expect(userPage.items.first.phoneVerified, isTrue);
        expect(userPage.items.first.activeRestriction?.restrictionId, 7);
        expect(userPage.items.first.moderation.pendingReportsCount, 1);
        expect(userPage.items.first.canReleaseRestriction, isTrue);

        final report = UserReportRecord.fromJson({
          'id': 9,
          'type': 'USER_REPORT',
          'status': 'PENDING',
          'reporterId': 12,
          'reportedUserId': 25,
          'content': null,
          'evidenceImages': [],
          'evidenceVideoUrl': 'https://r2.example.com/report-9.mp4',
          'createdAt': '2026-12-23T08:00:00Z',
        });
        expect(report.evidenceVideoUrl, 'https://r2.example.com/report-9.mp4');
      },
    );

    test(
      'Nhãn trạng thái trả hàng 24h, hủy PICKUP_FAILED và 4 NotificationType mới',
      () {
        expect(
          returnStatusLabel('PENDING_SELLER_RESPONSE'),
          'Chờ người bán phản hồi',
        );
        expect(cancelCodeLabel('PICKUP_FAILED'), 'Lấy hàng thất bại');
        expect(
          shippingEventLabel('RETURN_SELLER_AGREED'),
          'Người bán đồng ý trả hàng',
        );
        expect(
          shippingEventLabel('RETURN_SELLER_DISPUTED'),
          'Người bán gửi phản biện trả hàng',
        );
        expect(
          shippingEventLabel('RETURN_SELLER_RESPONSE_EXPIRED'),
          'Quá hạn phản hồi, chuyển bộ phận hỗ trợ xử lý',
        );
        expect(notificationTypeLabel('ORDER_CREATED'), 'Đơn hàng mới');
        expect(
          notificationTypeLabel('RETURN_SELLER_AGREED'),
          'Người bán đồng ý trả hàng',
        );
        expect(
          notificationTypeLabel('RETURN_SELLER_DISPUTED'),
          'Người bán phản biện trả hàng',
        );
        expect(
          notificationTypeLabel('RETURN_SELLER_RESPONSE_EXPIRED'),
          'Quá hạn 24h phản hồi trả hàng',
        );
        expect(
          notificationTypeLabel('REFUND_PENDING'),
          'Đơn hàng đang chờ hoàn tiền',
        );
        expect(
          notificationTypeLabel('PAYMENT_REFUNDED'),
          'Đã hoàn tiền VNPay muộn',
        );
      },
    );
  });

  group('Wave 3: VietQR EMVCo/NAPAS 247 & Financial Reconciliation Models', () {
    test(
      'VietQrBuilder tính đúng CRC16-CCITT chuẩn ISO/IEC 13239 (123456789 -> 29B1)',
      () {
        expect(VietQrBuilder.crc16Ccitt('123456789'), '29B1');
      },
    );

    test(
      'VietQrBuilder sinh đúng chuỗi VietQR động  và chuẩn hóa nội dung tiếng Việt',
      () {
        final qr = VietQrBuilder.build(
          bankBin: '970436',
          accountNumber: '0123456789',
          amount: 475000,
          addInfo: 'Quyết toán đơn #101 - Nguyễn Văn Đạt',
        );

        expect(qr.startsWith('000201010212'), isTrue);
        expect(qr, contains('A000000727'));
        expect(qr, contains('000697043601100123456789'));
        expect(qr, contains('0208QRIBFTTA'));
        expect(qr, contains('5303704'));
        expect(qr, contains('5406475000'));
        expect(qr, contains('5802VN'));
        expect(qr, contains('QUYET TOAN DON 101 - NGUYEN VAN DAT'));

        // Kiểm tra 4 ký tự CRC cuối khớp đúng phần thân trước đó + "6304"
        final bodyPlusTag = qr.substring(0, qr.length - 4);
        final trailingCrc = qr.substring(qr.length - 4);
        expect(bodyPlusTag.endsWith('6304'), isTrue);
        expect(trailingCrc, VietQrBuilder.crc16Ccitt(bodyPlusTag));

        // Static QR (không có amount) phải mang Point of Initiation = 11 và không có tag 54
        final staticQr = VietQrBuilder.build(
          bankBin: '970422',
          accountNumber: '0987654321',
        );
        expect(staticQr.startsWith('000201010211'), isTrue);
        expect(staticQr, contains('53037045802VN'));
      },
    );

    test(
      'UserProfile, FinancialTransferRecord, LatePaymentRefundPage & Stats V1.5 đọc đúng JSON',
      () {
        final profile = UserProfile.fromJson({
          'id': 12,
          'role': 'USER',
          'status': 'ACTIVE',
          'fullName': 'Nguyễn Văn A',
          'email': 'a@example.com',
          'phone': '0912345678',
          'emailVerified': true,
          'phoneVerified': true,
          'avatarUrl': null,
          'addressLine': '123 Lê Lợi',
          'province': 'Thành phố Hồ Chí Minh',
          'ward': 'Phường Bến Thành',
          'createdAt': '2026-12-13T07:00:00Z',
          'updatedAt': '2026-12-13T07:05:00Z',
          'bankAccount': {
            'bankBin': '970436',
            'bankCode': 'VCB',
            'bankShortName': 'Vietcombank',
            'bankName': 'Ngân hàng TMCP Ngoại thương Việt Nam',
            'accountNumber': '0123456789',
            'accountHolder': 'NGUYEN VAN A',
          },
        });
        expect(profile.hasBankAccount, isTrue);
        expect(profile.bankAccount!.shortSummary, 'Vietcombank · 0123456789');

        final transfer = FinancialTransferRecord.fromJson({
          'id': 1,
          'orderId': 55,
          'paymentTransactionId': null,
          'transferType': 'SELLER_PAYOUT',
          'recipientUserId': 12,
          'recipientName': 'Nguyễn Văn A',
          'amount': 475000,
          'bankBin': '970436',
          'bankCode': 'VCB',
          'bankShortName': 'Vietcombank',
          'bankAccountNumber': '0123456789',
          'bankAccountHolder': 'NGUYEN VAN A',
          'transferReference': 'FT263649182736',
          'proofImageUrl': 'https://r2.example.com/proof.jpg',
          'note': 'Đã chuyển khoản',
          'processedBy': 1,
          'processedAt': '2026-12-30T08:00:00Z',
        });
        expect(transfer.transferTypeLabel, 'Quyết toán người bán');
        expect(transfer.hasProofImage, isTrue);
        expect(transfer.transferReference, 'FT263649182736');

        final latePage = LatePaymentRefundPage.fromJson({
          'items': [
            {
              'txId': 9,
              'orderId': 77,
              'listingTitle': 'iPhone 13 Pro',
              'buyerId': 20,
              'buyerName': 'Trần Thị B',
              'txnRef': 'REVO77T999',
              'gatewayTxnNo': '14500123',
              'amount': 5025000,
              'status': 'REFUND_REQUIRED',
              'paidAt': '2026-12-30T07:30:00Z',
              'refundBankAccount': {
                'bankBin': '970422',
                'bankCode': 'MB',
                'bankShortName': 'MBBank',
                'bankName': 'Ngân hàng TMCP Quân đội',
                'accountNumber': '9999888877',
                'accountHolder': 'TRAN THI B',
              },
              'canRefund': true,
              'transfer': null,
            },
          ],
          'page': 0,
          'size': 20,
          'totalElements': 1,
          'hasNext': false,
        });
        expect(latePage.items, hasLength(1));
        expect(latePage.items.first.canRefund, isTrue);
        expect(latePage.items.first.refundBankAccount?.bankCode, 'MB');

        final stats = AdminStatistics.fromJson({
          'cod': {
            'HELD': {'orderCount': 1, 'amountVnd': 500000},
            'SETTLED': {'orderCount': 2, 'amountVnd': 1000000},
            'REFUND_PENDING': {'orderCount': 1, 'amountVnd': 300000},
            'REFUNDED': {'orderCount': 1, 'amountVnd': 200000},
          },
          'revenue': {
            'recognized': {
              'orderCount': 2,
              'gmvVnd': 950000,
              'platformFeeVnd': 47500,
              'shippingFeeVnd': 50000,
              'sellerPayoutVnd': 902500,
            },
            'pendingSettlement': {
              'orderCount': 1,
              'gmvVnd': 475000,
              'estimatedPlatformFeeVnd': 23750,
              'shippingFeeVnd': 25000,
              'estimatedSellerPayoutVnd': 451250,
            },
            'refundPending': {'orderCount': 1, 'refundedAmountVnd': 300000},
            'refunded': {'orderCount': 1, 'refundedAmountVnd': 200000},
            'latePaymentRefundRequired': {
              'transactionCount': 1,
              'amountVnd': 5025000,
            },
          },
        });
        expect(stats.cod.refundPending.orderCount, 1);
        expect(stats.cod.refundPending.amountVnd, 300000);
        expect(stats.revenue.refundPending.refundedAmountVnd, 300000);
        expect(stats.revenue.latePaymentRefundRequired.transactionCount, 1);
        expect(stats.revenue.latePaymentRefundRequired.amountVnd, 5025000);

        final userStats = UserStatistics.fromJson({
          'period': 'ALL',
          'selling': {},
          'buying': {
            'orders': {},
            'finance': {
              'completedSpentVnd': 1000000,
              'heldAmountVnd': 500000,
              'refundPendingAmountVnd': 350000,
              'refundedAmountVnd': 200000,
            },
          },
        });
        expect(userStats.buying.finance.refundPendingAmountVnd, 350000);
        expect(AppColors.toneForStatus('REFUND_PENDING'), StatusTone.warning);
      },
    );
  });
}
