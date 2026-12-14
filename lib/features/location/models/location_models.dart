const String kHcmProvince = 'Thành phố Hồ Chí Minh';

String shippingZoneLabel(String zone) {
  return switch (zone.toUpperCase()) {
    'INNER' => 'Nội thành',
    'OUTER' => 'Ngoại thành',
    _ => zone,
  };
}

class ServiceWard {
  final int? id;
  final String code;
  final String name;
  final String unitType;
  final String zone;

  const ServiceWard({
    this.id,
    required this.code,
    required this.name,
    required this.unitType,
    required this.zone,
  });

  bool get isInner => zone.toUpperCase() == 'INNER';

  String get zoneLabel => shippingZoneLabel(zone);

  factory ServiceWard.fromJson(Map<String, dynamic> json) {
    return ServiceWard(
      id: (json['id'] as num?)?.toInt(),
      code: json['code'] as String,
      name: json['name'] as String,
      unitType: json['unitType'] as String,
      zone: json['zone'] as String,
    );
  }
}

class ServiceWardList {
  final String province;
  final int totalWards;
  final List<ServiceWard> items;

  const ServiceWardList({
    required this.province,
    required this.totalWards,
    required this.items,
  });

  factory ServiceWardList.fromJson(Map<String, dynamic> json) {
    return ServiceWardList(
      province: json['province'] as String? ?? kHcmProvince,
      totalWards: (json['totalWards'] as num?)?.toInt() ?? 0,
      items: (json['items'] as List? ?? [])
          .map((item) => ServiceWard.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ShippingFeeQuote {
  final String fromWard;
  final String fromZone;
  final String toWard;
  final String toZone;
  final bool sameWard;
  final int shippingFee;

  const ShippingFeeQuote({
    required this.fromWard,
    required this.fromZone,
    required this.toWard,
    required this.toZone,
    required this.sameWard,
    required this.shippingFee,
  });

  String get routeLabel {
    if (sameWard) return 'Cùng phường/xã';
    return '${shippingZoneLabel(fromZone)} → ${shippingZoneLabel(toZone)}';
  }

  factory ShippingFeeQuote.fromJson(Map<String, dynamic> json) {
    return ShippingFeeQuote(
      fromWard: json['fromWard'] as String,
      fromZone: json['fromZone'] as String,
      toWard: json['toWard'] as String,
      toZone: json['toZone'] as String,
      sameWard: json['sameWard'] == true,
      shippingFee: (json['shippingFee'] as num).toInt(),
    );
  }
}
