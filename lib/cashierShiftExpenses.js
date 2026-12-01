'use strict';

const { randomUUID } = require('crypto');
const { ensureRestaurantId } = require('./tenantStore');

const CASHIER_EXPENSE_STATUSES = ['pending', 'approved', 'rejected'];
const PAYMENT_SOURCE_CASH_DRAWER = 'cash_drawer';

const CASHIER_EXPENSE_CATEGORIES = [
  { id: 'delivery_external', labelAr: 'توصيل خارجي / درايفر' },
  { id: 'groceries', labelAr: 'مشتريات بقالة / تشغيل' },
  { id: 'petty_cash', labelAr: 'نثريات' },
  { id: 'maintenance_quick', labelAr: 'صيانة عاجلة' },
  { id: 'other', labelAr: 'أخرى' },
];

function parseAmount(raw) {
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) return null;
  return Number(n.toFixed(3));
}

function normalizeCategoryId(raw) {
  const value = String(raw || '').trim().toLowerCase();
  const hit = CASHIER_EXPENSE_CATEGORIES.find((c) => c.id === value);
  return hit ? hit.id : 'other';
}

function categoryLabelAr(categoryId) {
  return CASHIER_EXPENSE_CATEGORIES.find((c) => c.id === categoryId)?.labelAr || categoryId;
}

function normalizeCashierShiftExpense(raw = {}, restaurantId) {
  const createdAt = raw.createdAt || raw.created_at || new Date().toISOString();
  const status = String(raw.status || 'pending').toLowerCase();
  const normalizedStatus = CASHIER_EXPENSE_STATUSES.includes(status) ? status : 'pending';
  return ensureRestaurantId(
    {
      id: String(raw.id || `cse_${randomUUID()}`),
      branchId: String(raw.branchId || raw.branch_id || restaurantId || ''),
      shiftId: String(raw.shiftId || raw.shift_id || ''),
      cashierId: String(raw.cashierId || raw.cashier_id || ''),
      cashierName: String(raw.cashierName || raw.cashier_name || ''),
      categoryId: normalizeCategoryId(raw.categoryId || raw.category_id || raw.category),
      amount: parseAmount(raw.amount) ?? 0,
      note: String(raw.note || raw.notes || '').trim().slice(0, 500),
      receiptUrl: String(raw.receiptUrl || raw.receipt_url || '').trim() || null,
      paymentSource: PAYMENT_SOURCE_CASH_DRAWER,
      status: normalizedStatus,
      rejectionReason: String(raw.rejectionReason || raw.rejection_reason || '').trim() || null,
      reviewedBy: raw.reviewedBy || raw.reviewed_by || null,
      reviewedAt: raw.reviewedAt || raw.reviewed_at || null,
      ledgerExpenseId: raw.ledgerExpenseId || raw.ledger_expense_id || null,
      auditLogs: Array.isArray(raw.auditLogs)
        ? raw.auditLogs
        : Array.isArray(raw.audit_logs)
          ? raw.audit_logs
          : [],
      createdAt,
      updatedAt: raw.updatedAt || raw.updated_at || createdAt,
    },
    restaurantId || raw.restaurant_id || raw.restaurantId,
  );
}

function appendAuditLog(expense, entry) {
  const logs = Array.isArray(expense.auditLogs) ? [...expense.auditLogs] : [];
  logs.unshift({
    ...entry,
    timestamp: entry.timestamp || new Date().toISOString(),
  });
  return { ...expense, auditLogs: logs.slice(0, 50), updatedAt: new Date().toISOString() };
}

function expensesForShift(expenses, shiftId, restaurantId) {
  return (expenses || []).filter((row) => {
    if (String(row.shiftId || row.shift_id) !== String(shiftId)) return false;
    if (restaurantId != null && String(restaurantId).trim() !== '') {
      if (String(row.restaurantId || row.restaurant_id) !== String(restaurantId)) return false;
    }
    return true;
  });
}

function sumByStatus(expenses, shiftId, statuses, restaurantId) {
  const set = new Set(statuses);
  return expensesForShift(expenses, shiftId, restaurantId).reduce((sum, row) => {
    if (!set.has(String(row.status))) return sum;
    return sum + (Number(row.amount) || 0);
  }, 0);
}

module.exports = {
  CASHIER_EXPENSE_STATUSES,
  CASHIER_EXPENSE_CATEGORIES,
  PAYMENT_SOURCE_CASH_DRAWER,
  parseAmount,
  normalizeCategoryId,
  normalizeCashierShiftExpense,
  appendAuditLog,
  expensesForShift,
  sumByStatus,
  categoryLabelAr,
};