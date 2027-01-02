import '../../bank/models/bank_models.dart';
import '../../listing/models/listing_models.dart';

class UserProfile {
  final int id;
  final String role;
  final String status;
  final String fullName;
  final String? email;
  final String? phone;
  final bool emailVerified;
  final bool phoneVerified;
  final String? avatarUrl;
  final String? addressLine;
  final String? province;
  final String? ward;
  final DateTime createdAt;
  final DateTime updatedAt;
  final UserReputation? reputation;
  final BankAccountInfo? bankAccount;

  const UserProfile({
    required this.id,
    required this.role,
    required this.status,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.emailVerified,
    required this.phoneVerified,
    required this.avatarUrl,
    required this.addressLine,
    required this.province,
    required this.ward,
    required this.createdAt,
    required this.updatedAt,
    this.reputation,
    this.bankAccount,
  });

  bool get isAdmin => role == 'ADMIN';

  bool get isShipper => role == 'SHIPPER';

  bool get isRestricted => status == 'RESTRICTED';

  bool get hasPhone => phone != null && phone!.trim().isNotEmpty;

  bool get hasBankAccount => bankAccount != null;

  bool get hasDeliveryAddress =>
      addressLine?.trim().isNotEmpty == true &&
      province?.trim().isNotEmpty == true &&
      ward?.trim().isNotEmpty == true;

  String get fullAddress {
    final parts = [
      addressLine,
      ward,
      province,
    ].whereType<String>().where((value) => value.trim().isNotEmpty);

    return parts.join(', ');
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as int,
      role: json['role'] as String,
      status: json['status'] as String,
      fullName: json['fullName'] as String,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      emailVerified: json['emailVerified'] == true,
      phoneVerified: json['phoneVerified'] == true,
      avatarUrl: json['avatarUrl'] as String?,
      addressLine: json['addressLine'] as String?,
      province: json['province'] as String?,
      ward: json['ward'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      reputation: json['reputation'] is Map<String, dynamic>
          ? UserReputation.fromJson(json['reputation'] as Map<String, dynamic>)
          : null,
      bankAccount: BankAccountInfo.tryParse(json['bankAccount']),
    );
  }
}
