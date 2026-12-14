import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:revo/core/network/api_error.dart';
import 'package:revo/features/admin/models/admin_models.dart';
import 'package:revo/features/auth/models/auth_session.dart';
import 'package:revo/features/listing/models/listing_models.dart';
import 'package:revo/features/location/models/location_models.dart';
import 'package:revo/features/profile/models/user_profile.dart';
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

    test('Đọc trạng thái COD', () {
      expect(codStatusLabel('HELD'), 'Đang giữ COD');
      expect(codStatusLabel('REFUNDED'), 'Đã hoàn tiền');
      expect(codStatusLabel('SETTLED'), 'Đã quyết toán');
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
      expect(paymentMethodLabel('COD'), 'Thanh toán khi nhận hàng (COD)');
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
        'Nhận thanh toán muộn (cần đối soát hoàn tiền)',
      );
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

    test('AdminAction.deliveryFailed và maxLength lý do 2000', () {
      expect(AdminAction.deliveryFailed.requiresTime, isFalse);
      expect(AdminAction.deliveryFailed.requiresReason, isTrue);
      expect(AdminAction.deliveryFailed.destructive, isTrue);
      expect(AdminAction.deliveryFailed.maxLength, 2000);
      expect(AdminAction.rejectReturn.maxLength, 2000);
      expect(AdminAction.restrictUser.maxLength, 2000);
      expect(AdminAction.releaseRestriction.maxLength, 2000);
      expect(AdminAction.hideListing.maxLength, 2000);
    });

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
    });
  });
}
