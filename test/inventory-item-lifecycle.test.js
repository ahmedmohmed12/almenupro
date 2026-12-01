'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  assessItemUsage,
  applyInventoryItemPatch,
  tryDeleteInventoryItem,
} = require('../lib/inventory/inventoryItemLifecycle');
const { attachTenant } = require('../lib/inventory/inventoryRepository');
const { MOVE_REFERENCE } = require('../lib/inventory/constants');
const { summarizeInventoryMoveCosts } = require('../lib/inventoryFoodCostBridge');

const tenantId = 'tenant_lc';

function blankBlob() {
  return {
    items: [],
    moves: [],
    recipes: [],
    packagingProfiles: [],
    purchases: [],
    transfers: [],
    productions: [],
    wasteDocuments: [],
    inventoryCounts: [],
  };
}

function item(id, extra = {}) {
  return attachTenant(
    {
      id,
      name: 'Test',
      itemType: 'RAW',
      recipeUom: 'g',
      storageUom: 'kg',
      storageToRecipeFactor: 1000,
      currentQty: 5,
      avgCost: 1,
      isActive: true,
      ...extra,
    },
    tenantId,
  );
}

test('unused item can be hard-deleted', () => {
  const blob = blankBlob();
  blob.items = [item('inv_a')];
  const usage = assessItemUsage(blob, tenantId, 'inv_a');
  assert.equal(usage.canHardDelete, true);
  const result = tryDeleteInventoryItem(blob, tenantId, 'inv_a');
  assert.equal(result.deleted, true);
  assert.equal(blob.items.length, 0);
});

test('item with moves cannot be hard-deleted', () => {
  const blob = blankBlob();
  blob.items = [item('inv_b')];
  blob.moves = [
    attachTenant(
      {
        id: 'm1',
        itemId: 'inv_b',
        referenceType: MOVE_REFERENCE.POS_ORDER,
        qtyInRecipeUom: 1,
        unitCostSnapshot: 0.5,
        totalCost: 0.5,
        createdAt: new Date().toISOString(),
      },
      tenantId,
    ),
  ];
  const usage = assessItemUsage(blob, tenantId, 'inv_b');
  assert.equal(usage.canHardDelete, false);
  assert.throws(
    () => tryDeleteInventoryItem(blob, tenantId, 'inv_b'),
    /لا يمكن حذف/,
  );
  assert.equal(blob.items.length, 1);
});

test('archive deactivates item with history', () => {
  const blob = blankBlob();
  const row = item('inv_c');
  blob.items = [row];
  blob.recipes = [
    attachTenant(
      {
        id: 'r1',
        menuItemId: '101',
        ingredients: [{ itemId: 'inv_c', qtyInRecipeUom: 10 }],
      },
      tenantId,
    ),
  ];
  const usage = assessItemUsage(blob, tenantId, 'inv_c');
  const { item: next, archived } = applyInventoryItemPatch(row, { isActive: false }, usage);
  assert.equal(archived, true);
  assert.equal(next.isActive, false);
  assert.ok(next.archivedAt);
});

test('sensitive UOM patch requires acknowledgement when history exists', () => {
  const row = item('inv_d', { storageToRecipeFactor: 1000 });
  const usage = {
    hasHistory: true,
    moveCount: 2,
    recipeLinkCount: 0,
    packagingLinkCount: 0,
    documentLineCount: 0,
    canHardDelete: false,
  };
  assert.throws(
    () =>
      applyInventoryItemPatch(row, { storageToRecipeFactor: 500 }, usage),
    (err) => err.errorCode === 'SENSITIVE_CHANGE_WARNING',
  );
  const { item: patched } = applyInventoryItemPatch(
    row,
    { storageToRecipeFactor: 500, acknowledgeSensitiveChange: true },
    usage,
  );
  assert.equal(patched.storageToRecipeFactor, 500);
});

test('COGS summary unchanged after archiving linked item', () => {
  const blob = blankBlob();
  const iso = new Date().toISOString();
  blob.items = [item('inv_e', { isActive: false, archivedAt: iso })];
  blob.moves = [
    attachTenant(
      {
        id: 'm2',
        itemId: 'inv_e',
        referenceType: MOVE_REFERENCE.POS_ORDER,
        qtyInRecipeUom: 2,
        unitCostSnapshot: 0.25,
        totalCost: 0.5,
        createdAt: iso,
      },
      tenantId,
    ),
  ];
  const summary = summarizeInventoryMoveCosts(blob, tenantId, {
    branchId: tenantId,
    fromTs: Date.now() - 86400000,
    toTs: Date.now() + 86400000,
  });
  assert.equal(summary.recipeCogsActual, 0.5);
});