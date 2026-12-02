'use strict';

const { resolveEmployeeIdForCashier } = require('./kitchenVoidLiabilities');
const { normalizeWamdPayment, appendAuditLog } = require('./wamdPayments');

function pendingWamdForShift(wamdRows, shiftId) {
  const id = String(shiftId || '');
  return (wamdRows || []).filter(
    (row) =>
      String(row.shiftId || row.shift_id || '') === id &&
      String(row.status || '').toLowerCase() === 'pending',
  );
}

function summarizePendingWamdForShift(wamdRows, shiftId) {
  const pending = pendingWamdForShift(wamdRows, shiftId);
  const amount = pending.reduce(
    (sum, row) => sum + (Number(row.amount) || 0),
    0,
  );
  return {
    count: pending.length,
    amount: Number(amount.toFixed(3)),
    paymentIds: pending.map((row) => String(row.id)),
  };
}

function shiftCloseWamdLiabilityTotal(wamdRows, shiftId) {
  const id = String(shiftId || '');
  const amount = (wamdRows || [])
    .filter(
      (row) =>
        String(row.shiftId || row.shift_id || '') === id &&
        String(row.status || '').toLowerCase() === 'pending' &&
        (row.shiftCloseLiabilityRecorded === true ||
          row.shift_close_liability_recorded === true),
    )
    .reduce((sum, row) => sum + (Number(row.amount) || 0), 0);
  return Number(amount.toFixed(3));
}

function enforceWamdShiftCloseGuard({ shift, body, wamdRows }) {
  const summary = summarizePendingWamdForShift(wamdRows, shift.id);
  if (summary.count === 0) {
    return { ok: true, summary };
  }
  const ack =
    body.acknowledgeWamdLiability === true ||
    body.acknowledge_wamd_liability === true;
  if (!ack) {
    return {
      ok: false,
      status: 409,
      code: 'WAMD_PENDING_SHIFT_CLOSE',
      error:
        'لا يمكن إغلاق الوردية — توجد حوالات ومض معلّقة بانتظار اعتماد المدير. سجّل مديونية صريحة على الكاشير أو انتظر الاعتماد.',
      summary,
    };
  }
  return { ok: true, summary, recordLiabilities: true };
}

async function recordShiftCloseWamdLiabilities({
  wamdRows,
  shift,
  restaurantId,
  readStaffUsers,
  writeWamdPayments,
}) {
  const pending = pendingWamdForShift(wamdRows, shift.id);
  if (!pending.length) return { updated: 0, rows: wamdRows };
  const staff =
    typeof readStaffUsers === 'function' ? await readStaffUsers() : [];
  const cashierId = shift.cashierId || shift.cashier_id;
  const employeeId = resolveEmployeeIdForCashier(staff, cashierId);
  const now = new Date().toISOString();
  let updated = 0;
  const next = (wamdRows || []).map((raw) => {
    const row = normalizeWamdPayment(raw, restaurantId);
    if (
      String(row.shiftId) !== String(shift.id) ||
      row.status !== 'pending'
    ) {
      return raw;
    }
    const already =
      row.shiftCloseLiabilityRecorded === true ||
      row.shift_close_liability_recorded === true;
    if (already) return raw;
    updated += 1;
    const stamped = appendAuditLog(row, {
      action: 'shift_close_liability',
      amount: row.amount,
      cashierId,
      shiftId: shift.id,
    });
    return normalizeWamdPayment(
      {
        ...stamped,
        liabilityRecorded: true,
        liability_recorded: true,
        liabilitySource: 'shift_close',
        liability_source: 'shift_close',
        shiftCloseLiabilityRecorded: true,
        shift_close_liability_recorded: true,
        employeeId: employeeId || row.employeeId,
        updatedAt: now,
      },
      restaurantId,
    );
  });
  if (updated > 0 && typeof writeWamdPayments === 'function') {
    await writeWamdPayments(next);
  }
  return { updated, rows: next };
}

function clearShiftCloseLiabilityOnApprove(payment) {
  const src = String(
    payment.liabilitySource || payment.liability_source || '',
  ).toLowerCase();
  if (
    payment.shiftCloseLiabilityRecorded !== true &&
    payment.shift_close_liability_recorded !== true &&
    src !== 'shift_close'
  ) {
    return payment;
  }
  return {
    ...payment,
    liabilityRecorded: false,
    liability_recorded: false,
    liabilitySource: null,
    liability_source: null,
    shiftCloseLiabilityRecorded: false,
    shift_close_liability_recorded: false,
  };
}

module.exports = {
  summarizePendingWamdForShift,
  shiftCloseWamdLiabilityTotal,
  enforceWamdShiftCloseGuard,
  recordShiftCloseWamdLiabilities,
  clearShiftCloseLiabilityOnApprove,
  pendingWamdForShift,
};