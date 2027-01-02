import '../../../core/network/api_client.dart';
import '../../profile/models/user_profile.dart';
import '../models/bank_models.dart';

class BankService {
  final _dio = ApiClient.instance.dio;
  final _publicDio = ApiClient.instance.publicDio;

  Future<List<BankItem>> getBanks({String? query}) async {
    final trimmed = query?.trim();
    final response = await _publicDio.get(
      '/banks',
      queryParameters: {
        if (trimmed != null && trimmed.isNotEmpty) 'q': trimmed,
      },
    );

    final data = response.data as Map<String, dynamic>;
    final items = data['items'] as List? ?? [];
    return items
        .map((item) => BankItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<UserProfile> updateMyBankAccount({
    required String bankBin,
    required String accountNumber,
    required String accountHolder,
  }) async {
    final response = await _dio.put(
      '/users/me/bank-account',
      data: {
        'bankBin': bankBin.trim(),
        'accountNumber': accountNumber.trim(),
        'accountHolder': accountHolder.trim(),
      },
    );

    return UserProfile.fromJson(response.data as Map<String, dynamic>);
  }
}
