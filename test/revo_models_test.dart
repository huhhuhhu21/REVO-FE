import 'package:flutter_test/flutter_test.dart';

import 'package:revo/features/listing/models/listing_models.dart';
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
  });
}
