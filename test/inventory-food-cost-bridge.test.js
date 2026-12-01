'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  summarizeInventoryMoveCosts,
  resolveUnitCostForMenuItem,
  parseReportRange,
} = require('../lib/inventoryFoodCostBridge');
const { computeFoodCostReport } = require('../lib/foodCostReportAnalytics');
const { computeProfitAndLoss } = require('../lib/pnlAnalytics');
const { computeDailySalesAnalytics } = require('../lib/platformSalesAnalytics');
const { MOVE_REFERENCE } = require('../lib/inventory/constants');

const tenantId = 'rest_inv_test';
const branchId = tenantId;
const now = new Date();
const iso = now.toISOString();

function sampleBlob() {
  return {
    items: [
      {
        id: 'raw_flour',
        tenantId,
        name: 'دقيق',
        uom: 'kg',
        avgCost: 2,
      },
    ],
    recipes: [
      {
        tenantId,
        menuItemId: '101',
        ingredients: [{ itemId: 'raw_flour', qtyInRecipeUom: 0.1 }],
      },
    ],
    packagingProfiles: [],
    moves: [
      {
        tenantId,
        branchId,
        referenceType: MOVE_REFERENCE.POS_ORDER,
        createdAt: iso,
        qtyInRecipeUom: 1,
        unitCostSnapshot: 0.5,
        totalCost: 0.5,
      },
      {
        tenantId,
        branchId,
        referenceType: MOVE_REFERENCE.PURCHASE,
        createdAt: iso,
        qtyInRecipeUom: 10,
        unitCostSnapshot: 2,
        totalCost: 20,
      },
      {
        tenantId,
        branchId,
        referenceType: MOVE_REFERENCE.WASTE,
        createdAt: iso,
        qtyInRecipeUom: 1,
        unitCostSnapshot: 1,
        totalCost: 1,
      },
    ],
  };
}

test('summarizeInventoryMoveCosts aggregates POS COGS, waste, and purchases', () => {
  const range = parseReportRange({ days: 7 });
  const summary = summarizeInventoryMoveCosts(sampleBlob(), tenantId, {
    branchId,
    fromTs: range.startMs,
    toTs: range.endMs,
  });
  assert.equal(summary.recipeCogsActual, 0.5);
  assert.equal(summary.wasteShrinkageCost, 1);
  assert.ok(summary.purchasesReceivedValue >= 0);
  assert.equal(summary.moveCount, 3);
});

test('resolveUnitCostForMenuItem uses AVCO recipe when menu cost_price missing', () => {
  const blob = sampleBlob();
  const resolved = resolveUnitCostForMenuItem({
    menuItemId: 101,
    menuItem: { id: 101, price: 3, restaurantId: tenantId },
    order: { orderSource: 'pos' },
    inventoryBlob: blob,
    tenantId,
  });
  assert.ok(resolved.unitCost > 0);
  assert.equal(resolved.source, 'inventory_recipe');
});

test('food cost report prefers actual recipe COGS from inventory moves', () => {
  const range = parseReportRange({ days: 7 });
  const moveSummary = summarizeInventoryMoveCosts(sampleBlob(), tenantId, {
    branchId,
    fromTs: range.startMs,
    toTs: range.endMs,
  });
  const orders = [
    {
      restaurantId: tenantId,
      status: 'delivered',
      orderSource: 'pos',
      createdAt: iso,
      items: [{ menuItemId: 101, quantity: 2, unitPrice: 5, name: 'صنف' }],
    },
  ];
  const menuItems = [{ id: 101, restaurantId: tenantId, price: 5, name: 'صنف' }];
  const report = computeFoodCostReport(orders, menuItems, tenantId, {
    days: 7,
    inventoryBlob: sampleBlob(),
    inventoryMoveSummary: moveSummary,
  });
  assert.equal(report.summary.totalFoodCostActual, 0.5);
  assert.equal(report.summary.totalFoodCost, 0.5);
  assert.ok(report.summary.overallFoodCostPercent > 0);
  assert.ok(report.items[0].totalFoodCost > 0 || report.items[0].costPrice != null);
});

test('P&L subtracts COGS and waste without double-counting purchases', () => {
  const range = parseReportRange({ days: 7 });
  const moveSummary = summarizeInventoryMoveCosts(sampleBlob(), tenantId, {
    branchId,
    fromTs: range.startMs,
    toTs: range.endMs,
  });
  const orders = [
    {
      restaurantId: tenantId,
      status: 'delivered',
      totalPrice: 10,
      createdAt: iso,
    },
  ];
  const report = computeProfitAndLoss(orders, [], tenantId, {
    days: 7,
    inventoryMoveSummary: moveSummary,
  });
  assert.equal(report.summary.foodCostCogs, 0.5);
  assert.equal(report.summary.inventoryWasteCost, 1);
  assert.equal(report.summary.netRevenue, 10);
  assert.equal(report.summary.netProfit, 8.5);
});

test('daily sales surfaces inventory summary on unified sales report', () => {
  const moveSummary = {
    recipeCogsActual: 2,
    wasteShrinkageCost: 0.5,
    purchasesReceivedValue: 50,
  };
  const report = computeDailySalesAnalytics(
  [
      {
        restaurantId: tenantId,
        status: 'delivered',
        totalPrice: 20,
        createdAt: iso,
        orderSource: 'pos',
      },
    ],
    tenantId,
    { days: 7, inventoryMoveSummary: moveSummary },
  );
  assert.equal(report.summary.foodCostCogsActual, 2);
  assert.equal(report.inventorySummary.recipeCogsActual, 2);
  assert.equal(report.summary.foodCostPercent, 10);
});