import '../../listing/models/listing_models.dart';
import '../../transaction/models/transaction_models.dart';

class AdminPage {
  final List<TransactionRecord> items;
  final int page;
  final int totalElements;
  final bool hasNext;

  const AdminPage({
    required this.items,
    required this.page,
    required this.totalElements,
    required this.hasNext,
  });

  factory AdminPage.fromJson(Map<String, dynamic> json) {
    return AdminPage(
      items: (json['items'] as List? ?? [])
          .map((item) => TransactionRecord(item as Map<String, dynamic>))
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

enum AdminAction {
  pickup('Xác nhận lấy hàng', 'Mã đơn hàng'),
  pickupFailed('Báo lấy hàng thất bại', 'Mã đơn hàng'),
  deliver('Xác nhận giao hàng', 'Mã đơn hàng'),
  deliveryFailed('Báo giao thất bại', 'Mã đơn hàng'),
  completeReturnShipping('Xác nhận chuyển hoàn', 'Mã đơn hàng'),
  settleCod('Quyết toán COD thủ công', 'Mã đơn hàng'),
  approveReturn('Chấp nhận trả hàng', 'Mã yêu cầu trả hàng'),
  rejectReturn('Từ chối trả hàng', 'Mã yêu cầu trả hàng'),
  returnHandover('Xác nhận bàn giao hàng trả', 'Mã yêu cầu trả hàng'),
  returnHandoverFailed('Báo bàn giao hàng trả thất bại', 'Mã yêu cầu trả hàng'),
  returnReceipt('Xác nhận nhận lại hàng', 'Mã yêu cầu trả hàng'),
  restrictUser('Hạn chế tài khoản', 'ID người dùng'),
  releaseRestriction('Gỡ hạn chế', 'Mã hạn chế'),
  hideListing('Ẩn bài đăng', 'ID bài đăng'),
  unhideListing('Bỏ ẩn bài đăng', 'ID bài đăng');

  final String label;
  final String idLabel;

  const AdminAction(this.label, this.idLabel);

  bool get requiresTime => switch (this) {
    pickup ||
    deliver ||
    completeReturnShipping ||
    returnHandover ||
    returnReceipt => true,
    _ => false,
  };

  bool get requiresReason => switch (this) {
    rejectReturn ||
    restrictUser ||
    releaseRestriction ||
    hideListing ||
    unhideListing ||
    pickupFailed ||
    deliveryFailed ||
    returnHandoverFailed => true,
    _ => false,
  };

  bool get destructive => switch (this) {
    rejectReturn ||
    restrictUser ||
    hideListing ||
    pickupFailed ||
    deliveryFailed ||
    returnHandoverFailed => true,
    _ => false,
  };

  int? get maxLength {
    if (requiresTime || this == settleCod) return 500;

    if (requiresReason || this == approveReturn) return 2000;

    return null;
  }

  String get description => switch (this) {
    pickup => 'Xác nhận đơn vị vận chuyển đã nhận hàng từ người bán.',
    pickupFailed =>
      'Ghi nhận lấy hàng thất bại, tự động hủy đơn, mở lại bài bán '
          'và hoàn tiền nếu là đơn VNPay.',
    deliver => 'Xác nhận người mua đã nhận hàng và ghi nhận thu COD (nếu có).',
    deliveryFailed =>
      'Ghi nhận giao hàng thất bại và chuyển đơn sang trạng thái '
          'chờ chuyển hoàn về người bán (xác nhận chuyển hoàn tại tab Đơn hàng).',
    completeReturnShipping =>
      'Xác nhận hàng đã được chuyển hoàn về người bán '
          '(sau khi giao thất bại hoặc hủy khi đang giao).',
    settleCod =>
      'Quyết toán COD sớm cho đơn hàng đã hoàn thành mà không cần chờ đủ 72 giờ.',
    approveReturn =>
      'Chấp nhận yêu cầu và cho phép người mua bàn giao hàng trả.',
    rejectReturn => 'Từ chối yêu cầu trả hàng. Cần ghi rõ lý do.',
    returnHandover =>
      'Xác nhận người mua đã bàn giao hàng trả cho đơn vị vận chuyển.',
    returnHandoverFailed =>
      'Ghi nhận bàn giao hàng trả thất bại (người mua không giao hàng trả). '
          'Yêu cầu trả hàng sẽ kết thúc và đơn hàng tiếp tục luồng hoàn thành/quyết toán.',
    returnReceipt =>
      'Xác nhận người bán đã nhận lại hàng. ',
    restrictUser =>
      'Hạn chế tài khoản và xử lý các giao dịch liên quan '
          'theo quy tắc',
    releaseRestriction => 'Gỡ hạn chế tài khoản nếu đáp ứng đủ điều kiện.',
    hideListing =>
      'Ẩn bài đăng khỏi hệ thống. Thao tác có thể ảnh hưởng '
          'đến các yêu cầu mua và đơn hàng liên quan.',
    unhideListing =>
      'Gỡ cờ ẩn vi phạm của quản trị viên đối với bài đăng. '
          'Trạng thái gốc của bài đăng được giữ nguyên.',
  };
}

String adminListingStatusLabel(String status) {
  return switch (status) {
    'ALL' => 'Tất cả',
    'AVAILABLE' => 'Đang bán',
    'IN_TRANSACTION' => 'Đang giao dịch',
    'HIDDEN' => 'Đã ẩn',
    'SOLD' => 'Đã bán',
    _ => status,
  };
}

String adminHiddenReasonLabel(String? reasonType) {
  return switch (reasonType) {
    'SELLER' => 'Người bán tự ẩn',
    'RETURNED' => 'Ẩn sau trả hàng',
    null || '' => '',
    _ => reasonType,
  };
}

class ModerationRecord {
  final int id;
  final String action;
  final String reason;
  final int adminId;
  final String? createdAt;

  const ModerationRecord({
    required this.id,
    required this.action,
    required this.reason,
    required this.adminId,
    this.createdAt,
  });

  bool get isHide => action == 'HIDE';

  String get actionLabel => switch (action) {
    'HIDE' => 'Ẩn bài đăng',
    'UNHIDE' => 'Bỏ ẩn bài đăng',
    _ => action,
  };

  factory ModerationRecord.fromJson(Map<String, dynamic> json) {
    return ModerationRecord(
      id: (json['id'] as num).toInt(),
      action: json['action'] as String,
      reason: json['reason'] as String? ?? '',
      adminId: (json['adminId'] as num).toInt(),
      createdAt: json['createdAt'] as String?,
    );
  }
}

class AdminListingItem {
  final int id;
  final int sellerId;
  final String sellerName;
  final String title;
  final int listedPrice;
  final String itemCondition;
  final String? conditionGrade;
  final String? brand;
  final bool allowNegotiation;
  final ProductCategory category;
  final String province;
  final String ward;
  final String? thumbnailUrl;
  final String? videoUrl;
  final String status;
  final String? hiddenReasonType;
  final bool isAdminHidden;
  final bool isDeleted;
  final ModerationRecord? currentModeration;
  final String? createdAt;
  final String? updatedAt;

  const AdminListingItem({
    required this.id,
    required this.sellerId,
    required this.sellerName,
    required this.title,
    required this.listedPrice,
    required this.itemCondition,
    this.conditionGrade,
    this.brand,
    this.allowNegotiation = true,
    required this.category,
    required this.province,
    required this.ward,
    this.thumbnailUrl,
    this.videoUrl,
    required this.status,
    this.hiddenReasonType,
    required this.isAdminHidden,
    required this.isDeleted,
    this.currentModeration,
    this.createdAt,
    this.updatedAt,
  });

  String get statusLabel => adminListingStatusLabel(status);

  String get conditionLabel =>
      itemCondition == 'NEW' ? 'Mới' : 'Đã qua sử dụng';

  String get location => '$ward, $province';

  bool get hasVideo => videoUrl != null && videoUrl!.trim().isNotEmpty;

  factory AdminListingItem.fromJson(Map<String, dynamic> json) {
    return AdminListingItem(
      id: (json['id'] as num).toInt(),
      sellerId: (json['sellerId'] as num).toInt(),
      sellerName: json['sellerName'] as String? ?? '',
      title: json['title'] as String? ?? '',
      listedPrice: (json['listedPrice'] as num?)?.toInt() ?? 0,
      itemCondition: json['itemCondition'] as String? ?? 'USED',
      conditionGrade: json['conditionGrade'] as String?,
      brand: json['brand'] as String?,
      allowNegotiation: json['allowNegotiation'] != false,
      category: ProductCategory.fromJson(
        json['category'] as Map<String, dynamic>,
      ),
      province: json['province'] as String? ?? '',
      ward: json['ward'] as String? ?? '',
      thumbnailUrl: json['thumbnailUrl'] as String?,
      videoUrl: json['videoUrl'] as String?,
      status: json['status'] as String? ?? '',
      hiddenReasonType: json['hiddenReasonType'] as String?,
      isAdminHidden: json['isAdminHidden'] == true,
      isDeleted: json['isDeleted'] == true,
      currentModeration: json['currentModeration'] is Map<String, dynamic>
          ? ModerationRecord.fromJson(
              json['currentModeration'] as Map<String, dynamic>,
            )
          : null,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

class AdminListingPage {
  final List<AdminListingItem> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const AdminListingPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory AdminListingPage.fromJson(Map<String, dynamic> json) {
    return AdminListingPage(
      items: (json['items'] as List? ?? [])
          .map(
            (item) => AdminListingItem.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

class AdminListingSeller {
  final int id;
  final String fullName;
  final String? avatarUrl;
  final String status;

  const AdminListingSeller({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    required this.status,
  });

  factory AdminListingSeller.fromJson(Map<String, dynamic> json) {
    return AdminListingSeller(
      id: (json['id'] as num).toInt(),
      fullName: json['fullName'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      status: json['status'] as String? ?? '',
    );
  }
}

class AdminListingDetail {
  final int id;
  final AdminListingSeller seller;
  final ProductCategory category;
  final String title;
  final String? description;
  final int listedPrice;
  final String itemCondition;
  final String? conditionGrade;
  final String? brand;
  final String warrantyType;
  final String? warrantyUntil;
  final String? includedAccessories;
  final bool hasDefects;
  final String? knownDefects;
  final bool allowNegotiation;
  final String province;
  final String ward;
  final List<ListingImage> images;
  final String? videoUrl;
  final String status;
  final String? hiddenReasonType;
  final bool isAdminHidden;
  final bool isDeleted;
  final ModerationRecord? currentModeration;
  final List<ModerationRecord> moderationHistory;
  final bool canHide;
  final bool canUnhide;
  final String? createdAt;
  final String? updatedAt;

  const AdminListingDetail({
    required this.id,
    required this.seller,
    required this.category,
    required this.title,
    this.description,
    required this.listedPrice,
    required this.itemCondition,
    this.conditionGrade,
    this.brand,
    this.warrantyType = 'NONE',
    this.warrantyUntil,
    this.includedAccessories,
    this.hasDefects = false,
    this.knownDefects,
    this.allowNegotiation = true,
    required this.province,
    required this.ward,
    required this.images,
    this.videoUrl,
    required this.status,
    this.hiddenReasonType,
    required this.isAdminHidden,
    required this.isDeleted,
    this.currentModeration,
    required this.moderationHistory,
    required this.canHide,
    required this.canUnhide,
    this.createdAt,
    this.updatedAt,
  });

  String get statusLabel => adminListingStatusLabel(status);

  String get conditionLabel =>
      itemCondition == 'NEW' ? 'Mới' : 'Đã qua sử dụng';

  String get location => '$ward, $province';

  bool get hasVideo => videoUrl != null && videoUrl!.trim().isNotEmpty;

  factory AdminListingDetail.fromJson(Map<String, dynamic> json) {
    final images =
        (json['images'] as List? ?? [])
            .map((item) => ListingImage.fromJson(item as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final history = (json['moderationHistory'] as List? ?? [])
        .map((item) => ModerationRecord.fromJson(item as Map<String, dynamic>))
        .toList();

    return AdminListingDetail(
      id: (json['id'] as num).toInt(),
      seller: AdminListingSeller.fromJson(
        json['seller'] as Map<String, dynamic>,
      ),
      category: ProductCategory.fromJson(
        json['category'] as Map<String, dynamic>,
      ),
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      listedPrice: (json['listedPrice'] as num?)?.toInt() ?? 0,
      itemCondition: json['itemCondition'] as String? ?? 'USED',
      conditionGrade: json['conditionGrade'] as String?,
      brand: json['brand'] as String?,
      warrantyType: json['warrantyType'] as String? ?? 'NONE',
      warrantyUntil: json['warrantyUntil'] as String?,
      includedAccessories: json['includedAccessories'] as String?,
      hasDefects: json['hasDefects'] == true,
      knownDefects: json['knownDefects'] as String?,
      allowNegotiation: json['allowNegotiation'] != false,
      province: json['province'] as String? ?? '',
      ward: json['ward'] as String? ?? '',
      images: images,
      videoUrl: json['videoUrl'] as String?,
      status: json['status'] as String? ?? '',
      hiddenReasonType: json['hiddenReasonType'] as String?,
      isAdminHidden: json['isAdminHidden'] == true,
      isDeleted: json['isDeleted'] == true,
      currentModeration: json['currentModeration'] is Map<String, dynamic>
          ? ModerationRecord.fromJson(
              json['currentModeration'] as Map<String, dynamic>,
            )
          : null,
      moderationHistory: history,
      canHide: json['canHide'] == true,
      canUnhide: json['canUnhide'] == true,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

class AdminCategory {
  final int id;
  final String name;
  final String status;
  final String? createdAt;
  final String? updatedAt;

  const AdminCategory({
    required this.id,
    required this.name,
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  bool get isActive => status == 'ACTIVE';

  String get statusLabel => isActive ? 'Đang dùng' : 'Ngừng sử dụng';

  factory AdminCategory.fromJson(Map<String, dynamic> json) {
    return AdminCategory(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      status: json['status'] as String? ?? 'ACTIVE',
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

class AdminCategoryPage {
  final List<AdminCategory> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const AdminCategoryPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory AdminCategoryPage.fromJson(Map<String, dynamic> json) {
    return AdminCategoryPage(
      items: (json['items'] as List? ?? [])
          .map((item) => AdminCategory.fromJson(item as Map<String, dynamic>))
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}

class AdminUserActiveRestriction {
  final int restrictionId;
  final int? reportId;
  final String reason;
  final int? restrictedBy;
  final String? restrictedAt;

  const AdminUserActiveRestriction({
    required this.restrictionId,
    this.reportId,
    required this.reason,
    this.restrictedBy,
    this.restrictedAt,
  });

  factory AdminUserActiveRestriction.fromJson(Map<String, dynamic> json) {
    return AdminUserActiveRestriction(
      restrictionId: (json['restrictionId'] as num).toInt(),
      reportId: (json['reportId'] as num?)?.toInt(),
      reason: json['reason'] as String? ?? '',
      restrictedBy: (json['restrictedBy'] as num?)?.toInt(),
      restrictedAt: json['restrictedAt'] as String?,
    );
  }
}

class AdminUserModeration {
  final int pendingUserReportsCount;
  final int pendingReportsCount;
  final int totalReportsAgainstCount;
  final int totalRestrictionsCount;
  final int totalListingsCount;
  final int activeListingsCount;
  final int adminHiddenListingsCount;

  const AdminUserModeration({
    required this.pendingUserReportsCount,
    required this.pendingReportsCount,
    required this.totalReportsAgainstCount,
    required this.totalRestrictionsCount,
    required this.totalListingsCount,
    required this.activeListingsCount,
    required this.adminHiddenListingsCount,
  });

  factory AdminUserModeration.fromJson(Map<String, dynamic> json) {
    return AdminUserModeration(
      pendingUserReportsCount:
          (json['pendingUserReportsCount'] as num?)?.toInt() ?? 0,
      pendingReportsCount: (json['pendingReportsCount'] as num?)?.toInt() ?? 0,
      totalReportsAgainstCount:
          (json['totalReportsAgainstCount'] as num?)?.toInt() ?? 0,
      totalRestrictionsCount:
          (json['totalRestrictionsCount'] as num?)?.toInt() ?? 0,
      totalListingsCount: (json['totalListingsCount'] as num?)?.toInt() ?? 0,
      activeListingsCount: (json['activeListingsCount'] as num?)?.toInt() ?? 0,
      adminHiddenListingsCount:
          (json['adminHiddenListingsCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// DTO phần tử người dùng trong `E13 GET /admin/users`.
class AdminUserItem {
  final int id;
  final String role;
  final String status;
  final String fullName;
  final String? email;
  final String? phone;
  final bool emailVerified;
  final bool phoneVerified;
  final String? avatarUrl;
  final String? province;
  final String? ward;
  final String? createdAt;
  final String? updatedAt;
  final AdminUserActiveRestriction? activeRestriction;
  final AdminUserModeration moderation;
  final bool canRestrict;
  final bool canReleaseRestriction;

  const AdminUserItem({
    required this.id,
    required this.role,
    required this.status,
    required this.fullName,
    this.email,
    this.phone,
    required this.emailVerified,
    required this.phoneVerified,
    this.avatarUrl,
    this.province,
    this.ward,
    this.createdAt,
    this.updatedAt,
    this.activeRestriction,
    required this.moderation,
    required this.canRestrict,
    required this.canReleaseRestriction,
  });

  bool get isRestricted => status == 'RESTRICTED';

  bool get isAdmin => role == 'ADMIN';

  String get statusLabel => switch (status) {
    'ACTIVE' => 'Hoạt động',
    'RESTRICTED' => 'Đang hạn chế',
    'PENDING_VERIFICATION' => 'Chờ xác minh',
    _ => status,
  };

  factory AdminUserItem.fromJson(Map<String, dynamic> json) {
    return AdminUserItem(
      id: (json['id'] as num).toInt(),
      role: json['role'] as String? ?? 'USER',
      status: json['status'] as String? ?? 'ACTIVE',
      fullName: json['fullName'] as String? ?? '',
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      emailVerified: json['emailVerified'] == true,
      phoneVerified: json['phoneVerified'] == true,
      avatarUrl: json['avatarUrl'] as String?,
      province: json['province'] as String?,
      ward: json['ward'] as String?,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
      activeRestriction: json['activeRestriction'] is Map<String, dynamic>
          ? AdminUserActiveRestriction.fromJson(
              json['activeRestriction'] as Map<String, dynamic>,
            )
          : null,
      moderation: AdminUserModeration.fromJson(
        json['moderation'] as Map<String, dynamic>? ?? const {},
      ),
      canRestrict: json['canRestrict'] == true,
      canReleaseRestriction: json['canReleaseRestriction'] == true,
    );
  }
}

class AdminUserPage {
  final List<AdminUserItem> items;
  final int page;
  final int size;
  final int totalElements;
  final bool hasNext;

  const AdminUserPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.hasNext,
  });

  factory AdminUserPage.fromJson(Map<String, dynamic> json) {
    return AdminUserPage(
      items: (json['items'] as List? ?? [])
          .map((item) => AdminUserItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      page: (json['page'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 20,
      totalElements: (json['totalElements'] as num?)?.toInt() ?? 0,
      hasNext: json['hasNext'] == true,
    );
  }
}
