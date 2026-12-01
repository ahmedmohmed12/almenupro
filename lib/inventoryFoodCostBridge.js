'use strict';

const { parseCostPrice } = require('./foodCostAnalytics');
const { roundMoneyKwd, MOVE_REFERENCE } = require('./inventory/constants');
const { scopeTenant } = require('./inventory/inventoryRepository');
const { estimateMenuItemCost } = require('./inventory/recipeCostService');
const { mapSalesChannel } = require('./inventory/recipeEngine');
const { reportPurchasingWasteSummary } = require('./inventory/inventoryReports');

function inRange(iso, fromTs, toTs) {
  const t = Date.parse(iso || 0) || 0;
  return t >= fromTs && t <= toTs;
}

function parseReportRange(options = {}) {
  if (options.startDate || options.endDate || options.start_date || options.end_date) {
    const startRaw = options.startDate || options.start_date;
    const endRaw = options.endDate || options.end_date;
    let end = endRaw ? new Date(endRaw) : new Date();
    if (Number.isNaN(end.getTime())) end = new Date();
    let start = startRaw ? new Date(startRaw) : new Date(end.getTime() - 30 * 24 * 60 * 60 * 1000);
    if (Number.isNaN(start.getTime())) {
      start = new Date(end.getTime() - 30 * 24 * 60 * 60 * 1000);
    }
    start.setHours(0, 0, 0, 0);
    end.setHours(23, 59, 59, 999);
    return { startMs: start.getTime(), endMs: end.getTime(), startDate: start.toISOString(), endDate: end.toISOString() };
  }
  const days = Math.max(1, Number(options.days) || 30);
  const end = new Date();
  const start = new Date(end.getTime() - days * 24 * 60 * 60 * 1000);
  start.setHours(0, 0, 0, 0);
  end.setHours(23, 59, 59, 999);
  return { startMs: start.getTime(), endMs: end.getTime(), startDate: start.toISOString(), endDate: end.toISOString() };
}

function moveLineCost(move) {
  if (move.totalCost != null && Number.isFinite(Number(move.totalCost))) {
    return roundMoneyKwd(move.totalCost);
  }
  const qty = Number(move.qtyInRecipeUom) || 0;
  const unit = Number(move.unitCostSnapshot) || 0;
  return roundMoneyKwd(qty * unit);
}

/**
 * Menu unit cost: stored cost_price, else AVCO recipe (+ packaging by channel).
 */
function resolveUnitCostForMenuItem({
  menuItemId,
  menuItem,
  order,
  inventoryBlob,
  tenantId,
}) {
  const fromMenu = parseCostPrice(menuItem);
  if (fromMenu != null && fromMenu > 0) {
    return { unitCost: fromMenu, source: 'menu_cost_price', recipeCost: fromMenu, packagingCost: 0 };
  }
  if (!inventoryBlob) {
    return { unitCost: 0, source: 'none', recipeCost: 0, packagingCost: 0 };
  }
  const channel = order ? mapSalesChannel(order) : 'TAKEAWAY';
  const est = estimateMenuItemCost({
    menuItemId,
    channel,
    recipes: inventoryBlob.recipes,
    packagingProfiles: inventoryBlob.packagingProfiles,
    items: inventoryBlob.items,
    tenantId,
    menuItem,
  });
  if (est.totalCost > 0) {
    return {
      unitCost: est.totalCost,
      source: 'inventory_recipe',
      recipeCost: est.foodCost,
      packagingCost: est.packagingCost,
    };
  }
  return { unitCost: 0, source: 'none', recipeCost: 0, packagingCost: 0 };
}

/**
 * Posted stock moves: recipe COGS (POS), waste, purchases (reference only — not P&L expense).
 */
function summarizeInventoryMoveCosts(blob, tenantId, { branchId, fromTs, toTs }) {
  if (!blob) {
    return {
      recipeCogsActual: 0,
      wasteShrinkageCost: 0,
      purchasesReceivedValue: 0,
      stocktakeAdjustCost: 0,
      moveCount: 0,
    };
  }

  let moves = scopeTenant(blob.moves || [], tenantId).filter((m) =>
    inRange(m.createdAt, fromTs, toTs),
  );
  if (branchId) {
    moves = moves.filter((m) => String(m.branchId || tenantId) === String(branchId));
  }

  let recipeCogsActual = 0;
  let wasteShrinkageCost = 0;
  let purchasesReceivedValue = 0;
  let stocktakeAdjustCost = 0;

  for (const m of moves) {
    const cost = moveLineCost(m);
    const ref = String(m.referenceType || '');
    if (ref === MOVE_REFERENCE.POS_ORDER) recipeCogsActual += cost;
    else if (ref === MOVE_REFERENCE.WASTE) wasteShrinkageCost += cost;
    else if (ref === MOVE_REFERENCE.PURCHASE) purchasesReceivedValue += cost;
    else if (ref === MOVE_REFERENCE.STOCKTAKE_ADJ) stocktakeAdjustCost += Math.abs(cost);
  }

  const pw = reportPurchasingWasteSummary(blob, tenantId, {
    from: new Date(fromTs).toISOString(),
    to: new Date(toTs).toISOString(),
    branchId,
  });
  const purchaseDocTotal = (pw.purchasesBySupplier || []).reduce(
    (sum, row) => sum + (Number(row.total) || 0),
    0,
  );

  return {
    recipeCogsActual: roundMoneyKwd(recipeCogsActual),
    wasteShrinkageCost: roundMoneyKwd(wasteShrinkageCost),
    purchasesReceivedValue: roundMoneyKwd(
      purchaseDocTotal > 0 ? purchaseDocTotal : purchasesReceivedValue,
    ),
    stocktakeAdjustCost: roundMoneyKwd(stocktakeAdjustCost),
    closedPurchaseCount: pw.closedPurchaseCount || 0,
    closedWasteDocCount: pw.closedWasteDocCount || 0,
    moveCount: moves.length,
    wasteQtyByReason: pw.wasteByReason || [],
  };
}

module.exports = {
  inRange,
  parseReportRange,
  resolveUnitCostForMenuItem,
  summarizeInventoryMoveCosts,
  moveLineCost,
};