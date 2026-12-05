'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { attachTenant } = require('../lib/inventory/inventoryRepository');
const { normalizeSupplier, listSuppliersWithTotals } = require('../lib/inventory/suppliersService');

test('supplier totals sum closed purchases by supplier id', () => {
  const tenantId = 'rest_sup';
  const suppliers = [
    attachTenant({ id: 'sup1', name: 'A', phone: '', notes: '' }, tenantId),
  ];
  const purchases = [
    attachTenant(
      {
        id: 'p1',
        supplierId: 'sup1',
        status: 'CLOSED',
        subtotal: 10,
        totalWithTax: 10,
      },
      tenantId,
    ),
    attachTenant(
      {
        id: 'p2',
        supplierId: 'sup1',
        status: 'DRAFT',
        subtotal: 99,
        totalWithTax: 99,
      },
      tenantId,
    ),
  ];
  const list = listSuppliersWithTotals({ suppliers, purchases }, tenantId);
  assert.equal(list[0].totalPurchases, 10);
  const created = normalizeSupplier({ name: 'مورد' }, tenantId);
  assert.equal(created.name, 'مورد');
});