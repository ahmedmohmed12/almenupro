import '../utils/discount.dart';
import '../utils/image_url.dart';

enum MenuEngineeringQuadrant { star, plowhorse, puzzle, dog }

MenuEngineeringQuadrant? parseEngineeringQuadrant(String? raw) {
  switch ((raw ?? '').trim().toLowerCase()) {
    case 'star':
      return MenuEngineeringQuadrant.star;
    case 'plowhorse':
      return MenuEngineeringQuadrant.plowhorse;
    case 'puzzle':
      return MenuEngineeringQuadrant.puzzle;
    case 'dog':
      return MenuEngineeringQuadrant.dog;
    default:
      return null;
  }
}

class MenuOption {
  const MenuOption({
    required this.id,
    required this.name,
    required this.group,
    this.nameAr = '',
    this.nameEn = '',
    this.price = 0,
    this.isRequired = false,
    this.groupRequired = false,
    this.allowMultiple = false,
    this.isAvailable = true,
    this.linkedMenuItemId,
  });

  final String id;
  final String name;
  final String nameAr;
  final String nameEn;
  final String group;
  final double price;
  /// Legacy alias — prefer [groupRequired].
  final bool isRequired;
  final bool groupRequired;
  final bool allowMultiple;
  final bool isAvailable;
  /// When set, this modifier references another menu item (advanced side item).
  final int? linkedMenuItemId;

  bool get isGroupRequired => groupRequired || isRequired;

  String localizedName(String localeCode) {
    if (localeCode.startsWith('en')) {
      if (nameEn.trim().isNotEmpty) return nameEn.trim();
      if (nameAr.trim().isNotEmpty) return nameAr.trim();
      return name;
    }
    if (nameAr.trim().isNotEmpty) return nameAr.trim();
    if (nameEn.trim().isNotEmpty) return nameEn.trim();
    return name;
  }

  factory MenuOption.fromMap(Map<String, dynamic> map) {
    final groupRequired = map['groupRequired'] == true ||
        map['group_required'] == true ||
        map['isRequired'] == true;
    final isAvailable = !(map['is_available'] == 0 ||
        map['is_available'] == false ||
        map['isAvailable'] == false);

    return MenuOption(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      nameAr: map['name_ar']?.toString() ?? map['nameAr']?.toString() ?? '',
      nameEn: map['name_en']?.toString() ?? map['nameEn']?.toString() ?? '',
      group: map['group']?.toString() ?? 'إضافات',
      price: double.tryParse(map['price']?.toString() ?? '') ?? 0,
      isRequired: groupRequired,
      groupRequired: groupRequired,
      allowMultiple:
          map['allowMultiple'] == true || map['allow_multiple'] == true,
      isAvailable: isAvailable,
      linkedMenuItemId: _parseLinkedMenuItemId(map),
    );
  }

  static int? _parseLinkedMenuItemId(Map<String, dynamic> map) {
    final raw = map['linkedMenuItemId'] ??
        map['linked_menu_item_id'] ??
        map['linkedItemId'] ??
        map['linked_item_id'];
    if (raw == null || raw == '') return null;
    if (raw is int) return raw > 0 ? raw : null;
    return int.tryParse(raw.toString());
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': nameAr.isNotEmpty ? nameAr : name,
      if (nameAr.isNotEmpty) 'name_ar': nameAr,
      if (nameEn.isNotEmpty) 'name_en': nameEn,
      'group': group,
      'price': price,
      'groupRequired': isGroupRequired,
      'group_required': isGroupRequired,
      'allowMultiple': allowMultiple,
      'allow_multiple': allowMultiple,
      'isAvailable': isAvailable,
      'is_available': isAvailable ? 1 : 0,
      if (linkedMenuItemId != null) ...{
        'linkedMenuItemId': linkedMenuItemId,
        'linked_menu_item_id': linkedMenuItemId,
      },
    };
  }
}

