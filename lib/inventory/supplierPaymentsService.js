'use strict';

const { roundMoneyKwd, newId, isDocClosed } = require('./constants');
const { attachTenant, scopeTenant } = require('./inventoryRepository');

function dueOnPurchase(row) {
  if (!isDocClosed(row.status)) return 0;
  const total = Number(row.totalWithTax ?? row.subtotal) || 0;
  const paid = Number(row.amountPaid) || 0;
  const explicitDue = row.amountDue;
  if (explicitDue != null && explicitDue !== '') {
    return roundMoneyKwd(Math.max(0, Number(explicitDue) || 0));
  }
  return roundMoneyKwd(Math.max(0, total - paid));
}

function paidOnPurchase(row) {
  if (!isDocClosed(row.status)) return 0;
  const total = Number(row.totalWithTax ?? row.subtotal) || 0;
  if (row.amountPaid != null && row.amountPaid !== '') {
    return roundMoneyKwd(Number(row.amountPaid) || 0);
  }
  return roundMoneyKwd(total);
}

function syncPurchasePaymentFields(purchase) {
  const total = roundMoneyKwd(Number(purchase.totalWithTax ?? purchase.subtotal) || 0);
  let paid = roundMoneyKwd(Number(purchase.amountPaid) || 0);
  if (paid > total) paid = total;
  const due = roundMoneyKwd(Math.max(0, total - paid));
  purchase.amountPaid = paid;
  purchase.amountDue = due;
  if (due <= 0.0005) purchase.paymentStatus = 'PAID';
  else if (paid > 0.0005) purchase.paymentStatus = 'PARTIAL';
  else purchase.paymentStatus = 'CREDIT';
  return purchase;
}

function supplierFinancials(purchases, tenantId, supplierId) {
  const id = String(supplierId || '');
  let totalPurchases = 0;
  let totalPaid = 0;
  let totalRemaining = 0;
  for (const row of scopeTenant(purchases, tenantId)) {
    if (!isDocClosed(row.status)) continue;
    if (String(row.supplierId || '') !== id) continue;
    const total = Number(row.totalWithTax ?? row.subtotal) || 0;
    totalPurchases = roundMoneyKwd(totalPurchases + total);
    totalPaid = roundMoneyKwd(totalPaid + paidOnPurchase(row));
    totalRemaining = roundMoneyKwd(totalRemaining + dueOnPurchase(row));
  }
  return { totalPurchases, totalPaid, totalRemaining };
}

function purchasesWithDueForSupplier(purchases, tenantId, supplierId) {
  return scopeTenant(purchases, tenantId)
    .filter((row) => isDocClosed(row.status) && String(row.supplierId) === String(supplierId))
    .map((row) => ({ ...row, _due: dueOnPurchase(row) }))
    .filter((row) => row._due > 0.0005)
    .sort((a, b) => Date.parse(a.closedAt || a.createdAt || 0) - Date.parse(b.closedAt || b.createdAt || 0));
}

