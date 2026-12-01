'use strict';

const { scopeTenant } = require('./inventoryRepository');
const { patchInventoryItem } = require('./inventoryModels');
const { roundQty } = require('./constants');

const SENSITIVE_PATCH_KEYS = [
  'purchaseUom',
  'purchase_uom',
  'storageUom',
  'storage_uom',
  'recipeUom',
  'recipe_uom',
  'ingredientUom',
  'ingredient_uom',
  'purchaseToStorageFactor',
  'purchase_to_storage_factor',
  'storageToRecipeFactor',
  'storage_to_recipe_factor',
  'conversionFactor',
  'conversion_factor',
  'purchasingUnits',
  'itemType',
  'item_type',
];

function docLines(blob, key, tenantId) {
  return scopeTenant(blob[key] || [], tenantId);
}

function linesReferencingItem(lines, itemId) {
  const id = String(itemId);
  let n = 0;
  for (const line of lines || []) {
    if (String(line.itemId) === id) n += 1;
    if (String(line.prepItemId) === id) n += 1;
  }
  return n;
}

/**
 * Posted moves, recipe/packaging links, and transactional documents.
 */
function assessItemUsage(blob, tenantId, itemId) {
  const id = String(itemId);
  let moveCount = 0;
  let recipeLinkCount = 0;
  let packagingLinkCount = 0;
  let documentLineCount = 0;

  for (const m of scopeTenant(blob.moves || [], tenantId)) {
    if (String(m.itemId) === id) moveCount += 1;
  }

  for (const r of scopeTenant(blob.recipes || [], tenantId)) {
    if (String(r.prepItemId) === id) recipeLinkCount += 1;
    for (const ing of r.ingredients || []) {
      if (String(ing.itemId) === id) recipeLinkCount += 1;
    }
  }

  for (const p of scopeTenant(blob.packagingProfiles || [], tenantId)) {
    for (const line of p.lines || []) {
      if (String(line.itemId) === id) packagingLinkCount += 1;
    }
  }

  for (const row of docLines(blob, 'purchases', tenantId)) {
    documentLineCount += linesReferencingItem(row.lines, id);
  }
  for (const row of docLines(blob, 'transfers', tenantId)) {
    documentLineCount += linesReferencingItem(row.lines, id);
  }
  for (const row of docLines(blob, 'productions', tenantId)) {
    documentLineCount += linesReferencingItem(row.lines, id);
    if (String(row.prepItemId) === id) documentLineCount += 1;
  }
  for (const row of docLines(blob, 'wasteDocuments', tenantId)) {
    documentLineCount += linesReferencingItem(row.lines, id);
  }
  for (const row of docLines(blob, 'inventoryCounts', tenantId)) {
    documentLineCount += linesReferencingItem(row.lines, id);
  }

  const hasHistory =
    moveCount > 0 ||
    recipeLinkCount > 0 ||
    packagingLinkCount > 0 ||
    documentLineCount > 0;

  return {
    itemId: id,
    moveCount,
    recipeLinkCount,
    packagingLinkCount,
    documentLineCount,
    hasHistory,
    canHardDelete: !hasHistory,
  };
}

function bodyTouchesSensitiveFields(body) {
  if (!body || typeof body !== 'object') return false;
  return SENSITIVE_PATCH_KEYS.some((key) => body[key] !== undefined);
}

function comparableFactor(value) {
  return roundQty(value ?? 1);
}