class MenuItem {
  final int id;
  final int categoryId;
  final String categoryName;
  final String categoryNameEn;
  final String name;
  final String description;
  final String nameAr;
  final String nameEn;
  final String descriptionAr;
  final String descriptionEn;
  final double price;
  final double? originalPrice;
  /// Unit ingredient cost in KWD (food cost per serving).
  final double? costPrice;
  final String imageUrl;
  final String videoUrlWebm;
  final String videoUrlMp4;
  final bool isStory;
  final int? talabatId;
  final bool isAvailable;
  /// When false, the item stays on POS/cashier catalogs but is hidden from the public website menu.
  final bool showOnWebsite;
  final int displayOrder;
  final int orderCount;
  final MenuEngineeringQuadrant? engineeringQuadrant;
  final String? catalogBadge;
  final double? profitMargin;
  final List<MenuOption> options;
  final List<int> linkedItemIds;
  /// Optional per-channel overrides; empty values fall back to [price].
  final Map<String, double> platformPrices;

  MenuItem({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    this.categoryNameEn = '',
    required this.name,
    required this.description,
    this.nameAr = '',
    this.nameEn = '',
    this.descriptionAr = '',
    this.descriptionEn = '',
    required this.price,
    this.originalPrice,
    this.costPrice,
    required this.imageUrl,
    this.videoUrlWebm = '',
    this.videoUrlMp4 = '',
    this.isStory = false,
    this.talabatId,
    required this.isAvailable,
    this.showOnWebsite = true,
    this.displayOrder = 0,
    this.orderCount = 0,
    this.engineeringQuadrant,
    this.catalogBadge,
    this.profitMargin,
    this.options = const [],
    this.linkedItemIds = const [],
    this.platformPrices = const {},
  });

  bool get hasCustomizations =>
      options.any((option) => option.isAvailable);

  bool get hasVideo =>
      videoUrlWebm.trim().isNotEmpty || videoUrlMp4.trim().isNotEmpty;

  double get finalPrice => price;

  bool get hasDiscount {
    final original = originalPrice;
    return original != null && original > price + 0.0005;
  }

  int? get discountPercent =>
      calculateDiscountPercentage(originalPrice, price);

  List<MenuOption> get availableOptions =>
      options.where((option) => option.isAvailable).toList();

  String localizedName(String localeCode) {
    if (localeCode.startsWith('en')) {
      if (nameEn.trim().isNotEmpty) return nameEn.trim();
      if (nameAr.trim().isNotEmpty) return nameAr.trim();
      return name;
    }
    if (nameAr.trim().isNotEmpty) return nameAr.trim();
    if (nameEn.trim().isNotEmpty) return nameEn.trim();
    return name;
  }

  String localizedCategoryName(String localeCode) {
    if (localeCode.startsWith('en')) {
      if (categoryNameEn.trim().isNotEmpty) return categoryNameEn.trim();
      return categoryName;
    }
    return categoryName;
  }

  String localizedDescription(String localeCode) {
    if (localeCode.startsWith('en')) {
      if (descriptionEn.trim().isNotEmpty) return descriptionEn.trim();
      if (descriptionAr.trim().isNotEmpty) return descriptionAr.trim();
      return description;
    }
    if (descriptionAr.trim().isNotEmpty) return descriptionAr.trim();
    if (descriptionEn.trim().isNotEmpty) return descriptionEn.trim();
    return description;
  }

  /// Backward-compatible alias used by older screens.
  String get category => categoryName;

  /// Local Almenupro image path or absolute URL (`image_url` in API JSON).
  String get image_url => imageUrl;

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    final nameAr =
        json['name_ar']?.toString() ?? json['nameAr']?.toString() ?? json['name']?.toString() ?? '';
    final nameEn = json['name_en']?.toString() ?? json['nameEn']?.toString() ?? '';
    final descriptionAr = json['description_ar']?.toString() ??
        json['descriptionAr']?.toString() ??
        json['description']?.toString() ??
        '';
    final descriptionEn =
        json['description_en']?.toString() ?? json['descriptionEn']?.toString() ?? '';
    final price = double.tryParse(json['price']?.toString() ?? '') ?? 0;

