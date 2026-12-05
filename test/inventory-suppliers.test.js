'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { attachTenant } = require('../lib/inventory/inventoryRepository');
const { normalizeSupplier, listSuppliersWithTotals } = require('../lib/inventory/suppliersService');
const { applySupplierPayment, buildStockAlerts } = require('../lib/inventory/supplierPaymentsService');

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
  assert.equal(list[0].totalPaid, 10);
  const created = normalizeSupplier({ name: 'مورد' }, tenantId);
  assert.equal(created.name, 'مورد');
});

test('supplier partial payment reduces purchase due', () => {
  const tenantId = 'rest_pay';
  const blob = {
    suppliers: [],
    supplierPayments: [],
    purchases: [
      {
        tenantId,
        id: 'p1',
        supplierId: 'sup1',
        status: 'CLOSED',
        subtotal: 50,
        totalWithTax: 50,
        amountPaid: 20,
        amountDue: 30,
      },
    ],
    items: [],
  };
  const out = applySupplierPayment(blob, tenantId, { supplierId: 'sup1', amount: 10 });
  assert.equal(out.applied, 10);
  assert.equal(blob.purchases[0].amountDue, 20);
  const alerts = buildStockAlerts(
    {
      items: [
        { tenantId, id: 'a', name: 'A', itemType: 'RAW', currentQty: 0, minStockAlert: 5 },
        { tenantId, id: 'b', name: 'B', itemType: 'RAW', currentQty: 2, minStockAlert: 5 },
      ],
    },
    tenantId,
  );
  assert.equal(alerts.depleted.length, 1);
  assert.equal(alerts.lowStock.length, 1);
});