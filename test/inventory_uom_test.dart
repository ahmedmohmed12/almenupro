import 'package:flutter_test/flutter_test.dart';

import '../lib/utils/inventory_uom.dart';

void main() {
  final chicken = {
    'id': 'c1',
    'storageUom': 'piece',
    'recipeUom': 'piece',
    'storageToRecipeFactor': 1,
    'purchasingUnits': [
      {'id': 'pu1', 'name': 'حبة', 'factorToStorage': 1},
      {'id': 'pu2', 'name': 'كرتون', 'factorToStorage': 10},
    ],
  };

  test('preview carton chicken purchase', () {
    final preview = InventoryUom.preview(
      item: chicken,
      qtyInPurchaseUom: 2,
      unitCostInPurchaseUom: 5,
      purchaseUnitId: 'pu2',
    );
    expect(preview['qtyInRecipeUom'], 20);
    expect(preview['unitCostInRecipeUom'], 0.5);
    expect(preview['previewMessageAr'], contains('20'));
  });

  test('rice kg to gram conversion', () {
    final rice = kInventoryUnitPresets['weight_gram']!;
    final item = {
      'recipeUom': rice['recipeUom'],
      'storageUom': rice['storageUom'],
      'storageToRecipeFactor': rice['storageToRecipeFactor'],
      'purchasingUnits': rice['purchasingUnits'],
    };
    final preview = InventoryUom.preview(
      item: item,
      qtyInPurchaseUom: 2,
      unitCostInPurchaseUom: 36,
      purchaseUom: 'شوال 40 كجم',
    );
    expect(preview['qtyInRecipeUom'], 80000);
  });
}