    return MenuItem(
      id: _readInt(json['id']),
      categoryId: _readInt(json['category_id'] ?? json['categoryId']),
      categoryName: json['category_name']?.toString() ?? '',
      categoryNameEn: json['category_name_en']?.toString() ??
          json['categoryNameEn']?.toString() ??
          '',
      name: json['name']?.toString() ?? nameAr,
      description: json['description']?.toString() ?? descriptionAr,
      nameAr: nameAr,
      nameEn: nameEn,
      descriptionAr: descriptionAr,
      descriptionEn: descriptionEn,
      price: price,
      originalPrice: _readOriginalPrice(json, price),
      costPrice: _parseCostPrice(json),
      imageUrl: normalizeMenuImageUrl(firstNonEmptyImageField(json)),
      videoUrlWebm:
          (json['videoUrlWebm'] ?? json['video_url_webm'] ?? '').toString().trim(),
      videoUrlMp4:
          (json['videoUrlMp4'] ?? json['video_url_mp4'] ?? '').toString().trim(),
      isStory: _readBool(json['isStory'] ?? json['is_story']),
      talabatId: json['talabat_id'] is int
          ? json['talabat_id'] as int
          : int.tryParse(json['talabat_id']?.toString() ?? ''),
      isAvailable: json['is_available'] == 1 ||
          json['is_available'] == true ||
          json['isAvailable'] == true ||
          json['isAvailable'] == 1,
      showOnWebsite: _readShowOnWebsite(json),
      displayOrder: _readInt(json['display_order'] ?? json['displayOrder']),
      orderCount: _readInt(json['order_count'] ?? json['orderCount']),
      engineeringQuadrant: parseEngineeringQuadrant(
        json['engineeringQuadrant']?.toString() ??
            json['engineering_quadrant']?.toString(),
      ),
      catalogBadge: (json['catalogBadge'] ?? json['catalog_badge'])?.toString(),
      profitMargin: (json['profitMargin'] as num?)?.toDouble() ??
          (json['profit_margin'] as num?)?.toDouble(),
      options: (json['options'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((option) => MenuOption.fromMap(Map<String, dynamic>.from(option)))
          .toList(),
      linkedItemIds: _parseLinkedItemIds(json),
      platformPrices: _parsePlatformPrices(json),
    );
  }

  static double? _parseCostPrice(Map<String, dynamic> json) {
    final raw = json['costPrice'] ?? json['cost_price'];
    if (raw == null || raw == '') return null;
    if (raw is num) return raw >= 0 ? raw.toDouble() : null;
    final parsed = double.tryParse(raw.toString());
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  static double? _readOriginalPrice(Map<String, dynamic> json, double price) {
    final raw = json['originalPrice'] ??
        json['original_price'] ??
        json['oldPrice'] ??
        json['old_price'] ??
        json['compare_at_price'];
    if (raw == null || raw == '') return null;
    final value = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
    if (value == null || value <= price + 0.0005) return null;
    return value;
  }

  static bool _readShowOnWebsite(Map<String, dynamic> json) {
    final posOnly = json['posOnly'] == true ||
        json['pos_only'] == true ||
        json['posOnly'] == 1 ||
        json['pos_only'] == 1;
    if (posOnly) return false;
    final value = json['showOnWebsite'] ?? json['show_on_website'];
    if (value == false || value == 0 || value == '0' || value == 'false') {
      return false;
    }
    return true;
  }

  static bool _readBool(dynamic value) =>
      value == true || value == 1 || value == '1' || value == 'true';

  static int _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static Map<String, double> _parsePlatformPrices(Map<String, dynamic> json) {
    final raw = json['platformPrices'] ?? json['platform_prices'];
    if (raw is! Map) return const {};
    final out = <String, double>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString().trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      if (key.isEmpty) continue;
      final value = entry.value;
      final amount =
          value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
      if (amount == null || amount <= 0) continue;
      out[key] = double.parse(amount.toStringAsFixed(3));
    }
    return out;
  }

  static List<int> _parseLinkedItemIds(Map<String, dynamic> json) {
    final raw = json['linkedItemIds'] as List<dynamic>? ??
        json['linked_item_ids'] as List<dynamic>? ??
        [];
    return raw
        .map((id) => int.tryParse(id.toString()))
        .whereType<int>()
        .where((id) => id > 0)
        .toList();
  }

  factory MenuItem.fromMap(String documentId, Map<String, dynamic> map) {
    final rawOptions = map['options'] as List<dynamic>? ?? [];
    final nameAr = map['name_ar']?.toString() ??
        map['nameAr']?.toString() ??
        map['name']?.toString() ??
        '';
    final nameEn = map['name_en']?.toString() ?? map['nameEn']?.toString() ?? '';
    final descriptionAr = map['description_ar']?.toString() ??
        map['descriptionAr']?.toString() ??
        map['description']?.toString() ??
        '';
    final descriptionEn =
        map['description_en']?.toString() ?? map['descriptionEn']?.toString() ?? '';
    final price = (map['price'] as num?)?.toDouble() ??
        double.tryParse(map['price']?.toString() ?? '') ??
        0;

    return MenuItem(
      id: int.tryParse(documentId) ?? documentId.hashCode,
      categoryId: map['categoryId'] is int
          ? map['categoryId'] as int
          : int.tryParse(map['categoryId']?.toString() ?? '') ??
              int.tryParse(map['category_id']?.toString() ?? '') ??
              0,
      categoryName:
          (map['categoryName'] ?? map['category_name'] ?? map['category'] ?? '')
              .toString(),
      categoryNameEn: map['category_name_en']?.toString() ??
          map['categoryNameEn']?.toString() ??
          '',
      name: map['name']?.toString() ?? nameAr,
      description: map['description']?.toString() ?? descriptionAr,
      nameAr: nameAr,
      nameEn: nameEn,
      descriptionAr: descriptionAr,
      descriptionEn: descriptionEn,
      price: price,
      originalPrice: _readOriginalPrice(map, price),
      costPrice: _parseCostPrice(map),
      imageUrl: normalizeMenuImageUrl(firstNonEmptyImageField(map)),
      videoUrlWebm:
          (map['videoUrlWebm'] ?? map['video_url_webm'] ?? '').toString().trim(),
      videoUrlMp4:
          (map['videoUrlMp4'] ?? map['video_url_mp4'] ?? '').toString().trim(),
      isStory: _readBool(map['isStory'] ?? map['is_story']),
      talabatId: map['talabat_id'] is int
          ? map['talabat_id'] as int
          : int.tryParse(map['talabat_id']?.toString() ?? ''),
      isAvailable: map['is_available'] == 1 ||
          map['is_available'] == true ||
          map['isAvailable'] == true ||
          map['isAvailable'] == 1,
      showOnWebsite: _readShowOnWebsite(map),
      displayOrder: (map['display_order'] as num?)?.toInt() ??
          (map['displayOrder'] as num?)?.toInt() ??
          0,
      options: rawOptions
          .whereType<Map>()
          .map((option) => MenuOption.fromMap(Map<String, dynamic>.from(option)))
          .toList(),
      linkedItemIds: _parseLinkedItemIds(map),
      platformPrices: _parsePlatformPrices(map),
    );
  }

  double unitPriceForChannel(String? channelId) {
    final channel = (channelId ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
    if (channel.isNotEmpty) {
      final override = platformPrices[channel];
      if (override != null && override > 0) return override;
      final posAlias = platformPrices['pos'];
      if (channel.startsWith('pos_') && posAlias != null && posAlias > 0) {
        return posAlias;
      }
    }
    return price;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'category_id': categoryId,
      'category_name': categoryName,
      if (categoryNameEn.isNotEmpty) 'category_name_en': categoryNameEn,
      'name': nameAr.isNotEmpty ? nameAr : name,
      'description': descriptionAr.isNotEmpty ? descriptionAr : description,
      'name_ar': nameAr.isNotEmpty ? nameAr : name,
      'name_en': nameEn,
      'description_ar': descriptionAr.isNotEmpty ? descriptionAr : description,
      'description_en': descriptionEn,
      'price': price,
      if (hasDiscount) 'originalPrice': originalPrice,
      if (hasDiscount) 'original_price': originalPrice,
      if (costPrice != null) ...{
        'cost_price': costPrice,
        'costPrice': costPrice,
      },
      'image_url': imageUrl,
      if (videoUrlWebm.isNotEmpty) ...{
        'videoUrlWebm': videoUrlWebm,
        'video_url_webm': videoUrlWebm,
      },
      if (videoUrlMp4.isNotEmpty) ...{
        'videoUrlMp4': videoUrlMp4,
        'video_url_mp4': videoUrlMp4,
      },
      'isStory': isStory,
      'is_story': isStory,
      if (talabatId != null) 'talabat_id': talabatId,
      'is_available': isAvailable ? 1 : 0,
      'isAvailable': isAvailable,
      'showOnWebsite': showOnWebsite,
      'show_on_website': showOnWebsite,
      'display_order': displayOrder,
      if (options.isNotEmpty)
        'options': options.map((option) => option.toMap()).toList(),
      if (linkedItemIds.isNotEmpty) 'linkedItemIds': linkedItemIds,
      if (linkedItemIds.isNotEmpty) 'linked_item_ids': linkedItemIds,
      if (platformPrices.isNotEmpty) ...{
        'platformPrices': platformPrices,
        'platform_prices': platformPrices,
      },
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'name': nameAr.isNotEmpty ? nameAr : name,
      'description': descriptionAr.isNotEmpty ? descriptionAr : description,
      'nameAr': nameAr.isNotEmpty ? nameAr : name,
      'nameEn': nameEn,
      'descriptionAr': descriptionAr.isNotEmpty ? descriptionAr : description,
      'descriptionEn': descriptionEn,
      'price': price,
      if (hasDiscount) 'originalPrice': originalPrice,
      if (costPrice != null) 'costPrice': costPrice,
      'imageUrl': imageUrl,
      'videoUrlWebm': videoUrlWebm,
      'videoUrlMp4': videoUrlMp4,
      'isStory': isStory,
      'categoryName': categoryName,
      if (categoryNameEn.isNotEmpty) 'categoryNameEn': categoryNameEn,
      'categoryId': categoryId,
      'options': options.map((option) => option.toMap()).toList(),
      'isAvailable': isAvailable,
      'showOnWebsite': showOnWebsite,
      'displayOrder': displayOrder,
      if (linkedItemIds.isNotEmpty)       'linkedItemIds': linkedItemIds,
      if (platformPrices.isNotEmpty) 'platformPrices': platformPrices,
    };
  }

  MenuItem copyWith({
    bool? isAvailable,
    bool? showOnWebsite,
    String? imageUrl,
    String? videoUrlWebm,
    String? videoUrlMp4,
    bool? isStory,
    String? name,
    double? price,
    double? originalPrice,
    double? costPrice,
  }) {
    return MenuItem(
      id: id,
      categoryId: categoryId,
      categoryName: categoryName,
      categoryNameEn: categoryNameEn,
      name: name ?? this.name,
      description: description,
      nameAr: nameAr,
      nameEn: nameEn,
      descriptionAr: descriptionAr,
      descriptionEn: descriptionEn,
      price: price ?? this.price,
      originalPrice: originalPrice ?? this.originalPrice,
      costPrice: costPrice ?? this.costPrice,
      imageUrl: imageUrl ?? this.imageUrl,
      videoUrlWebm: videoUrlWebm ?? this.videoUrlWebm,
      videoUrlMp4: videoUrlMp4 ?? this.videoUrlMp4,
      isStory: isStory ?? this.isStory,
      talabatId: talabatId,
      isAvailable: isAvailable ?? this.isAvailable,
      showOnWebsite: showOnWebsite ?? this.showOnWebsite,
      displayOrder: displayOrder,
      orderCount: orderCount,
      engineeringQuadrant: engineeringQuadrant,
      catalogBadge: catalogBadge,
      profitMargin: profitMargin,
      options: options,
      linkedItemIds: linkedItemIds,
      platformPrices: platformPrices,
    );
  }
}
