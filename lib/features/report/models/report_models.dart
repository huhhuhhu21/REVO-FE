class UserReportRecord {
  final int id;
  final String type;
  final String status;
  final int reporterId;
  final int? reportedUserId;
  final int? orderId;
  final String? content;
  final List<String> evidenceImages;
  final String? evidenceVideoUrl;
  final String? resolutionAction;
  final String? resolutionReason;
  final int? resolvedBy;
  final String? createdAt;
  final String? resolvedAt;

  const UserReportRecord({
    required this.id,
    required this.type,
    required this.status,
    required this.reporterId,
    this.reportedUserId,
    this.orderId,
    this.content,
    this.evidenceImages = const [],
    this.evidenceVideoUrl,
    this.resolutionAction,
    this.resolutionReason,
    this.resolvedBy,
    this.createdAt,
    this.resolvedAt,
  });

  bool get isPending => status == 'PENDING';

  bool get isResolved => status == 'RESOLVED';

  bool get isOrderComplaint => type == 'ORDER_COMPLAINT';

  String get typeLabel => reportTypeLabel(type);

  String get statusLabel => reportStatusLabel(status);

  String get resolutionActionLabel =>
      reportResolutionActionLabel(resolutionAction);

  factory UserReportRecord.fromJson(Map<String, dynamic> json) {
    return UserReportRecord(
      id: (json['id'] as num).toInt(),
      type: json['type'] as String? ?? '',
      status: json['status'] as String? ?? '',
      reporterId: (json['reporterId'] as num?)?.toInt() ?? 0,
      reportedUserId: (json['reportedUserId'] as num?)?.toInt(),
      orderId: (json['orderId'] as num?)?.toInt(),
      content: json['content'] as String?,
      evidenceImages: List<String>.from(json['evidenceImages'] as List? ?? []),
      evidenceVideoUrl: json['evidenceVideoUrl'] as String?,
      resolutionAction: json['resolutionAction'] as String?,
      resolutionReason: json['resolutionReason'] as String?,
      resolvedBy: (json['resolvedBy'] as num?)?.toInt(),
      createdAt: json['createdAt'] as String?,
      resolvedAt: json['resolvedAt'] as String?,
    );
  }
}

class ReportPage {
  final List<UserReportRecord> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const ReportPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory ReportPage.fromJson(Map<String, dynamic> json) {
    return ReportPage(
      items: (json['items'] as List? ?? [])
          .map(
            (item) => UserReportRecord.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

class ResolveReportResult {
  final UserReportRecord report;
  final String restrictionEffect;
  final int? restrictionId;

  const ResolveReportResult({
    required this.report,
    required this.restrictionEffect,
    this.restrictionId,
  });

  factory ResolveReportResult.fromJson(Map<String, dynamic> json) {
    return ResolveReportResult(
      report: UserReportRecord.fromJson(json['report'] as Map<String, dynamic>),
      restrictionEffect: json['restrictionEffect'] as String? ?? 'NONE',
      restrictionId: (json['restrictionId'] as num?)?.toInt(),
    );
  }
}

String reportTypeLabel(String type) {
  return switch (type) {
    'ALL' => 'Tất cả',
    'USER_REPORT' => 'Báo cáo người dùng',
    'ORDER_COMPLAINT' => 'Khiếu nại đơn hàng',
    _ => type,
  };
}

String reportStatusLabel(String status) {
  return switch (status) {
    'ALL' => 'Tất cả',
    'PENDING' => 'Chờ xử lý',
    'RESOLVED' => 'Đã giải quyết',
    _ => status,
  };
}

String reportResolutionActionLabel(String? action) {
  return switch (action) {
    'IGNORE' => 'Bỏ qua / Không vi phạm',
    'RESTRICT_USER' => 'Hạn chế tài khoản',
    null || '' => 'Chưa xử lý',
    _ => action,
  };
}

String restrictionEffectLabel(String effect) {
  return switch (effect) {
    'CREATED' => 'Đã tạo hạn chế tài khoản mới',
    'ALREADY_ACTIVE' => 'Tài khoản đã đang trong diện bị hạn chế',
    'NONE' => 'Không áp dụng hạn chế tài khoản',
    _ => effect,
  };
}
