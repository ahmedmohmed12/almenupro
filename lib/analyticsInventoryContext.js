'use strict';

const { loadBlob } = require('./inventory/inventoryRepository');
const { inventoryEnabledForTenant } = require('./inventory/inventoryAccess');
const {
  parseReportRange,
  summarizeInventoryMoveCosts,
} = require('./inventoryFoodCostBridge');

async function buildInventoryAnalyticsContext(dataStore, restaurantId, urlSearchParams = {}, options = {}) {
  const readRestaurants =
    typeof dataStore.readRestaurants === 'function'
      ? () => dataStore.readRestaurants()
      : async () => [];

  const enabled = await inventoryEnabledForTenant(readRestaurants, restaurantId);
  if (!enabled) return null;

  const blob = await loadBlob(dataStore);
  const branchId =
    String(urlSearchParams.branch_id || urlSearchParams.branchId || options.branchId || restaurantId)
      .trim() || restaurantId;

  const range = parseReportRange({
    days: options.days,
    startDate: urlSearchParams.start_date || urlSearchParams.startDate,
    endDate: urlSearchParams.end_date || urlSearchParams.endDate,
  });

  const moveSummary = summarizeInventoryMoveCosts(blob, restaurantId, {
    branchId,
    fromTs: range.startMs,
    toTs: range.endMs,
  });

  return {
    blob,
    branchId,
    range,
    moveSummary,
  };
}

module.exports = { buildInventoryAnalyticsContext };