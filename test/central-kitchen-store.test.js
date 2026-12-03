'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  findRestaurantBucket,
  upsertProduct,
  upsertBranch,
  createDispatch,
  settleBalances,
  buildStateResponse,
} = require('../lib/centralKitchenStore');

test('dispatch increases branch open balance; settle resets it', () => {
  const bucket = findRestaurantBucket([], 'rest_demo');
  upsertProduct(bucket, { name: 'عجين', unitPrice: 2 });
  upsertBranch(bucket, { name: 'فرع 1' });
  const productId = bucket.products[0].id;
  const branchId = bucket.branches[0].id;
  const dispatch = createDispatch(bucket, {
    branchId,
    lines: [{ productId, quantity: 3 }],
  });
  assert.equal(dispatch.total, 6);
  assert.equal(bucket.branches[0].openBalance, 6);
  const settled = settleBalances(bucket, { branchId });
  assert.equal(settled.totalClosed, 6);
  assert.equal(bucket.branches[0].openBalance, 0);
  assert.equal(buildStateResponse(bucket).openTotal, 0);
});

test('partial settlement reduces open balance and leaves remainder', () => {
  const bucket = findRestaurantBucket([], 'rest_partial');
  upsertProduct(bucket, { name: 'عجين', unitPrice: 10 });
  upsertBranch(bucket, { name: 'فرع أ' });
  const productId = bucket.products[0].id;
  const branchId = bucket.branches[0].id;
  createDispatch(bucket, {
    branchId,
    lines: [{ productId, quantity: 5 }],
  });
  assert.equal(bucket.branches[0].openBalance, 50);
  const settled = settleBalances(bucket, { branchId, paymentAmount: 20 });
  assert.equal(settled.settlements.length, 1);
  assert.equal(settled.settlements[0].kind, 'partial');
  assert.equal(settled.settlements[0].paidAmount, 20);
  assert.equal(settled.settlements[0].remainingBalance, 30);
  assert.equal(bucket.branches[0].openBalance, 30);
  assert.equal(buildStateResponse(bucket).openTotal, 30);
});