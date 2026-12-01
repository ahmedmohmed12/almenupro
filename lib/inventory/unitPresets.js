'use strict';

const { newId } = require('./constants');
const { roundQty } = require('./constants');

/**
 * Foodics-style unit templates: base stock/recipe UOM + purchase packaging units.
 */
const UNIT_PRESETS = {
  weight_gram: {
    id: 'weight_gram',
    labelAr: 'بالوزن — تخزين جرام (لحوم، عيش، خضار)',
    storageUom: 'g',
    recipeUom: 'g',
    ingredientUom: 'g',
    storageToRecipeFactor: 1,
    purchaseUom: 'kg',
    purchaseToStorageFactor: 1000,
    purchasingUnits: [
      { name: 'كيلو', nameEn: 'kg', factorToStorage: 1000 },
      { name: 'شوال 40 كجم', nameEn: 'sack_40kg', factorToStorage: 40000 },
      { name: 'صندوق 5 كجم', nameEn: 'box_5kg', factorToStorage: 5000 },
      { name: 'جرام', nameEn: 'g', factorToStorage: 1 },
    ],
  },
  piece: {
    id: 'piece',
    labelAr: 'بالحبة — دجاج ومكونات مفردة',
    storageUom: 'piece',
    recipeUom: 'piece',
    ingredientUom: 'piece',
    storageToRecipeFactor: 1,
    purchaseUom: 'piece',
    purchaseToStorageFactor: 1,
    purchasingUnits: [
      { name: 'حبة', nameEn: 'piece', factorToStorage: 1 },
      { name: 'كرتون', nameEn: 'carton', factorToStorage: 10 },
    ],
  },
  liquid_ml: {
    id: 'liquid_ml',
    labelAr: 'سوائل — تخزين مل (زيوت، صوص)',
    storageUom: 'ml',
    recipeUom: 'ml',
    ingredientUom: 'ml',
    storageToRecipeFactor: 1,
    purchaseUom: 'l',
    purchaseToStorageFactor: 1000,
    purchasingUnits: [
      { name: 'لتر', nameEn: 'l', factorToStorage: 1000 },
      { name: 'جالون ~3.785ل', nameEn: 'gallon', factorToStorage: 3785 },
      { name: 'مل', nameEn: 'ml', factorToStorage: 1 },
    ],
  },
  bunch: {
    id: 'bunch',
    labelAr: 'ربطة — جرجير وخضروات ورقية',
    storageUom: 'bunch',
    recipeUom: 'bunch',
    ingredientUom: 'bunch',
    storageToRecipeFactor: 1,
    purchaseUom: 'bunch',
    purchaseToStorageFactor: 1,
    purchasingUnits: [
      { name: 'ربطة', nameEn: 'bunch', factorToStorage: 1 },
      { name: 'كرتون 12 ربطة', nameEn: 'crate_12', factorToStorage: 12 },
    ],
  },
  tomato_box: {
    id: 'tomato_box',
    labelAr: 'طماطم — صندوق → جرام',
    storageUom: 'g',
    recipeUom: 'g',
    ingredientUom: 'g',
    storageToRecipeFactor: 1,
    purchaseUom: 'box_5kg',
    purchaseToStorageFactor: 5000,
    purchasingUnits: [
      { name: 'صندوق 5 كجم', nameEn: 'box_5kg', factorToStorage: 5000 },
      { name: 'كيلو', nameEn: 'kg', factorToStorage: 1000 },
      { name: 'جرام', nameEn: 'g', factorToStorage: 1 },
    ],
  },
};

function presetById(id) {
  return UNIT_PRESETS[String(id || '').trim()] || null;
}

function normalizePurchasingUnitsInput(raw, fallbackPurchaseUom, fallbackFactor) {
  const list = Array.isArray(raw) ? raw : [];
  if (list.length === 0) {
    return [
      {
        id: newId('pu'),
        name: String(fallbackPurchaseUom || 'unit'),
        factorToStorage: roundQty(fallbackFactor ?? 1),
      },
    ];
  }
  return list.map((u) => ({
    id: u.id || newId('pu'),
    name: String(u.name || u.purchaseUom || 'unit').trim(),
    nameEn: String(u.nameEn || u.name_en || '').trim() || undefined,
    factorToStorage: roundQty(u.factorToStorage ?? u.factor_to_storage ?? 1),
  }));
}

function applyPresetToItemBody(body, presetId) {
  const preset = presetById(presetId);
  if (!preset) return body;
  const purchasingUnits = preset.purchasingUnits.map((u) => ({
    ...u,
    id: newId('pu'),
  }));
  return {
    ...body,
    unitPresetId: preset.id,
    storageUom: preset.storageUom,
    recipeUom: preset.recipeUom,
    ingredientUom: preset.ingredientUom,
    storageToRecipeFactor: preset.storageToRecipeFactor,
    purchaseUom: preset.purchaseUom,
    purchaseToStorageFactor: preset.purchaseToStorageFactor,
    purchasingUnits,
  };
}

module.exports = {
  UNIT_PRESETS,
  presetById,
  normalizePurchasingUnitsInput,
  applyPresetToItemBody,
};