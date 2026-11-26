class RegistrationVerification {
  final int userId;
  final String maskedTarget;
  final DateTime expiresAt;
  final DateTime resendAt;

  const RegistrationVerification({
    required this.userId,
    required this.maskedTarget,
    required this.expiresAt,
    required this.resendAt,
  });

  factory RegistrationVerification.fromApi(
    int userId,
    Map<String, dynamic> json,
  ) {
    final now = DateTime.now();

    return RegistrationVerification(
      userId: userId,
      maskedTarget: json['maskedTarget'] as String,
      expiresAt: now.add(Duration(seconds: json['expiresInSeconds'] as int)),
      resendAt: now.add(Duration(seconds: json['resendAfterSeconds'] as int)),
    );
  }

  factory RegistrationVerification.fromJson(Map<String, dynamic> json) {
    return RegistrationVerification(
      userId: json['userId'] as int,
      maskedTarget: json['maskedTarget'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      resendAt: DateTime.parse(json['resendAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'maskedTarget': maskedTarget,
      'expiresAt': expiresAt.toIso8601String(),
      'resendAt': resendAt.toIso8601String(),
    };
  }
}