function applySupplierPayment(blob, tenantId, body) {
  const supplierId = String(body.supplierId || body.supplier_id || '').trim();
  const amountRaw = body.amount ?? body.paymentAmount ?? body.amountPaid;
  const amount = roundMoneyKwd(Number(amountRaw));
  const note = String(body.note || '').trim();
  const purchaseId = String(body.purchaseId || body.purchase_id || '').trim();
  const fullSettlement = body.fullSettlement === true || body.full === true;
  const now = new Date().toISOString();

  if (!supplierId) {
    const err = new Error('حدد المورد');
    err.code = 400;
    throw err;
  }

  const purchases = scopeTenant(blob.purchases, tenantId);
  const targets = purchasesWithDueForSupplier(blob.purchases, tenantId, supplierId);
  const totalDue = targets.reduce((s, row) => roundMoneyKwd(s + row._due), 0);

  if (fullSettlement) {
    if (totalDue <= 0.0005) {
      const err = new Error('لا يوجد رصيد مستحق على هذا المورد');
      err.code = 400;
      throw err;
    }
    return applySupplierPayment(blob, tenantId, {
      supplierId,
      amount: totalDue,
      note: note || 'تسوية كاملة',
    });
  }

  if (amount <= 0.0005) {
    const err = new Error('مبلغ الدفعة يجب أن يكون أكبر من صفر');
    err.code = 400;
    throw err;
  }

  let pool = amount;
  const paymentRecords = [];

  const payAgainst = purchaseId
    ? targets.filter((row) => String(row.id) === purchaseId)
    : targets;

  if (purchaseId && payAgainst.length === 0) {
    const err = new Error('الفاتورة غير موجودة أو مسددة بالكامل');
    err.code = 404;
    throw err;
  }
  if (!purchaseId && payAgainst.length === 0) {
    const err = new Error('لا يوجد رصيد مستحق على هذا المورد');
    err.code = 400;
    throw err;
  }

  if (!purchaseId && amount > totalDue + 0.0005) {
    const err = new Error('مبلغ الدفعة أكبر من إجمالي المتبقي');
    err.code = 400;
    throw err;
  }

  for (const target of payAgainst) {
    if (pool <= 0.0005) break;
    const idx = purchases.findIndex((p) => String(p.id) === String(target.id));
    if (idx < 0) continue;
    const purchase = { ...purchases[idx] };
    const dueBefore = dueOnPurchase(purchase);
    const applied = roundMoneyKwd(Math.min(dueBefore, pool));
    if (applied <= 0.0005) continue;
    pool = roundMoneyKwd(pool - applied);
    const paidBefore = paidOnPurchase(purchase);
    purchase.amountPaid = roundMoneyKwd(paidBefore + applied);
    syncPurchasePaymentFields(purchase);
    if (!Array.isArray(purchase.paymentLog)) purchase.paymentLog = [];
    purchase.paymentLog.push({
      id: newId('pay'),
      amount: applied,
      at: now,
      kind: 'partial',
      note,
    });
    purchases[idx] = purchase;
    paymentRecords.push(
      attachTenant(
        {
          id: newId('spay'),
          supplierId,
          purchaseId: purchase.id,
          amount: applied,
          previousDue: dueBefore,
          remainingDue: purchase.amountDue,
          note,
          kind: 'partial',
          createdAt: now,
        },
        tenantId,
      ),
    );
  }

  blob.purchases = [
    ...blob.purchases.filter((p) => String(p.tenantId || p.restaurantId) !== String(tenantId)),
    ...purchases,
  ];
  blob.supplierPayments = [...(blob.supplierPayments || []), ...paymentRecords];

  return {
    applied: roundMoneyKwd(amount - pool),
    payments: paymentRecords,
    supplier: supplierFinancials(blob.purchases, tenantId, supplierId),
  };
}

function listSupplierPayments(blob, tenantId, supplierId) {
  return scopeTenant(blob.supplierPayments || [], tenantId)
    .filter((row) => String(row.supplierId) === String(supplierId))
    .sort((a, b) => Date.parse(b.createdAt || 0) - Date.parse(a.createdAt || 0))
    .slice(0, 100);
}

function buildStockAlerts(blob, tenantId) {
  const items = scopeTenant(blob.items, tenantId).filter(
    (row) =>
      row.isActive !== false &&
      String(row.itemType || 'RAW').toUpperCase() === 'RAW',
  );
  const lowStock = [];
  const depleted = [];
  for (const row of items) {
    const current = Number(row.currentQty) || 0;
    const minLevel =
      Number(row.minStockAlert ?? row.minLevel ?? row.minStock ?? row.reorderLevel) || 0;
    const entry = {
      id: row.id,
      name: row.name,
      currentQty: current,
      minLevel,
      recipeUom: row.recipeUom || row.ingredientUom || '',
    };
    if (current <= 0.0005) {
      depleted.push(entry);
    } else if (minLevel > 0.0005 && current <= minLevel) {
      lowStock.push(entry);
    }
  }
  lowStock.sort((a, b) => a.currentQty - b.currentQty);
  depleted.sort((a, b) => a.name.localeCompare(b.name, 'ar'));
  return { lowStock, depleted, generatedAt: new Date().toISOString() };
}

module.exports = {
  dueOnPurchase,
  paidOnPurchase,
  syncPurchasePaymentFields,
  supplierFinancials,
  applySupplierPayment,
  listSupplierPayments,
  buildStockAlerts,
};