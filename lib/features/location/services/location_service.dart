import '../../../core/network/api_client.dart';
import '../models/location_models.dart';

class LocationService {
  final _dio = ApiClient.instance.dio;
  final _publicDio = ApiClient.instance.publicDio;

  static ServiceWardList? _cachedAllWards;
  static Future<ServiceWardList>? _pendingAllWards;

  static void clearCache() {
    _cachedAllWards = null;
    _pendingAllWards = null;
  }

  Future<ServiceWardList> getWards({
    String? zone,
    String? query,
    bool forceRefresh = false,
  }) async {
    final normalizedZone = zone?.trim();
    final normalizedQuery = query?.trim();
    final isDefaultRequest =
        (normalizedZone == null || normalizedZone.isEmpty) &&
        (normalizedQuery == null || normalizedQuery.isEmpty);

    if (isDefaultRequest && !forceRefresh) {
      if (_cachedAllWards != null) {
        return _cachedAllWards!;
      }
      if (_pendingAllWards != null) {
        return _pendingAllWards!;
      }
    }

    final future = _fetchWards(
      zone: normalizedZone,
      query: normalizedQuery,
      cacheAsDefault: isDefaultRequest,
    );

    if (isDefaultRequest) {
      _pendingAllWards = future;
      future.whenComplete(() {
        if (identical(_pendingAllWards, future)) {
          _pendingAllWards = null;
        }
      });
    }

    return future;
  }

  Future<ServiceWardList> _fetchWards({
    String? zone,
    String? query,
    required bool cacheAsDefault,
  }) async {
    final response = await _publicDio.get(
      '/locations/wards',
      queryParameters: {
        if (zone != null && zone.isNotEmpty) 'zone': zone,
        if (query != null && query.isNotEmpty) 'q': query,
      },
    );

    final result = ServiceWardList.fromJson(
      response.data as Map<String, dynamic>,
    );

    if (cacheAsDefault) {
      _cachedAllWards = result;
    }

    return result;
  }

  Future<ShippingFeeQuote> quoteShippingFee({
    required int listingId,
    required String deliveryWard,
  }) async {
    final response = await _dio.get(
      '/locations/shipping-fee',
      queryParameters: {
        'listingId': listingId,
        'deliveryWard': deliveryWard.trim(),
      },
    );

    return ShippingFeeQuote.fromJson(response.data as Map<String, dynamic>);
  }
}
