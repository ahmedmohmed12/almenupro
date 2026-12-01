'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createInventoryItem } = require('../lib/inventory/inventoryModels');
const {
  normalizePurchaseLine,
  previewPurchaseLine,
  findPurchasingUnit,
} = require('../lib/inventory/uomConversion');
const { applyPresetToItemBody } = require('../lib/inventory/unitPresets');
const { computeAvco } = require('../lib/inventory/avco');
const { flattenOrderRequirements } = require('../lib/inventory/recipeEngine');

const tenantId = 'rest_test';

function itemFromPreset(presetId, name) {
  const body = applyPresetToItemBody({ name, category: 'test' }, presetId);
  return createInventoryItem(body, tenantId, tenantId);
}

test('chicken: carton purchase converts to pieces', () => {
  const chicken = itemFromPreset('piece', 'دجاج');
  const line = normalizePurchaseLine(
    {
      itemId: chicken.id,
      qtyInPurchaseUom: 2,
      unitCostInPurchaseUom: 5,
      purchaseUom: 'كرتون',
    },
    chicken,
  );
  assert.equal(line.qtyInRecipeUom, 20);
  assert.equal(line.unitCostInRecipeUom, 0.5);
});

test('meat: 2 sacks 40kg => 80_000 g and AVCO', () => {
  const meat = itemFromPreset('weight_gram', 'لحم');
  const line = normalizePurchaseLine(
    {
      itemId: meat.id,
      qtyInPurchaseUom: 2,
      unitCostInPurchaseUom: 36,
      purchaseUom: 'شوال 40 كجم',
    },
    meat,
  );
  assert.equal(line.qtyInRecipeUom, 80000);
  const avco = computeAvco({
    currentQty: 0,
    currentAvgCost: 0,
    purchasedQty: line.qtyInRecipeUom,
    purchaseUnitCost: line.unitCostInRecipeUom,
  });
  assert.equal(avco, line.unitCostInRecipeUom);
  const preview = previewPurchaseLine(2, 36, meat, { purchaseUom: 'شوال 40 كجم' });
  assert.match(preview.previewMessageAr, /80000/);
});

test('rice sack purchase by kg unit', () => {
  const rice = itemFromPreset('weight_gram', 'عيش');
  const line = normalizePurchaseLine(
    {
      qtyInPurchaseUom: 80,
      unitCostInPurchaseUom: 0.04,
      purchaseUnitId: findPurchasingUnit(rice, { purchaseUom: 'كيلو' }).id,
    },
    rice,
  );
  assert.equal(line.qtyInRecipeUom, 80000);
});

test('tomato box converts to grams', () => {
  const tomato = itemFromPreset('tomato_box', 'طماطم');
  const line = normalizePurchaseLine(
    { qtyInPurchaseUom: 3, unitCostInPurchaseUom: 2.5, purchaseUom: 'صندوق 5 كجم' },
    tomato,
  );
  assert.equal(line.qtyInRecipeUom, 15000);
});

test('arugula: fractional bunch recipe need', () => {
  const arugula = itemFromPreset('bunch', 'جرجير');
  const recipes = [
    {
      tenantId,
      menuItemId: 'm1',
      ingredients: [{ itemId: arugula.id, qtyInRecipeUom: 0.25, applicableOrderTypes: ['TAKEAWAY'] }],
    },
  ];
  const itemsById = new Map([[arugula.id, arugula]]);
  const { requirements } = flattenOrderRequirements({
    order: { items: [{ menuItemId: 'm1', quantity: 2 }], orderType: 'takeaway' },
    recipes,
    packagingProfiles: [],
    itemsById,
    tenantId,
  });
  const need = requirements.find((r) => r.itemId === arugula.id);
  assert.equal(need.qtyInRecipeUom, 0.5);
});

test('createInventoryItem persists purchasingUnits from preset', () => {
  const item = itemFromPreset('piece', 'دجاج مجمد');
  assert.ok(Array.isArray(item.purchasingUnits) && item.purchasingUnits.length >= 2);
  assert.equal(item.storageUom, 'piece');
  assert.equal(item.recipeUom, 'piece');
});