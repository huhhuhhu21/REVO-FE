import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../models/listing_models.dart';

class ListingService {
  final _dio = ApiClient.instance.dio;
  final _publicDio = ApiClient.instance.publicDio;

  Future<List<ProductCategory>> getCategories() async {
    final response = await _publicDio.get('/categories');

    final data = response.data as Map<String, dynamic>;

    return (data['items'] as List)
        .map((item) => ProductCategory.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<ListingPage> search({
    int page = 0,
    Map<String, dynamic> filters = const {},
  }) async {
    final response = await _publicDio.get(
      '/listings',
      queryParameters: {...filters, 'page': page, 'size': 20},
    );

    return ListingPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Listing> getDetail(int id) async {
    final response = await _dio.get('/listings/$id');

    return Listing.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ListingPage> getMyListings({
    int page = 0,
    String status = 'ALL',
  }) async {
    final response = await _dio.get(
      '/users/me/listings',
      queryParameters: {'page': page, 'size': 20, 'status': status},
    );

    return ListingPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ListingSeller> getSeller(int userId) async {
    final response = await _publicDio.get('/users/$userId/public-profile');

    return ListingSeller.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ListingPage> getSellerListings(
    int userId, {
    int page = 0,
    String status = 'ALL',
  }) async {
    final response = await _publicDio.get(
      '/users/$userId/listings',
      queryParameters: {'page': page, 'size': 20, 'status': status},
    );

    return ListingPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<UploadTicket> uploadImage(XFile image) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(image.path, filename: image.name),
    });

    final response = await _dio.post(
      '/media/images',
      queryParameters: {'purpose': 'LISTING_IMAGE'},
      data: formData,
    );

    return UploadTicket.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ListingSuggestion> suggest({
    required String description,
    required List<String> imageTokens,
    int? listingId,
  }) async {
    final response = await _dio.post(
      '/ai/listing-suggestions',
      data: {
        'descriptionInput': description,
        'imageUploadTokens': imageTokens,
        'listingId': ?listingId,
      },
      options: Options(receiveTimeout: const Duration(seconds: 60)),
    );

    return ListingSuggestion.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Listing> createListing(Map<String, dynamic> data) async {
    final response = await _dio.post('/listings', data: data);

    return Listing.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Listing> updateListing(int id, Map<String, dynamic> changes) async {
    final response = await _dio.patch('/listings/$id', data: changes);

    return Listing.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> deleteListing(int id) async {
    await _dio.delete('/listings/$id');
  }

  Future<Listing> hideListing(int id) async {
    final response = await _dio.post('/listings/$id/hide');

    return Listing.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Listing> restoreListing(int id) async {
    final response = await _dio.post('/listings/$id/restore');

    return Listing.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Listing> markSold(int id) async {
    final response = await _dio.post('/listings/$id/mark-sold');

    return Listing.fromJson(response.data as Map<String, dynamic>);
  }
}
