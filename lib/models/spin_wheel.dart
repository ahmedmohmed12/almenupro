import 'dart:ui';

class SpinWheelSegment {
  const SpinWheelSegment({
    required this.id,
    required this.title,
    required this.color,
    required this.textColor,
    required this.sortOrder,
    required this.segmentIndex,
    this.rewardType = 'no_reward',
    this.rewardValue = 0,
    this.freeMenuItemId,
    this.probabilityWeight = 1,
  });

  final String id;
  final String title;
  final Color color;
  final Color textColor;
  final int sortOrder;
  final int segmentIndex;
  final String rewardType;
  final double rewardValue;
  final String? freeMenuItemId;
  final double probabilityWeight;

  factory SpinWheelSegment.fromMap(Map<String, dynamic> map) {
    return SpinWheelSegment(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      color: _parseColor(map['color']?.toString() ?? '#6B1124'),
      textColor: _parseColor(map['textColor']?.toString() ?? '#FFFFFF'),
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
      segmentIndex: (map['segmentIndex'] as num?)?.toInt() ?? 0,
      rewardType: map['rewardType']?.toString() ?? 'no_reward',
      rewardValue: (map['rewardValue'] as num?)?.toDouble() ?? 0,
      freeMenuItemId: map['freeMenuItemId']?.toString(),
      probabilityWeight:
          (map['probabilityWeight'] as num?)?.toDouble() ?? 1,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'color': _colorHex(color),
    'textColor': _colorHex(textColor),
    'sortOrder': sortOrder,
    'segmentIndex': segmentIndex,
    'rewardType': rewardType,
    'rewardValue': rewardValue,
    if (freeMenuItemId != null) 'freeMenuItemId': freeMenuItemId,
    'probabilityWeight': probabilityWeight,
  };

  SpinWheelSegment copyWith({
    String? id,
    String? title,
    Color? color,
    Color? textColor,
    int? sortOrder,
    int? segmentIndex,
    String? rewardType,
    double? rewardValue,
    String? freeMenuItemId,
    double? probabilityWeight,
  }) {
    return SpinWheelSegment(
      id: id ?? this.id,
      title: title ?? this.title,
      color: color ?? this.color,
      textColor: textColor ?? this.textColor,
      sortOrder: sortOrder ?? this.sortOrder,
      segmentIndex: segmentIndex ?? this.segmentIndex,
      rewardType: rewardType ?? this.rewardType,
      rewardValue: rewardValue ?? this.rewardValue,
      freeMenuItemId: freeMenuItemId ?? this.freeMenuItemId,
      probabilityWeight: probabilityWeight ?? this.probabilityWeight,
    );
  }
}

class SpinWheelPublicConfig {
  const SpinWheelPublicConfig({
    this.isEnabled = false,
    this.minOrderAmount = 0,
    this.rewardValidityHours = 24,
    this.allowSkip = true,
    this.segments = const [],
  });

  final bool isEnabled;
  final double minOrderAmount;
  final int rewardValidityHours;
  final bool allowSkip;
  final List<SpinWheelSegment> segments;

  factory SpinWheelPublicConfig.fromMap(Map<String, dynamic> map) {
    final raw = map['segments'];
    final segments = raw is List
        ? raw
              .whereType<Map>()
              .map((e) => SpinWheelSegment.fromMap(Map<String, dynamic>.from(e)))
              .toList()
        : <SpinWheelSegment>[];
    return SpinWheelPublicConfig(
      isEnabled: map['isEnabled'] == true,
      minOrderAmount: (map['minOrderAmount'] as num?)?.toDouble() ?? 0,
      rewardValidityHours:
          (map['rewardValidityHours'] as num?)?.toInt() ?? 24,
      allowSkip: map['allowSkip'] != false,
      segments: segments,
    );
  }
}

class SpinWheelAdminConfig extends SpinWheelPublicConfig {
  const SpinWheelAdminConfig({
    super.isEnabled,
    super.minOrderAmount,
    super.rewardValidityHours,
    super.allowSkip,
    super.segments,
    this.repeatPolicyHours = 168,
    this.restaurantId = '',
  });

