'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const {
  gateInventoryRequest,
  isPurchaserStaff,
  isPurchaserBlockedAdminPath,
  purchaserPathAllowed,
} = require('../lib/inventory/inventoryRouteAccess');
const { PERMISSION_KEYS } = require('../lib/posPermissions');

const purchaserAuth = {
  role: 'cashier',
  roleId: 'purchaser',
  staffId: 'staff_p1',
  staffName: 'أحمد المشتريات',
  permissions: { [PERMISSION_KEYS.MANAGE_PURCHASES]: true },
};

const cashierAuth = {
  role: 'cashier',
  roleId: 'cashier',
  permissions: { [PERMISSION_KEYS.MANAGE_PURCHASES]: false },
};

const adminAuth = { role: 'restaurant_admin', restaurantId: 'r1' };

test('isPurchaserStaff detects purchaser role', () => {
  assert.equal(isPurchaserStaff(purchaserAuth), true);
  assert.equal(isPurchaserStaff(cashierAuth), false);
  assert.equal(isPurchaserStaff(adminAuth), false);
});

test('purchaser can access purchase routes only', () => {
  assert.equal(
    gateInventoryRequest(purchaserAuth, '/api/inventory/purchases', 'GET').ok,
    true,
  );
  assert.equal(
    gateInventoryRequest(purchaserAuth, '/api/inventory/purchases', 'POST').ok,
    true,
  );
  assert.equal(
    gateInventoryRequest(purchaserAuth, '/api/inventory/recipes', 'GET').ok,
    false,
  );
  assert.equal(
    gateInventoryRequest(cashierAuth, '/api/inventory/purchases', 'POST').ok,
    false,
  );
});

test('purchaser blocked from analytics and menu admin APIs', () => {
  assert.equal(isPurchaserBlockedAdminPath('/api/analytics/pnl', 'GET'), true);
  assert.equal(isPurchaserBlockedAdminPath('/api/expenses', 'GET'), true);
  assert.equal(isPurchaserBlockedAdminPath('/api/items', 'GET'), true);
  assert.equal(
    isPurchaserBlockedAdminPath('/api/inventory/purchases/pur_1/close', 'POST'),
    false,
  );
  assert.equal(purchaserPathAllowed('/api/inventory/purchases/pur_1/close', 'POST'), true);
});