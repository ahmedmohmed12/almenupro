'use strict';

const {
  ITEM_TYPE,
  APPLICABLE_ORDER_TYPES,
  roundQty,
  roundMoneyKwd,
  newId,
} = require('./constants');
const { attachTenant } = require('./inventoryRepository');
const {
  normalizePurchasingUnitsInput,
  applyPresetToItemBody,
} = require('./unitPresets');

function createInventoryItem(body, tenantId, branchId) {
  let payload = body;
  if (body.unitPresetId || body.unit_preset_id) {
    payload = applyPresetToItemBody(body, body.unitPresetId || body.unit_preset_id);
  }
  const storageToRecipe = roundQty(
    payload.storageToRecipeFactor ??
      payload.storage_to_recipe_factor ??
      payload.conversionFactor ??
      payload.conversion_factor ??
      1,
  );
  const purchasingUnits = normalizePurchasingUnitsInput(
    payload.purchasingUnits,
    payload.purchaseUom || payload.storageUom,
    payload.purchaseToStorageFactor ?? 1,
  );
  return attachTenant(
    {
      id: payload.id || newId('inv'),
      branchId: String(branchId),
      sku: String(payload.sku || '').trim(),
      name: String(payload.name || '').trim(),
      category: String(payload.category || '').trim(),
      itemType: payload.itemType === ITEM_TYPE.PREP ? ITEM_TYPE.PREP : ITEM_TYPE.RAW,
      unitPresetId: payload.unitPresetId || payload.unit_preset_id || null,
      purchaseUom: String(payload.purchaseUom || payload.purchase_uom || purchasingUnits[0]?.name || 'unit').trim(),
      storageUom: String(payload.storageUom || payload.storage_uom || 'unit').trim(),
      recipeUom: String(
        payload.recipeUom || payload.recipe_uom || payload.ingredientUom || payload.ingredient_uom || 'unit',
      ).trim(),
      ingredientUom: String(
        payload.ingredientUom ||
          payload.ingredient_uom ||
          payload.recipeUom ||
          payload.recipe_uom ||
          'unit',
      ).trim(),
      purchaseToStorageFactor: roundQty(
        payload.purchaseToStorageFactor ?? payload.purchase_to_storage_factor ?? purchasingUnits[0]?.factorToStorage ?? 1,
      ),
      storageToRecipeFactor: storageToRecipe,
      conversionFactor: storageToRecipe,
      currentQty: roundQty(payload.currentQty ?? 0),
      avgCost: roundMoneyKwd(payload.avgCost ?? 0),
      lastPurchasePrice: roundMoneyKwd(payload.lastPurchasePrice ?? 0),
      lastPurchasePriceUom: payload.lastPurchasePriceUom || 'recipe',
      ...(() => {
        const level = roundQty(
          payload.minStockAlert ??
            payload.minStock ??
            payload.min_stock ??
            payload.reorderLevel ??
            payload.reorder_level ??
            payload.minLevel ??
            0,
        );
        return { minStockAlert: level, minLevel: level };
      })(),
      parLevel: roundQty(payload.parLevel ?? payload.par_level ?? 0),
      maxLevel: roundQty(payload.maxLevel ?? payload.max_level ?? 0),
      yieldQty: roundQty(payload.yieldQty ?? payload.yield_qty ?? 1),
      shelfLifeDays: roundQty(payload.shelfLifeDays ?? payload.shelf_life_days ?? 0),
      purchasingUnits,
      branchLevels: Array.isArray(payload.branchLevels)
        ? payload.branchLevels.map((row) => ({
            branchId: String(row.branchId || row.branch_id || branchId),
            minLevel: roundQty(row.minLevel ?? 0),
            parLevel: roundQty(row.parLevel ?? 0),
            maxLevel: roundQty(row.maxLevel ?? 0),
          }))
        : [],
      negativeStockFlag: false,
      isActive: payload.isActive !== false,
      archivedAt: null,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    },
    tenantId,
  );
}

const ITEM_PATCH_KEYS = new Set([
  'name',
  'sku',
  'category',
  'itemType',
  'purchaseUom',
  'storageUom',
  'recipeUom',
  'ingredientUom',
  'purchaseToStorageFactor',
  'storageToRecipeFactor',
  'conversionFactor',
  'minStockAlert',
  'min_stock_alert',
  'minStock',
  'min_stock',
  'reorderLevel',
  'reorder_level',
  'minLevel',
  'parLevel',
  'maxLevel',
  'yieldQty',
  'shelfLifeDays',
  'purchasingUnits',
  'unitPresetId',
  'unit_preset_id',
  'branchLevels',
  'isActive',
  'is_active',
  'archivedAt',
  'archived_at',
]);

