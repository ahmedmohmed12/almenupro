'use strict';

const { createExpenseRecord } = require('./expenseStore');
const {
  normalizeCashierShiftExpense,
  parseAmount,
  normalizeCategoryId,
  appendAuditLog,
  sumByStatus,
  categoryLabelAr,
  PAYMENT_SOURCE_CASH_DRAWER,
} = require('./cashierShiftExpenses');

function assertPending(expense, actionAr) {
  if (String(expense.status) !== 'pending') {
    const error = new Error(
      `لا يمكن ${actionAr} بعد اعتماد المدير أو رفضه — الحالة الحالية: ${expense.status}`,
    );
    error.code = 'EXPENSE_LOCKED';
    throw error;
  }
}

function buildLedgerTitle(expense, shift) {
  const shiftRef = shift?.id ? `وردية #${String(shift.id).slice(-6)}` : 'وردية';
  return `${categoryLabelAr(expense.categoryId)} — درج كاشير (${shiftRef})`;
}

async function postApprovedToLedger(expense, restaurantId, shift, writeExpenses, readExpenses) {
  const expenses = await readExpenses();
  const record = createExpenseRecord(
    {
      title: buildLedgerTitle(expense, shift),
      category: 'other',
      amount: expense.amount,
      date: new Date().toISOString().slice(0, 10),
      notes: [
        expense.note,
        `مصدر: ${PAYMENT_SOURCE_CASH_DRAWER}`,
        `كاشير: ${expense.cashierName || expense.cashierId}`,
        `وردية: ${expense.shiftId}`,
      ]
        .filter(Boolean)
        .join(' | '),
      paymentSource: PAYMENT_SOURCE_CASH_DRAWER,
      shiftId: expense.shiftId,
      cashierId: expense.cashierId,
      cashierExpenseId: expense.id,
      approvalStatus: 'approved',
    },
    restaurantId,
  );
  expenses.unshift(record);
  await writeExpenses(expenses);
  return record.id;
}

async function createShiftExpense({
  body,
  shiftId,
  restaurantId,
  shift,
  readExpenses,
  writeExpenses,
  cashierId,
  cashierName,
}) {
  const amount = parseAmount(body.amount);
  if (amount == null) {
    throw Object.assign(new Error('المبلغ يجب أن يكون رقماً موجباً'), { code: 'INVALID_AMOUNT' });
  }
  if (String(shift.status).toLowerCase() !== 'open') {
    throw Object.assign(new Error('لا يمكن إضافة مصروف على وردية مغلقة'), { code: 'SHIFT_CLOSED' });
  }
  const expense = normalizeCashierShiftExpense(
    {
      ...body,
      shiftId,
      branchId: restaurantId,
      cashierId: cashierId || body.cashierId || shift.cashierId,
      cashierName: cashierName || body.cashierName || shift.cashierName,
      categoryId: normalizeCategoryId(body.categoryId || body.category_id),
      amount,
      status: 'pending',
    },
    restaurantId,
  );
  const all = await readExpenses();
  all.unshift(expense);
  await writeExpenses(all);
  return expense;
}

async function patchShiftExpense({
  expenseId,
  shiftId,
  restaurantId,
  body,
  readExpenses,
  writeExpenses,
  editorId,
  editorName,
}) {
  const all = await readExpenses();
  const index = all.findIndex(
    (row) =>
      String(row.id) === String(expenseId) &&
      String(row.shiftId || row.shift_id) === String(shiftId) &&
      String(row.restaurantId || row.restaurant_id) === String(restaurantId),
  );
  if (index < 0) {
    throw Object.assign(new Error('المصروف غير موجود'), { code: 'NOT_FOUND' });
  }
  const current = normalizeCashierShiftExpense(all[index], restaurantId);
  assertPending(current, 'تعديل هذا المصروف');

  const previous = { amount: current.amount, categoryId: current.categoryId, note: current.note };
  const amount = body.amount != null ? parseAmount(body.amount) : current.amount;
  if (amount == null) {
    throw Object.assign(new Error('المبلغ غير صالح'), { code: 'INVALID_AMOUNT' });
  }
  let next = {
    ...current,
    amount,
    categoryId:
      body.categoryId != null || body.category_id != null
        ? normalizeCategoryId(body.categoryId || body.category_id)
        : current.categoryId,
    note: body.note != null || body.notes != null ? String(body.note || body.notes || '').trim() : current.note,
    receiptUrl:
      body.receiptUrl != null || body.receipt_url != null
        ? String(body.receiptUrl || body.receipt_url || '').trim() || null
        : current.receiptUrl,
  };
  next = appendAuditLog(next, {
    action: 'edited_by_cashier',
    editedByCashier: true,
    editorId: editorId || null,
    editorName: editorName || null,
    previousValues: previous,
  });
  all[index] = normalizeCashierShiftExpense(next, restaurantId);
  await writeExpenses(all);
  return all[index];
}

async function deleteShiftExpense({
  expenseId,
  shiftId,
  restaurantId,
  readExpenses,
  writeExpenses,
  editorId,
  editorName,
}) {
  const all = await readExpenses();
  const index = all.findIndex(
    (row) =>
      String(row.id) === String(expenseId) &&
      String(row.shiftId || row.shift_id) === String(shiftId) &&
      String(row.restaurantId || row.restaurant_id) === String(restaurantId),
  );
  if (index < 0) {
    throw Object.assign(new Error('المصروف غير موجود'), { code: 'NOT_FOUND' });
  }
  const current = normalizeCashierShiftExpense(all[index], restaurantId);
  assertPending(current, 'حذف هذا المصروف');
  all.splice(index, 1);
  await writeExpenses(all);
  return { deleted: true, amount: current.amount, editorId, editorName };
}

