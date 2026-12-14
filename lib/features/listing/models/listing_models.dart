class ProductCategory {
  final int id;
  final String name;
  final String? status;

  const ProductCategory({required this.id, required this.name, this.status});

  factory ProductCategory.fromJson(Map<String, dynamic> json) {
    return ProductCategory(
      id: json['id'] as int,
      name: json['name'] as String,
      status: json['status'] as String?,
    );
  }
}

class ListingImage {
  final int id;
  final String url;
  final int sortOrder;

  const ListingImage({
    required this.id,
    required this.url,
    required this.sortOrder,
  });

  factory ListingImage.fromJson(Map<String, dynamic> json) {
    return ListingImage(
      id: json['id'] as int,
      url: json['url'] as String,
      sortOrder: json['sortOrder'] as int,
    );
  }
}

double? _parseOptionalDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class SellerReputation {
  final int completedSalesCount;
  final int returnedSalesCount;
  final int sellerFaultCanceledCount;
  final double? fulfillmentRate;

  const SellerReputation({
    required this.completedSalesCount,
    required this.returnedSalesCount,
    required this.sellerFaultCanceledCount,
    this.fulfillmentRate,
  });

  factory SellerReputation.fromJson(Map<String, dynamic> json) {
    return SellerReputation(
      completedSalesCount: (json['completedSalesCount'] as num?)?.toInt() ?? 0,
      returnedSalesCount: (json['returnedSalesCount'] as num?)?.toInt() ?? 0,
      sellerFaultCanceledCount:
          (json['sellerFaultCanceledCount'] as num?)?.toInt() ?? 0,
      fulfillmentRate: _parseOptionalDouble(json['fulfillmentRate']),
    );
  }
}

class BuyerReputation {
  final int completedPurchasesCount;
  final int deliveryFailedCount;
  final int buyerFaultCanceledCount;
  final double? receiveRate;

  const BuyerReputation({
    required this.completedPurchasesCount,
    required this.deliveryFailedCount,
    required this.buyerFaultCanceledCount,
    this.receiveRate,
  });

  factory BuyerReputation.fromJson(Map<String, dynamic> json) {
    return BuyerReputation(
      completedPurchasesCount:
          (json['completedPurchasesCount'] as num?)?.toInt() ?? 0,
      deliveryFailedCount: (json['deliveryFailedCount'] as num?)?.toInt() ?? 0,
      buyerFaultCanceledCount:
          (json['buyerFaultCanceledCount'] as num?)?.toInt() ?? 0,
      receiveRate: _parseOptionalDouble(json['receiveRate']),
    );
  }
}

class UserReputation {
  final int totalCompletedOrders;
  final SellerReputation seller;
  final BuyerReputation buyer;

  const UserReputation({
    required this.totalCompletedOrders,
    required this.seller,
    required this.buyer,
  });