function sensitiveFieldChanges(existing, body) {
  const warnings = [];
  const pairs = [
    ['purchaseUom', 'purchase_uom'],
    ['storageUom', 'storage_uom'],
    ['recipeUom', 'recipe_uom'],
    ['ingredientUom', 'ingredient_uom'],
    ['itemType', 'item_type'],
  ];
  for (const [camel, snake] of pairs) {
    const incoming = body[camel] ?? body[snake];
    if (incoming === undefined) continue;
    const before = String(existing[camel] ?? '').trim();
    const after = String(incoming).trim();
    if (before && after && before !== after) {
      warnings.push({
        field: camel,
        messageAr:
          camel === 'itemType'
            ? 'تغيير نوع المادة (RAW/PREP) قد يؤثر على الوصفات والتقارير التاريخية.'
            : `تغيير وحدة المادة (${before} → ${after}) لا يعيد حساب حركات AVCO المسجّلة سابقاً.`,
      });
    }
  }
  const factorIn =
    body.storageToRecipeFactor ??
    body.storage_to_recipe_factor ??
    body.conversionFactor ??
    body.conversion_factor;
  if (factorIn != null) {
    const before = comparableFactor(
      existing.storageToRecipeFactor ?? existing.conversionFactor,
    );
    const after = comparableFactor(factorIn);
    if (before !== after) {
      warnings.push({
        field: 'storageToRecipeFactor',
        messageAr:
          'تغيير معامل التخزين → الوصفة لا يعدّل تكاليف الحركات المغلقة؛ التقارير التاريخية تحتفظ بالقيم المسجّلة وقت الحركة.',
      });
    }
  }
  const ptsIn = body.purchaseToStorageFactor ?? body.purchase_to_storage_factor;
  if (ptsIn != null) {
    const before = comparableFactor(existing.purchaseToStorageFactor);
    const after = comparableFactor(ptsIn);
    if (before !== after) {
      warnings.push({
        field: 'purchaseToStorageFactor',
        messageAr:
          'تغيير معامل الشراء → التخزين لا يعيد تسعير المشتريات المغلقة أو AVCO التاريخي.',
      });
    }
  }
  if (body.purchasingUnits !== undefined) {
    warnings.push({
      field: 'purchasingUnits',
      messageAr: 'تعديل وحدات الشراء قد لا يتوافق مع فواتير المشتريات المسجّلة سابقاً.',
    });
  }
  return warnings;
}

function applyInventoryItemPatch(existing, body, usage) {
  const archiveToggle =
    body.isActive === false ||
    body.archive === true ||
    body.archived === true;
  const reactivate = body.isActive === true || body.unarchive === true;

  if (archiveToggle && !reactivate) {
    const next = {
      ...existing,
      isActive: false,
      archivedAt: body.archivedAt || new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    if (body.name !== undefined) {
      next.name = String(body.name).trim();
    }
    return { item: next, warnings: [], archived: true };
  }

  if (reactivate) {
    const next = patchInventoryItem(
      {
        ...existing,
        isActive: true,
        archivedAt: null,
      },
      body,
    );
    next.isActive = true;
    next.archivedAt = null;
    return { item: next, warnings: [] };
  }

  let warnings = [];
  if (usage.hasHistory && bodyTouchesSensitiveFields(body)) {
    warnings = sensitiveFieldChanges(existing, body);
    if (warnings.length > 0 && !body.acknowledgeSensitiveChange) {
      const err = new Error(
        'يتطلب التعديل تأكيداً: المادة لها حركات أو وصفات مرتبطة. أعد الطلب مع acknowledgeSensitiveChange.',
      );
      err.code = 409;
      err.errorCode = 'SENSITIVE_CHANGE_WARNING';
      err.warnings = warnings;
      err.usage = usage;
      throw err;
    }
  }

  const next = patchInventoryItem(existing, body);
  if (body.isActive !== undefined) {
    next.isActive = body.isActive !== false;
    if (next.isActive) next.archivedAt = null;
  }
  return { item: next, warnings };
}

function tryDeleteInventoryItem(blob, tenantId, itemId) {
  const usage = assessItemUsage(blob, tenantId, itemId);
  if (!usage.canHardDelete) {
    const err = new Error(
      'لا يمكن حذف المادة نهائياً: توجد حركات مخزون أو وصفات مرتبطة. استخدم تعطيل/أرشفة بدلاً من الحذف.',
    );
    err.code = 409;
    err.errorCode = 'ITEM_HAS_HISTORY';
    err.usage = usage;
    throw err;
  }
  const id = String(itemId);
  blob.items = (blob.items || []).filter(
    (row) =>
      !(
        String(row.tenantId || row.restaurantId || row.tenant_id) === String(tenantId) &&
        String(row.id) === id
      ),
  );
  return { deleted: true, itemId: id, usage };
}

module.exports = {
  assessItemUsage,
  applyInventoryItemPatch,
  tryDeleteInventoryItem,
  sensitiveFieldChanges,
  bodyTouchesSensitiveFields,
};