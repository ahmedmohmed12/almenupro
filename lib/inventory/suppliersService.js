'use strict';

const { roundMoneyKwd, newId, isDocClosed } = require('./constants');
const { attachTenant, scopeTenant } = require('./inventoryRepository');

function normalizeSupplier(body, tenantId) {
  const name = String(body.name || '').trim();
  if (!name) {
    const err = new Error('اسم المورد مطلوب');
    err.code = 400;
    throw err;
  }
  const now = new Date().toISOString();
  return attachTenant(
    {
      id: body.id || newId('sup'),
      name,
      phone: String(body.phone || '').trim(),
      notes: String(body.notes || body.note || '').trim(),
      createdAt: body.createdAt || now,
      updatedAt: now,
    },
    tenantId,
  );
}

function purchaseTotalForSupplier(purchases, tenantId, supplierId) {
  const id = String(supplierId || '');
  let total = 0;
  for (const row of scopeTenant(purchases, tenantId)) {
    if (!isDocClosed(row.status)) continue;
    if (String(row.supplierId || '') !== id) continue;
    total += Number(row.totalWithTax ?? row.subtotal) || 0;
  }
  return roundMoneyKwd(total);
}

function listSuppliersWithTotals(blob, tenantId) {
  const suppliers = scopeTenant(blob.suppliers || [], tenantId);
  return suppliers.map((row) => ({
    ...row,
    totalPurchases: purchaseTotalForSupplier(blob.purchases, tenantId, row.id),
  }));
}

module.exports = {
  normalizeSupplier,
  listSuppliersWithTotals,
  purchaseTotalForSupplier,
};