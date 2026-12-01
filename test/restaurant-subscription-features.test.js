'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  mergeRestaurantSubscriptionFeatures,
  normalizeFeatures,
  isInventoryEnabled,
} = require('../lib/diningTables');

test('mergeRestaurantSubscriptionFeatures honors explicit false for inventory', () => {
  const merged = mergeRestaurantSubscriptionFeatures(
    { inventoryEnabled: false, features: { inventoryEnabled: true } },
    { inventoryEnabled: true },
  );
  assert.equal(merged.inventoryEnabled, false);
});

test('mergeRestaurantSubscriptionFeatures enables inventory from nested features', () => {
  const merged = mergeRestaurantSubscriptionFeatures(
    { features: { inventoryEnabled: true } },
    {},
  );
  assert.equal(merged.inventoryEnabled, true);
});

test('merged inventory survives active subscription on settings check', () => {
  const features = mergeRestaurantSubscriptionFeatures(
    { inventoryEnabled: true },
    {},
  );
  const restaurant = {
    subscriptionStatus: 'active',
    features,
  };
  assert.equal(isInventoryEnabled(restaurant), true);
  assert.equal(normalizeFeatures(features).inventoryEnabled, true);
});

test('false inventory payload overrides prior enabled feature', () => {
  const merged = mergeRestaurantSubscriptionFeatures({ inventoryEnabled: false }, {
    inventoryEnabled: true,
    tableManagement: true,
  });
  assert.equal(merged.inventoryEnabled, false);
  assert.equal(merged.tableManagement, true);
});