  factory UserReputation.fromJson(Map<String, dynamic> json) {
    return UserReputation(
      totalCompletedOrders:
          (json['totalCompletedOrders'] as num?)?.toInt() ?? 0,
      seller: SellerReputation.fromJson(
        json['seller'] as Map<String, dynamic>? ?? const {},
      ),
      buyer: BuyerReputation.fromJson(
        json['buyer'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}

class ListingSeller {
  final int id;
  final String fullName;
  final String? avatarUrl;
  final String? joinedAt;
  final UserReputation? reputation;

  const ListingSeller({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    this.joinedAt,
    this.reputation,
  });

  factory ListingSeller.fromJson(Map<String, dynamic> json) {
    return ListingSeller(
      id: (json['id'] as num).toInt(),
      fullName: json['fullName'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      joinedAt: json['joinedAt'] as String?,
      reputation: json['reputation'] is Map<String, dynamic>
          ? UserReputation.fromJson(json['reputation'] as Map<String, dynamic>)
          : null,
    );
  }
}

class Listing {
  final int id;
  final String title;
  final String? description;
  final int listedPrice;
  final String itemCondition;
  final ProductCategory category;
  final String province;
  final String ward;
  final String status;
  final String? thumbnailUrl;
  final ListingSeller? seller;
  final List<ListingImage> images;

  final bool isAdminHidden;
  final bool canEdit;
  final bool canHide;
  final bool canRestore;
  final bool canDelete;
  final bool canMarkSold;
  final String? lockReason;

  const Listing({
    required this.id,
    required this.title,
    this.description,
    required this.listedPrice,
    required this.itemCondition,
    required this.category,
    required this.province,
    required this.ward,
    required this.status,
    this.thumbnailUrl,
    this.seller,
    this.images = const [],
    this.isAdminHidden = false,
    this.canEdit = false,
    this.canHide = false,
    this.canRestore = false,
    this.canDelete = false,
    this.canMarkSold = false,
    this.lockReason,
  });

  String get conditionLabel =>
      itemCondition == 'NEW' ? 'Mới' : 'Đã qua sử dụng';

  String get statusLabel {
    switch (status) {
      case 'AVAILABLE':
        return 'Đang bán';
      case 'IN_TRANSACTION':
        return 'Đang giao dịch';
      case 'HIDDEN':
        return 'Đã ẩn';
      case 'SOLD':
        return 'Đã bán';
      default:
        return status;
    }
  }

  String get location => '$ward, $province';

  String? get coverUrl =>
      thumbnailUrl ?? (images.isEmpty ? null : images.first.url);

  factory Listing.fromJson(Map<String, dynamic> json) {
    final images =
        (json['images'] as List? ?? [])
            .map((item) => ListingImage.fromJson(item as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    return Listing(
      id: json['id'] as int,
      title: json['title'] as String,
      description: json['description'] as String?,
      listedPrice: json['listedPrice'] as int,
      itemCondition: json['itemCondition'] as String,
      category: ProductCategory.fromJson(
        json['category'] as Map<String, dynamic>,
      ),
      province: json['province'] as String,
      ward: json['ward'] as String,
      status: json['status'] as String,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      seller: json['seller'] == null
          ? null
          : ListingSeller.fromJson(json['seller'] as Map<String, dynamic>),
      images: images,
      isAdminHidden: json['isAdminHidden'] == true,
      canEdit: json['canEdit'] == true,
      canHide: json['canHide'] == true,
      canRestore: json['canRestore'] == true,
      canDelete: json['canDelete'] == true,
      canMarkSold: json['canMarkSold'] == true,
      lockReason: json['lockReason'] as String?,
    );
  }
}

class ListingPage {
  final List<Listing> items;
  final int page;
  final bool hasNext;
  final int totalElements;

  const ListingPage({
    required this.items,
    required this.page,
    required this.hasNext,
    required this.totalElements,
  });

  factory ListingPage.fromJson(Map<String, dynamic> json) {
    return ListingPage(
      items: (json['items'] as List)
          .map((item) => Listing.fromJson(item as Map<String, dynamic>))
          .toList(),
      page: json['page'] as int,
      hasNext: json['hasNext'] as bool,
      totalElements: json['totalElements'] as int,
    );
  }
}

class UploadTicket {
  final String uploadToken;
  final String? previewUrl;
  final DateTime expiresAt;

  const UploadTicket({
    required this.uploadToken,
    required this.previewUrl,
    required this.expiresAt,
  });

  bool get isExpired =>
      !expiresAt.isAfter(DateTime.now().add(const Duration(seconds: 30)));

  factory UploadTicket.fromJson(Map<String, dynamic> json) {
    return UploadTicket(
      uploadToken: json['uploadToken'] as String,
      previewUrl: json['previewUrl'] as String?,
      expiresAt: DateTime.parse(json['expiresAt'] as String),
    );
  }
}

class ListingSuggestion {
  final String suggestedTitle;
  final ProductCategory? suggestedCategory;
  final int? listedPrice;
  final String? itemCondition;
  final List<String> warnings;

  const ListingSuggestion({
    required this.suggestedTitle,
    this.suggestedCategory,
    this.listedPrice,
    this.itemCondition,
    this.warnings = const [],
  });

  factory ListingSuggestion.fromJson(Map<String, dynamic> json) {
    return ListingSuggestion(
      suggestedTitle: json['suggestedTitle'] as String,
      suggestedCategory: json['suggestedCategory'] == null
          ? null
          : ProductCategory.fromJson(
              json['suggestedCategory'] as Map<String, dynamic>,
            ),
      listedPrice: json['listedPrice'] as int?,
      itemCondition: json['itemCondition'] as String?,
      warnings: List<String>.from(json['warnings'] as List? ?? []),
    );
  }
}

String formatPrice(int price) {
  final value = price.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );

  return '$value đ';
}
