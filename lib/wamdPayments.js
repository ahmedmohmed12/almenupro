'use strict';

const { randomUUID } = require('crypto');
const { ensureRestaurantId } = require('./tenantStore');

const WAMD_STATUSES = ['pending', 'approved', 'rejected'];

function parseAmount(raw) {
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) return null;
  return Number(n.toFixed(3));
}

function normalizeWamdPayment(raw = {}, restaurantId) {
  const createdAt = raw.createdAt || raw.created_at || new Date().toISOString();
  const status = String(raw.status || 'pending').toLowerCase();
  const normalizedStatus = WAMD_STATUSES.includes(status) ? status : 'pending';
  return ensureRestaurantId(
    {
      id: String(raw.id || `wamd_${randomUUID()}`),
      orderId: String(raw.orderId || raw.order_id || ''),
      invoiceNumber: String(raw.invoiceNumber || raw.invoice_number || '').trim() || null,
      shiftId: String(raw.shiftId || raw.shift_id || ''),
      cashierId: String(raw.cashierId || raw.cashier_id || ''),
      cashierName: String(raw.cashierName || raw.cashier_name || ''),
      amount: parseAmount(raw.amount) ?? 0,
      status: normalizedStatus,
      rejectionReason:
        String(raw.rejectionReason || raw.rejection_reason || '').trim() || null,
      reviewedBy: raw.reviewedBy || raw.reviewed_by || null,
      reviewedAt: raw.reviewedAt || raw.reviewed_at || null,
      employeeId: String(raw.employeeId || raw.employee_id || '').trim() || null,
      liabilityRecorded:
        raw.liabilityRecorded === true || raw.liability_recorded === true,
      liabilitySource:
        String(raw.liabilitySource || raw.liability_source || '').trim() || null,
      shiftCloseLiabilityRecorded:
        raw.shiftCloseLiabilityRecorded === true ||
        raw.shift_close_liability_recorded === true,
      payrollDeductedAt: raw.payrollDeductedAt || raw.payroll_deducted_at || null,
      payrollDeductedMonth:
        raw.payrollDeductedMonth == null && raw.payroll_deducted_month == null
          ? null
          : Number(raw.payrollDeductedMonth ?? raw.payroll_deducted_month ?? 0) || null,
      payrollDeductedYear:
        raw.payrollDeductedYear == null && raw.payroll_deducted_year == null
          ? null
          : Number(raw.payrollDeductedYear ?? raw.payroll_deducted_year ?? 0) || null,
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

function appendAuditLog(payment, entry) {
  const logs = Array.isArray(payment.auditLogs) ? [...payment.auditLogs] : [];
  logs.unshift({
    ...entry,
    timestamp: entry.timestamp || new Date().toISOString(),
  });
  return {
    ...payment,
    auditLogs: logs.slice(0, 50),
    updatedAt: new Date().toISOString(),
  };
}

function applyWamdPayrollDeductions(rows, { month, year, paymentIds = [] } = {}) {
  const ids = new Set((paymentIds || []).map((entry) => String(entry)));
  if (!ids.size) return { updated: 0, rows };
  const now = new Date().toISOString();
  let updated = 0;
  const next = (rows || []).map((raw) => {
    const row = normalizeWamdPayment(raw);
    if (!row || !ids.has(String(row.id))) return raw;
    if (row.status !== 'rejected' || !row.liabilityRecorded) return raw;
    if (row.payrollDeductedAt) return raw;
    updated += 1;
    return {
      ...raw,
      ...row,
      payrollDeductedAt: now,
      payroll_deducted_at: now,
      payrollDeductedMonth: Number(month) || null,
      payroll_deducted_month: Number(month) || null,
      payrollDeductedYear: Number(year) || null,
      payroll_deducted_year: Number(year) || null,
    };
  });
  return { updated, rows: next };
}

module.exports = {
  WAMD_STATUSES,
  parseAmount,
  normalizeWamdPayment,
  appendAuditLog,
  applyWamdPayrollDeductions,
};