  final int repeatPolicyHours;
  final String restaurantId;

  factory SpinWheelAdminConfig.fromMap(Map<String, dynamic> map) {
    final public = SpinWheelPublicConfig.fromMap(map);
    return SpinWheelAdminConfig(
      isEnabled: public.isEnabled,
      minOrderAmount: public.minOrderAmount,
      rewardValidityHours: public.rewardValidityHours,
      allowSkip: public.allowSkip,
      segments: public.segments,
      repeatPolicyHours: (map['repeatPolicyHours'] as num?)?.toInt() ?? 168,
      restaurantId:
          map['restaurantId']?.toString() ??
          map['restaurant_id']?.toString() ??
          '',
    );
  }

  Map<String, dynamic> toMap() => {
    'isEnabled': isEnabled,
    'minOrderAmount': minOrderAmount,
    'rewardValidityHours': rewardValidityHours,
    'repeatPolicyHours': repeatPolicyHours,
    'allowSkip': allowSkip,
    'segments': segments.map((s) => s.toMap()).toList(),
    if (restaurantId.isNotEmpty) 'restaurantId': restaurantId,
  };
}

class SpinWheelClaim {
  const SpinWheelClaim({
    required this.id,
    required this.segmentTitle,
    required this.rewardType,
    this.rewardValue = 0,
    this.freeMenuItemId,
    this.rotationDegrees = 0,
    this.segmentIndex = 0,
  });

  final String id;
  final String segmentTitle;
  final String rewardType;
  final double rewardValue;
  final String? freeMenuItemId;
  final double rotationDegrees;
  final int segmentIndex;

  factory SpinWheelClaim.fromSpinResponse(Map<String, dynamic> map) {
    return SpinWheelClaim(
      id: map['claimId']?.toString() ?? '',
      segmentTitle: map['segmentTitle']?.toString() ?? '',
      rewardType: map['rewardType']?.toString() ?? 'no_reward',
      rewardValue: (map['rewardValue'] as num?)?.toDouble() ?? 0,
      freeMenuItemId: map['freeMenuItemId']?.toString(),
      rotationDegrees: (map['rotationDegrees'] as num?)?.toDouble() ?? 0,
      segmentIndex: (map['segmentIndex'] as num?)?.toInt() ?? 0,
    );
  }

  factory SpinWheelClaim.fromActive(Map<String, dynamic> map) {
    return SpinWheelClaim(
      id: map['id']?.toString() ?? '',
      segmentTitle: map['segmentTitle']?.toString() ?? '',
      rewardType: map['rewardType']?.toString() ?? 'no_reward',
      rewardValue: (map['rewardValue'] as num?)?.toDouble() ?? 0,
      freeMenuItemId: map['freeMenuItemId']?.toString(),
    );
  }

  bool get hasDiscountReward =>
      rewardType == 'discount_percentage' || rewardType == 'discount_fixed';

  bool get hasFreeItem => rewardType == 'free_item';

  String get customerLabel {
    if (rewardType == 'discount_percentage') {
      return 'خصم ${rewardValue % 1 == 0 ? rewardValue.toStringAsFixed(0) : rewardValue.toStringAsFixed(1)}%';
    }
    if (rewardType == 'discount_fixed') {
      return 'خصم ${rewardValue.toStringAsFixed(3)} د.ك';
    }
    if (rewardType == 'free_item') {
      return segmentTitle.isNotEmpty ? segmentTitle : 'صنف هدية';
    }
    return segmentTitle.isNotEmpty ? segmentTitle : 'حظ أوفر';
  }
}

Color _parseColor(String raw) {
  var hex = raw.trim();
  if (hex.startsWith('#')) hex = hex.substring(1);
  if (hex.length == 6) hex = 'FF$hex';
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return const Color(0xFF6B1124);
  return Color(value);
}

String _colorHex(Color color) {
  final v = color.value.toRadixString(16).padLeft(8, '0');
  return '#${v.substring(2).toUpperCase()}';
}