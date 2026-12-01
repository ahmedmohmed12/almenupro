'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { attachTenant } = require('../lib/inventory/inventoryRepository');
const { createPurchaseRecord, approvePurchase } = require('../lib/inventory/purchasingService');
const { enrichPurchaseOnCreate } = require('../lib/inventory/purchaseAudit');

const tenantId = 'rest_pur';

function mockDataStore(initial) {
  let doc = initial;
  return {
    readNamedDoc: async () => doc,
    writeNamedDoc: async (_, data) => {
      doc = data;
    },
    _get: () => doc,
  };
}

test('create purchase stores submittedBy audit trail', () => {
  const auth = {
    staffId: 'st1',
    staffName: 'مشتري',
    role: 'cashier',
    roleId: 'purchaser',
  };
  const body = enrichPurchaseOnCreate(
    {
      vendorName: 'توريدات',
      invoiceRef: 'INV-9',
      lines: [{ itemId: 'flour', qtyInPurchaseUom: 2, unitCostInPurchaseUom: 5 }],
    },
    auth,
    tenantId,
  );
  const item = attachTenant(
    {
      id: 'flour',
      purchaseUom: 'kg',
      storageUom: 'kg',
      storageToRecipeFactor: 1000,
      currentQty: 0,
      avgCost: 0,
    },
    tenantId,
  );
  const purchase = createPurchaseRecord(body, tenantId, tenantId, new Map([['flour', item]]));
  assert.equal(purchase.submittedBy.staffId, 'st1');
  assert.ok(purchase.submittedAt);
  assert.equal(purchase.invoiceRef, 'INV-9');
});

test('approve purchase updates qty and AVCO and sets postedAt', async () => {
  const flour = attachTenant(
    {
      id: 'flour',
      name: 'دقيق',
      itemType: 'RAW',
      purchaseUom: 'kg',
      storageUom: 'kg',
      recipeUom: 'g',
      storageToRecipeFactor: 1000,
      currentQty: 0,
      avgCost: 0,
    },
    tenantId,
  );
  const purchase = createPurchaseRecord(
    {
      vendorName: 'مورد',
      lines: [{ itemId: 'flour', qtyInPurchaseUom: 1, unitCostInPurchaseUom: 2 }],
    },
    tenantId,
    tenantId,
    new Map([['flour', flour]]),
  );
  const dataStore = mockDataStore({
    items: [flour],
    moves: [],
    purchases: [purchase],
    recipes: [],
    locations: [],
    packagingProfiles: [],
    transfers: [],
    productions: [],
    wasteDocuments: [],
    inventoryCounts: [],
    jobs: [],
  });
  await approvePurchase(dataStore, {
    tenantId,
    branchId: tenantId,
    purchaseId: purchase.id,
    approvedBy: 'st1',
    auth: { staffId: 'st1', staffName: 'مشتري', roleId: 'purchaser' },
    readMenuItems: async () => [],
  });
  const saved = dataStore._get();
  const savedItem = saved.items.find((r) => r.id === 'flour');
  assert.equal(savedItem.currentQty, 1000);
  assert.equal(savedItem.avgCost, 0.002);
  const closed = saved.purchases.find((p) => p.id === purchase.id);
  assert.equal(closed.status, 'CLOSED');
  assert.ok(closed.postedAt);
  assert.equal(closed.postedBy.staffId, 'st1');
});