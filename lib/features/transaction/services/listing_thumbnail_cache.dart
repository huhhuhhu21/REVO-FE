import 'package:dio/dio.dart';

import '../../listing/services/listing_service.dart';

class _ThumbnailEntry {
  final String? url;
  final DateTime fetchedAt;

  const _ThumbnailEntry(this.url, this.fetchedAt);

  bool isExpired(Duration ttl) => DateTime.now().difference(fetchedAt) >= ttl;
}

/// Bộ nhớ đệm ảnh bìa sản phẩm theo `listingId` cho phân hệ Giao dịch
/// (vì DTO `ListingRef` của đơn hàng / yêu cầu mua không trả trực tiếp `thumbnailUrl`,
/// đồng thời URL ảnh ký tạm có thời hạn nên cần TTL và làm mới khi hết hạn).
class ListingThumbnailCache {
  ListingThumbnailCache._();

  static const Duration _ttl = Duration(minutes: 10);

  static final _listingService = ListingService();
  static final Map<int, _ThumbnailEntry> _cache = {};
  static final Map<int, Future<String?>> _inFlight = {};
  static final Map<int, String> _retriedFailedUrls = {};

  static String? getCached(int? listingId) {
    if (listingId == null) return null;
    final entry = _cache[listingId];
    if (entry == null || entry.isExpired(_ttl)) return null;
    return entry.url;
  }

  static void invalidate(int listingId) {
    _cache.remove(listingId);
  }

  static void clear() {
    _cache.clear();
    _retriedFailedUrls.clear();
  }

  static Future<String?> fetch(int listingId, {bool forceRefresh = false}) {
    final cached = _cache[listingId];
    if (!forceRefresh && cached != null && !cached.isExpired(_ttl)) {
      return Future.value(cached.url);
    }

    final pending = _inFlight[listingId];
    if (pending != null) return pending;

    final future = _listingService
        .getDetail(listingId)
        .then<String?>((listing) {
          final url = listing.coverUrl?.trim();
          final resolved = (url != null && url.isNotEmpty) ? url : null;
          _cache[listingId] = _ThumbnailEntry(resolved, DateTime.now());
          if (resolved != null && _retriedFailedUrls[listingId] != resolved) {
            _retriedFailedUrls.remove(listingId);
          }
          return resolved;
        })
        .catchError((Object e) {
          final status = e is DioException ? e.response?.statusCode : null;
          if (status == 403 || status == 404 || status == 410) {
            _cache[listingId] = _ThumbnailEntry(null, DateTime.now());
          }
          return null;
        })
        .whenComplete(() {
          _inFlight.remove(listingId);
        });

    _inFlight[listingId] = future;
    return future;
  }

  /// Tự làm mới URL ảnh tối đa 1 lần cho mỗi URL bị lỗi (VD: presigned URL hết hạn).
  static Future<bool> refreshAfterImageError(
    int listingId,
    String failedUrl,
  ) async {
    final trimmed = failedUrl.trim();
    if (trimmed.isEmpty) return false;
    if (_retriedFailedUrls[listingId] == trimmed) {
      return false;
    }

    _retriedFailedUrls[listingId] = trimmed;
    _cache.remove(listingId);
    final nextUrl = await fetch(listingId, forceRefresh: true);
    return nextUrl != null && nextUrl.isNotEmpty && nextUrl != trimmed;
  }

  static Future<bool> prefetchAll(
    Iterable<int> listingIds, {
    bool forceRefresh = false,
  }) async {
    final targets = listingIds.toSet().where((id) {
      if (forceRefresh) return true;
      final entry = _cache[id];
      return entry == null || entry.isExpired(_ttl);
    }).toList();
    if (targets.isEmpty) return false;

    await Future.wait(
      targets.map((id) => fetch(id, forceRefresh: forceRefresh)),
    );
    return true;
  }
}