async function approveExpense({
  expenseId,
  restaurantId,
  body,
  readCashierExpenses,
  writeCashierExpenses,
  readLedgerExpenses,
  writeLedgerExpenses,
  readShifts,
  reviewerId,
  reviewerName,
}) {
  const all = await readCashierExpenses();
  const index = all.findIndex(
    (row) =>
      String(row.id) === String(expenseId) &&
      String(row.restaurantId || row.restaurant_id) === String(restaurantId),
  );
  if (index < 0) {
    throw Object.assign(new Error('المصروف غير موجود'), { code: 'NOT_FOUND' });
  }
  const current = normalizeCashierShiftExpense(all[index], restaurantId);
  if (current.status !== 'pending') {
    throw Object.assign(new Error('تمت معالجة هذا المصروف مسبقاً'), { code: 'EXPENSE_LOCKED' });
  }
  const shifts = await readShifts();
  const shift = shifts.find((s) => String(s.id) === String(current.shiftId));

  let next = {
    ...current,
    status: 'approved',
    reviewedBy: { id: reviewerId, name: reviewerName },
    reviewedAt: new Date().toISOString(),
    categoryId:
      body.categoryId != null ? normalizeCategoryId(body.categoryId) : current.categoryId,
    note: body.note != null ? String(body.note).trim() : current.note,
  };
  const ledgerId = await postApprovedToLedger(
    next,
    restaurantId,
    shift,
    writeLedgerExpenses,
    readLedgerExpenses,
  );
  next.ledgerExpenseId = ledgerId;
  next = appendAuditLog(next, { action: 'approved', reviewerId, reviewerName });
  all[index] = normalizeCashierShiftExpense(next, restaurantId);
  await writeCashierExpenses(all);
  return all[index];
}

async function rejectExpense({
  expenseId,
  restaurantId,
  body,
  readCashierExpenses,
  writeCashierExpenses,
  readShifts,
  writeShifts,
  reviewerId,
  reviewerName,
}) {
  const reason = String(body.rejectionReason || body.reason || '').trim();
  if (!reason) {
    throw Object.assign(new Error('سبب الرفض مطلوب'), { code: 'REJECTION_REASON_REQUIRED' });
  }
  const all = await readCashierExpenses();
  const index = all.findIndex(
    (row) =>
      String(row.id) === String(expenseId) &&
      String(row.restaurantId || row.restaurant_id) === String(restaurantId),
  );
  if (index < 0) {
    throw Object.assign(new Error('المصروف غير موجود'), { code: 'NOT_FOUND' });
  }
  const current = normalizeCashierShiftExpense(all[index], restaurantId);
  if (current.status !== 'pending') {
    throw Object.assign(new Error('تمت معالجة هذا المصروف مسبقاً'), { code: 'EXPENSE_LOCKED' });
  }
  let next = {
    ...current,
    status: 'rejected',
    rejectionReason: reason,
    reviewedBy: { id: reviewerId, name: reviewerName },
    reviewedAt: new Date().toISOString(),
  };
  next = appendAuditLog(next, { action: 'rejected', reviewerId, reviewerName, reason });
  all[index] = normalizeCashierShiftExpense(next, restaurantId);
  await writeCashierExpenses(all);

  const shifts = await readShifts();
  const shiftIndex = shifts.findIndex((s) => String(s.id) === String(current.shiftId));
  if (shiftIndex >= 0) {
    const shift = shifts[shiftIndex];
    const summary = { ...(shift.summary || {}) };
    const rejectedTotal =
      (Number(summary.cashShortageFromRejectedExpenses ?? summary.cash_shortage_from_rejected) || 0) +
      current.amount;
    summary.cashShortageFromRejectedExpenses = Number(rejectedTotal.toFixed(3));
    summary.cash_shortage_from_rejected = summary.cashShortageFromRejectedExpenses;
    shifts[shiftIndex] = {
      ...shift,
      summary,
      updatedAt: new Date().toISOString(),
    };
    await writeShifts(shifts);
  }
  return all[index];
}

function drawerExpenseAdjustments(cashierExpenses, shiftId, restaurantId) {
  const pending = sumByStatus(cashierExpenses, shiftId, ['pending'], restaurantId);
  const approved = sumByStatus(cashierExpenses, shiftId, ['approved'], restaurantId);
  const rejected = sumByStatus(cashierExpenses, shiftId, ['rejected'], restaurantId);
  return {
    pendingDrawerExpenses: Number(pending.toFixed(3)),
    approvedDrawerExpenses: Number(approved.toFixed(3)),
    rejectedDrawerExpenses: Number(rejected.toFixed(3)),
    drawerDeduction: Number((pending + approved).toFixed(3)),
  };
}

module.exports = {
  createShiftExpense,
  patchShiftExpense,
  deleteShiftExpense,
  approveExpense,
  rejectExpense,
  drawerExpenseAdjustments,
  buildLedgerTitle,
};