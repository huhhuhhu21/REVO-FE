class AuthUser {
  final int id;
  final String role;
  final String status;
  final String fullName;
  final bool emailVerified;
  final bool phoneVerified;

  const AuthUser({
    required this.id,
    required this.role,
    required this.status,
    required this.fullName,
    required this.emailVerified,
    required this.phoneVerified,
  });

  bool get isAdmin => role == 'ADMIN';

  bool get isShipper => role == 'SHIPPER';

  bool get isRestricted => status == 'RESTRICTED';

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as int,
      role: json['role'] as String,
      status: json['status'] as String,
      fullName: json['fullName'] as String,
      emailVerified: json['emailVerified'] == true,
      phoneVerified: json['phoneVerified'] == true,
    );
  }
}

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresInSeconds;
  final AuthUser user;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresInSeconds,
    required this.user,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      tokenType: json['tokenType'] as String,
      expiresInSeconds: json['expiresInSeconds'] as int,
      user: AuthUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}
