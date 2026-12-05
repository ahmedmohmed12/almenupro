'use strict';

const { roundMoneyKwd, newId } = require('./constants');
const { attachTenant, scopeTenant } = require('./inventoryRepository');
const { supplierFinancials, listSupplierPayments } = require('./supplierPaymentsService');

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

function listSuppliersWithTotals(blob, tenantId) {
  const suppliers = scopeTenant(blob.suppliers || [], tenantId);
  return suppliers.map((row) => {
    const financials = supplierFinancials(blob.purchases, tenantId, row.id);
    return {
      ...row,
      totalPurchases: financials.totalPurchases,
      totalPaid: financials.totalPaid,
      totalRemaining: financials.totalRemaining,
    };
  });
}

module.exports = {
  normalizeSupplier,
  listSuppliersWithTotals,
  listSupplierPayments,
};