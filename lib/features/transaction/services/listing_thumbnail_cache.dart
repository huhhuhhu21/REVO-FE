import 'package:dio/dio.dart';

import '../../listing/services/listing_service.dart';

/// Bộ nhớ đệm ảnh bìa sản phẩm theo `listingId` cho phân hệ Giao dịch
/// (vì DTO `ListingRef` của đơn hàng / yêu cầu mua không trả trực tiếp `thumbnailUrl`).
class ListingThumbnailCache {
  ListingThumbnailCache._();

  static final _listingService = ListingService();
  static final Map<int, String?> _cache = {};
  static final Map<int, Future<String?>> _inFlight = {};

  static String? getCached(int? listingId) {
    if (listingId == null) return null;
    return _cache[listingId];
  }

  static Future<String?> fetch(int listingId) {
    if (_cache.containsKey(listingId)) {
      return Future.value(_cache[listingId]);
    }

    final pending = _inFlight[listingId];
    if (pending != null) return pending;

    final future = _listingService
        .getDetail(listingId)
        .then<String?>((listing) {
          final url = listing.coverUrl?.trim();
          final resolved = (url != null && url.isNotEmpty) ? url : null;
          _cache[listingId] = resolved;
          return resolved;
        })
        .catchError((Object e) {
          final status = e is DioException ? e.response?.statusCode : null;
          if (status == 403 || status == 404 || status == 410) {
            _cache[listingId] = null;
          }
          return null;
        })
        .whenComplete(() {
          _inFlight.remove(listingId);
        });

    _inFlight[listingId] = future;
    return future;
  }

  static Future<bool> prefetchAll(Iterable<int> listingIds) async {
    final missing = listingIds
        .toSet()
        .where((id) => !_cache.containsKey(id))
        .toList();
    if (missing.isEmpty) return false;

    await Future.wait(missing.map(fetch));
    return true;
  }
}
