'use strict';

const { roundQty, roundMoneyKwd } = require('./constants');
const { normalizePurchasingUnitsInput } = require('./unitPresets');

function purchasingUnitsForItem(item) {
  return normalizePurchasingUnitsInput(
    item?.purchasingUnits,
    item?.purchaseUom || item?.storageUom,
    item?.purchaseToStorageFactor ?? 1,
  );
}

function findPurchasingUnit(item, line = {}) {
  const units = purchasingUnitsForItem(item);
  const puId = line.purchaseUnitId || line.purchase_unit_id;
  const puName = String(
    line.purchaseUom || line.purchase_uom || line.purchaseUnitName || '',
  )
    .trim()
    .toLowerCase();
  if (puId) {
    const hit = units.find((u) => String(u.id) === String(puId));
    if (hit) return hit;
  }
  if (puName) {
    const hit = units.find(
      (u) =>
        String(u.name || '').toLowerCase() === puName ||
        String(u.nameEn || u.name_en || '').toLowerCase() === puName,
    );
    if (hit) return hit;
  }
  return null;
}

function resolveUomFactors(item, line = {}) {
  const pu = findPurchasingUnit(item, line);
  const purchaseToStorage = roundQty(
    pu?.factorToStorage ??
      line.purchaseToStorageFactor ??
      line.purchase_to_storage_factor ??
      item?.purchaseToStorageFactor ??
      item?.purchase_to_storage_factor ??
      1,
  );
  const storageToRecipe = roundQty(
    line.storageToRecipeFactor ??
      line.storage_to_recipe_factor ??
      item?.storageToRecipeFactor ??
      item?.storage_to_recipe_factor ??
      item?.conversionFactor ??
      item?.conversion_factor ??
      1,
  );
  return {
    purchaseToStorage,
    storageToRecipe,
    purchaseUnitId: pu?.id || null,
    purchaseUom: pu?.name || line.purchaseUom || item?.purchaseUom || 'unit',
  };
}

function convertPurchaseQtyToStorage(qtyInPurchaseUom, factors) {
  return roundQty(qtyInPurchaseUom * factors.purchaseToStorage);
}

function convertStorageQtyToRecipe(qtyInStorageUom, factors) {
  return roundQty(qtyInStorageUom * factors.storageToRecipe);
}

function convertPurchaseQtyToRecipe(qtyInPurchaseUom, item, line = {}) {
  const factors = resolveUomFactors(item, line);
  const qtyInStorageUom = convertPurchaseQtyToStorage(qtyInPurchaseUom, factors);
  const qtyInRecipeUom = convertStorageQtyToRecipe(qtyInStorageUom, factors);
  return {
    qtyInPurchaseUom: roundQty(qtyInPurchaseUom),
    qtyInStorageUom,
    qtyInRecipeUom,
    purchaseToStorageFactor: factors.purchaseToStorage,
    storageToRecipeFactor: factors.storageToRecipe,
  };
}

/** Cost per 1 purchase UoM -> cost per 1 recipe UoM */
function unitCostPurchaseToRecipe(unitCostInPurchaseUom, factors) {
  const purchase = roundMoneyKwd(unitCostInPurchaseUom);
  if (purchase <= 0) return 0;
  const perStorage = purchase / (factors.purchaseToStorage || 1);
  return roundMoneyKwd(perStorage / (factors.storageToRecipe || 1));
}

function normalizePurchaseLine(line, item) {
  const qtyInPurchaseUom = roundQty(
    line.qtyInPurchaseUom ??
      line.qtyPurchased ??
      line.qty_purchased ??
      line.qty ??
      0,
  );
  const converted = convertPurchaseQtyToRecipe(qtyInPurchaseUom, item, line);
  const factors = {
    purchaseToStorage: converted.purchaseToStorageFactor,
    storageToRecipe: converted.storageToRecipeFactor,
  };
  const unitCostInPurchaseUom = roundMoneyKwd(
    line.unitCostInPurchaseUom ??
      line.unitCost ??
      line.unit_cost ??
      0,
  );
  const unitCostInRecipeUom = unitCostPurchaseToRecipe(unitCostInPurchaseUom, factors);
  const factorsMeta = resolveUomFactors(item, line);
  return {
    itemId: String(line.itemId || item?.id || ''),
    qtyInPurchaseUom: converted.qtyInPurchaseUom,
    qtyInStorageUom: converted.qtyInStorageUom,
    qtyInRecipeUom: converted.qtyInRecipeUom,
    qtyPurchased: converted.qtyInPurchaseUom,
    purchaseUnitId: factorsMeta.purchaseUnitId,
    purchaseUom: factorsMeta.purchaseUom,
    storageUom: item?.storageUom || item?.storage_uom || 'unit',
    recipeUom: item?.recipeUom || item?.recipe_uom || item?.ingredientUom || 'unit',
    purchaseToStorageFactor: converted.purchaseToStorageFactor,
    storageToRecipeFactor: converted.storageToRecipeFactor,
    unitCostInPurchaseUom,
    unitCostInStorageUom: roundMoneyKwd(
      unitCostInPurchaseUom / (converted.purchaseToStorageFactor || 1),
    ),
    unitCostInRecipeUom,
    unitCost: unitCostInPurchaseUom,
    conversionToRecipeUom: roundQty(
      converted.purchaseToStorageFactor * converted.storageToRecipeFactor,
    ),
    lineTotalPurchase: roundMoneyKwd(converted.qtyInPurchaseUom * unitCostInPurchaseUom),
  };
}

function uomLabelAr(code) {
  const map = {
    g: 'جرام',
    kg: 'كيلو',
    piece: 'حبة',
    ml: 'مل',
    l: 'لتر',
    bunch: 'ربطة',
  };
  return map[String(code || '').toLowerCase()] || String(code || 'وحدة');
}

function previewPurchaseLine(qtyInPurchaseUom, unitCostInPurchaseUom, item, line = {}) {
  const normalized = normalizePurchaseLine(
    {
      ...line,
      qtyInPurchaseUom,
      unitCostInPurchaseUom,
    },
    item,
  );
  const recipeLabel = uomLabelAr(normalized.recipeUom);
  const purchaseLabel = normalized.purchaseUom;
  return {
    ...normalized,
    previewMessageAr:
      `شراء ${normalized.qtyInPurchaseUom} ${purchaseLabel} = +${normalized.qtyInRecipeUom} ${recipeLabel} ` +
      `بتكلفة ${normalized.unitCostInRecipeUom} د.ك / ${recipeLabel}`,
  };
}

module.exports = {
  resolveUomFactors,
  findPurchasingUnit,
  purchasingUnitsForItem,
  convertPurchaseQtyToRecipe,
  unitCostPurchaseToRecipe,
  normalizePurchaseLine,
  previewPurchaseLine,
  uomLabelAr,
};