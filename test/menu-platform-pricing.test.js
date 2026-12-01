'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const {
  resolveItemUnitPrice,
  buildPricingChannels,
  resolveSalesChannelKey,
} = require('../lib/menuPlatformPricing');

test('falls back to base price when channel override missing', () => {
  const item = { price: 2.5, platformPrices: { talabat: 3.25 } };
  assert.equal(resolveItemUnitPrice(item, 'pos_takeaway'), 2.5);
  assert.equal(resolveItemUnitPrice(item, 'talabat'), 3.25);
});

test('new sales platform appears in pricing column catalog', () => {
  const channels = buildPricingChannels([
    { id: 'talabat', name: 'Talabat' },
    { id: 'new_app', name: 'New App' },
  ]);
  assert.ok(channels.some((row) => row.id === 'new_app'));
  assert.ok(channels.some((row) => row.id === 'pos_takeaway'));
});

test('resolve sales channel from dine-in and delivery orders', () => {
  assert.equal(
    resolveSalesChannelKey({ orderSource: 'pos_dine_in' }),
    'pos_dine_in',
  );
  assert.equal(
    resolveSalesChannelKey({ orderSource: 'pos', orderType: 'delivery' }),
    'pos_delivery',
  );
  assert.equal(
    resolveSalesChannelKey({ orderSource: 'keeta' }),
    'keeta',
  );
});