function patchInventoryItem(existing, body) {
  const next = { ...existing };
  for (const [key, value] of Object.entries(body || {})) {
    const normalized =
      key === 'min_stock_alert'
        ? 'minStockAlert'
        : key === 'min_stock'
          ? 'minStock'
          : key === 'reorder_level'
            ? 'reorderLevel'
            : key === 'purchase_uom'
          ? 'purchaseUom'
          : key === 'storage_uom'
            ? 'storageUom'
        : key === 'recipe_uom'
            ? 'recipeUom'
            : key === 'ingredient_uom'
              ? 'ingredientUom'
              : key === 'purchase_to_storage_factor'
                ? 'purchaseToStorageFactor'
                : key === 'storage_to_recipe_factor'
                  ? 'storageToRecipeFactor'
                  : key === 'conversion_factor'
                    ? 'conversionFactor'
                    : key === 'item_type'
                      ? 'itemType'
                      : key === 'is_active'
                        ? 'isActive'
                        : key === 'archived_at'
                          ? 'archivedAt'
                          : key;
    if (!ITEM_PATCH_KEYS.has(normalized)) continue;
    if (normalized === 'storageToRecipeFactor' || normalized === 'conversionFactor') {
      next.storageToRecipeFactor = roundQty(value);
      next.conversionFactor = next.storageToRecipeFactor;
    } else if (normalized === 'purchaseToStorageFactor') {
      next.purchaseToStorageFactor = roundQty(value);
    } else if (
      normalized === 'minStockAlert' ||
      normalized === 'minStock' ||
      normalized === 'reorderLevel'
    ) {
      const level = roundQty(value);
      next.minStockAlert = level;
      next.minLevel = level;
    } else if (normalized === 'minLevel' || normalized === 'parLevel' || normalized === 'maxLevel') {
      next[normalized] = roundQty(value);
    } else if (normalized === 'yieldQty' || normalized === 'shelfLifeDays') {
      next[normalized] = roundQty(value);
    } else if (normalized === 'ingredientUom') {
      next.ingredientUom = String(value).trim();
      next.recipeUom = next.ingredientUom;
    } else if (normalized === 'recipeUom') {
      next.recipeUom = String(value).trim();
      next.ingredientUom = next.recipeUom;
    } else if (normalized === 'purchasingUnits' && Array.isArray(value)) {
      next.purchasingUnits = value.map((u) => ({
        id: u.id || newId('pu'),
        name: String(u.name || u.purchaseUom || 'unit'),
        factorToStorage: roundQty(u.factorToStorage ?? u.factor_to_storage ?? 1),
      }));
    } else if (normalized === 'branchLevels' && Array.isArray(value)) {
      next.branchLevels = value.map((row) => ({
        branchId: String(row.branchId || row.branch_id || next.branchId),
        minLevel: roundQty(row.minLevel ?? 0),
        parLevel: roundQty(row.parLevel ?? 0),
        maxLevel: roundQty(row.maxLevel ?? 0),
      }));
    } else if (normalized === 'itemType') {
      next.itemType = value === ITEM_TYPE.PREP ? ITEM_TYPE.PREP : ITEM_TYPE.RAW;
    } else if (normalized === 'isActive' || normalized === 'is_active') {
      next.isActive = value !== false;
      if (next.isActive) next.archivedAt = null;
    } else if (normalized === 'archivedAt' || normalized === 'archived_at') {
      next.archivedAt = value || null;
    } else {
      next[normalized] = value;
    }
  }
  next.updatedAt = new Date().toISOString();
  return next;
}

function publicInventoryItem(item, extra = {}) {
  return {
    ...item,
    isActive: item.isActive !== false,
    stockValue: roundMoneyKwd((Number(item.currentQty) || 0) * (Number(item.avgCost) || 0)),
    ...extra,
  };
}

function normalizeRecipe(body, tenantId, branchId) {
  return attachTenant(
    {
      id: body.id || newId('rcp'),
      branchId: String(branchId || tenantId),
      menuItemId: body.menuItemId != null ? String(body.menuItemId) : null,
      modifierId: body.modifierId != null ? String(body.modifierId) : null,
      prepItemId: body.prepItemId != null ? String(body.prepItemId) : null,
      expectedYieldQty: roundQty(body.expectedYieldQty || body.yieldQty || 1),
      minMarginPct: Number(body.minMarginPct) || 0.25,
      ingredients: (Array.isArray(body.ingredients) ? body.ingredients : []).map((line) => ({
        itemId: String(line.itemId),
        qtyInRecipeUom: roundQty(line.qtyInRecipeUom || line.qty || 0),
        applicableOrderTypes: normalizeApplicableOrderTypes(line.applicableOrderTypes),
      })),
      updatedAt: new Date().toISOString(),
    },
    tenantId,
  );
}

function normalizePackagingProfile(body, tenantId) {
  return attachTenant(
    {
      id: body.id || newId('pkg'),
      channel: String(body.channel || 'TAKEAWAY').toUpperCase(),
      lines: (Array.isArray(body.lines) ? body.lines : []).map((line) => ({
        itemId: String(line.itemId),
        qtyInRecipeUom: roundQty(line.qtyInRecipeUom || line.qty || 0),
      })),
      updatedAt: new Date().toISOString(),
    },
    tenantId,
  );
}

function normalizeApplicableOrderTypes(raw) {
  if (!raw || raw === 'ALL') return ['ALL'];
  const list = Array.isArray(raw) ? raw : [raw];
  const normalized = list.map((v) => String(v).toUpperCase());
  return normalized.every((v) => APPLICABLE_ORDER_TYPES.includes(v))
    ? normalized
    : ['ALL'];
}

module.exports = {
  createInventoryItem,
  patchInventoryItem,
  publicInventoryItem,
  normalizeRecipe,
  normalizePackagingProfile,
  normalizeApplicableOrderTypes,
};