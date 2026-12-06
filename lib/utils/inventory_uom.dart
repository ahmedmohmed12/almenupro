/// Client-side UOM conversion (mirrors lib/inventory/uomConversion.js).
class InventoryUom {
  static String labelAr(String code) {
    const map = {
      'g': 'جرام',
      'kg': 'كيلو',
      'piece': 'حبة',
      'ml': 'مل',
      'l': 'لتر',
      'bunch': 'ربطة',
      'unit': 'وحدة',
    };
    return map[code.toLowerCase()] ?? code;
  }

  static List<Map<String, dynamic>> purchasingUnits(Map<String, dynamic>? item) {
    final raw = item?['purchasingUnits'];
    if (raw is List && raw.isNotEmpty) {
      return raw
          .map((u) => Map<String, dynamic>.from(u as Map))
          .where((u) => u['name'] != null)
          .toList();
    }
  final factor = _num(item?['purchaseToStorageFactor']) ?? 1;
    final name = item?['purchaseUom']?.toString() ?? item?['storageUom']?.toString() ?? 'unit';
    return [
      {'id': 'default', 'name': name, 'factorToStorage': factor},
    ];
  }

  static Map<String, dynamic>? findUnit(
    Map<String, dynamic>? item, {
    String? purchaseUnitId,
    String? purchaseUom,
  }) {
    final units = purchasingUnits(item);
    if (purchaseUnitId != null && purchaseUnitId.isNotEmpty) {
      for (final u in units) {
        if ('${u['id']}' == purchaseUnitId) return u;
      }
    }
    if (purchaseUom != null && purchaseUom.trim().isNotEmpty) {
      final key = purchaseUom.trim().toLowerCase();
      for (final u in units) {
        if ('${u['name']}'.toLowerCase() == key) return u;
        final en = u['nameEn'] ?? u['name_en'];
        if (en != null && '$en'.toLowerCase() == key) return u;
      }
    }
    return null;
  }

  static double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? 0;
  }

  static Map<String, dynamic> preview({
    required Map<String, dynamic> item,
    required double qtyInPurchaseUom,
    required double unitCostInPurchaseUom,
    String? purchaseUnitId,
    String? purchaseUom,
  }) {
    final pu = findUnit(item, purchaseUnitId: purchaseUnitId, purchaseUom: purchaseUom);
    final purchaseToStorage = _num(pu?['factorToStorage']) ??
        _num(item['purchaseToStorageFactor']) ??
        1;
    final storageToRecipe = _num(item['storageToRecipeFactor']) ??
        _num(item['conversionFactor']) ??
        1;
    final qtyStorage = qtyInPurchaseUom * purchaseToStorage;
    final qtyRecipe = qtyStorage * storageToRecipe;
    final unitRecipe = purchaseToStorage * storageToRecipe > 0
        ? unitCostInPurchaseUom / (purchaseToStorage * storageToRecipe)
        : 0.0;
    final recipeUom = item['recipeUom']?.toString() ??
        item['ingredientUom']?.toString() ??
        'unit';
    final purchaseLabel = pu?['name']?.toString() ?? item['purchaseUom']?.toString() ?? 'وحدة';
    final recipeLabel = labelAr(recipeUom);
    return {
      'qtyInRecipeUom': _roundQty(qtyRecipe),
      'qtyInStorageUom': _roundQty(qtyStorage),
      'unitCostInRecipeUom': _roundMoney(unitRecipe),
      'purchaseUom': purchaseLabel,
      'recipeUom': recipeUom,
      'purchaseUnitId': pu?['id'],
      'previewMessageAr':
          'شراء $qtyInPurchaseUom $purchaseLabel = +${_roundQty(qtyRecipe)} $recipeLabel '
          'بتكلفة ${_roundMoney(unitRecipe)} د.ك / $recipeLabel',
    };
  }

  static double _roundQty(double v) => (v * 10000).round() / 10000;

  static double _roundMoney(double v) => (v * 1000).round() / 1000;
}

/// Quick presets for new materials (Foodics-style).
const kInventoryUnitPresets = <String, Map<String, dynamic>>{
  'weight_gram': {
    'labelAr': 'بالوزن — تخزين جرام (لحوم، عيش، خضار)',
    'storageUom': 'g',
    'recipeUom': 'g',
    'storageToRecipeFactor': 1,
    'purchasingUnits': [
      {'name': 'كيلو', 'factorToStorage': 1000},
      {'name': 'شوال 40 كجم', 'factorToStorage': 40000},
      {'name': 'صندوق 5 كجم', 'factorToStorage': 5000},
      {'name': 'جرام', 'factorToStorage': 1},
    ],
  },
  'piece': {
    'labelAr': 'بالحبة — دجاج ومكونات مفردة',
    'storageUom': 'piece',
    'recipeUom': 'piece',
    'storageToRecipeFactor': 1,
    'purchasingUnits': [
      {'name': 'حبة', 'factorToStorage': 1},
      {'name': 'كرتون', 'factorToStorage': 10},
    ],
  },
  'liquid_ml': {
    'labelAr': 'سوائل — تخزين مل',
    'storageUom': 'ml',
    'recipeUom': 'ml',
    'storageToRecipeFactor': 1,
    'purchasingUnits': [
      {'name': 'لتر', 'factorToStorage': 1000},
      {'name': 'جالون ~3.785ل', 'factorToStorage': 3785},
      {'name': 'مل', 'factorToStorage': 1},
    ],
  },
  'bunch': {
    'labelAr': 'ربطة — جرجير وخضروات ورقية',
    'storageUom': 'bunch',
    'recipeUom': 'bunch',
    'storageToRecipeFactor': 1,
    'purchasingUnits': [
      {'name': 'ربطة', 'factorToStorage': 1},
      {'name': 'كرتون 12 ربطة', 'factorToStorage': 12},
    ],
  },
  'tomato_box': {
    'labelAr': 'طماطم — صندوق → جرام',
    'storageUom': 'g',
    'recipeUom': 'g',
    'storageToRecipeFactor': 1,
    'purchasingUnits': [
      {'name': 'صندوق 5 كجم', 'factorToStorage': 5000},
      {'name': 'كيلو', 'factorToStorage': 1000},
      {'name': 'جرام', 'factorToStorage': 1},
    ],
  },
};