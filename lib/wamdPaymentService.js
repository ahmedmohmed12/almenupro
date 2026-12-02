'use strict';

const { paymentsOfOrder, orderTotalPrice } = require('./orderPayments');
const { resolveEmployeeIdForCashier } = require('./kitchenVoidLiabilities');
const {
  normalizeWamdPayment,
  appendAuditLog,
  parseAmount,
} = require('./wamdPayments');
const { clearShiftCloseLiabilityOnApprove } = require('./wamdShiftClose');

const WAMD_METHOD_PATTERN = /wamd|ومض/i;

function orderUsesWamdPayment(order) {
  const lines = paymentsOfOrder(order);
  if (lines.some((row) => row.method === 'wamd' && row.amount > 0)) return true;
  const method = String(order?.paymentMethod || order?.payment_method || '');
  return WAMD_METHOD_PATTERN.test(method);
}

function wamdAmountOfOrder(order) {
  const lines = paymentsOfOrder(order);
  const fromLines = lines
    .filter((row) => row.method === 'wamd')
    .reduce((sum, row) => sum + row.amount, 0);
  if (fromLines > 0) return parseAmount(fromLines);
  if (orderUsesWamdPayment(order)) {
    const total =
      typeof orderTotalPrice === 'function'
        ? orderTotalPrice(order)
        : Number(order?.totalPrice ?? order?.total_price ?? 0);
    return parseAmount(total);
  }
  return null;
}

function assertWamdPending(payment, actionAr) {
  if (String(payment.status) !== 'pending') {
    const error = new Error(
      `لا يمكن ${actionAr} — الحالة الحالية: ${payment.status}`,
    );
    error.code = 'WAMD_LOCKED';
    throw error;
  }
}

function stampOrderWamdFields(order, payment) {
  if (!payment) return order;
  return {
    ...order,
    wamdStatus: payment.status,
    wamd_status: payment.status,
    wamdPaymentId: payment.id,
    wamd_payment_id: payment.id,
  };
}

async function upsertWamdPaymentForOrder({
  order,
  restaurantId,
  readWamdPayments,
  writeWamdPayments,
}) {
  if (!orderUsesWamdPayment(order)) {
    return { payment: null, order };
  }
  const amount = wamdAmountOfOrder(order);
  if (amount == null) {
    throw Object.assign(new Error('مبلغ ومض غير صالح'), { code: 'INVALID_WAMD_AMOUNT' });
  }
  const all = await readWamdPayments();
  const existingId =
    order.wamdPaymentId ||
    order.wamd_payment_id ||
    null;
  let index = -1;
  if (existingId) {
    index = all.findIndex(
      (row) =>
        String(row.id) === String(existingId) &&
        String(row.restaurantId || row.restaurant_id) === String(restaurantId),
    );
  }
  if (index < 0) {
    index = all.findIndex(
      (row) =>
        String(row.orderId || row.order_id) === String(order.id) &&
        String(row.restaurantId || row.restaurant_id) === String(restaurantId),
    );
  }

  const now = new Date().toISOString();
  if (index >= 0) {
    const current = normalizeWamdPayment(all[index], restaurantId);
    if (current.status !== 'pending') {
      return { payment: current, order: stampOrderWamdFields(order, current) };
    }
    const next = normalizeWamdPayment(
      {
        ...current,
        amount,
        shiftId: order.shiftId || order.shift_id || current.shiftId,
        cashierId: order.cashierId || order.cashier_id || current.cashierId,
        cashierName: order.cashierName || order.cashier_name || current.cashierName,
        invoiceNumber:
          order.invoiceNumber || order.invoice_number || current.invoiceNumber,
        updatedAt: now,
      },
      restaurantId,
    );
    all[index] = next;
    await writeWamdPayments(all);
    return { payment: next, order: stampOrderWamdFields(order, next) };
  }

  const created = normalizeWamdPayment(
    {
      orderId: order.id,
      invoiceNumber: order.invoiceNumber || order.invoice_number,
      shiftId: order.shiftId || order.shift_id,
      cashierId: order.cashierId || order.cashier_id,
      cashierName: order.cashierName || order.cashier_name,
      amount,
      status: 'pending',
      createdAt: now,
    },
    restaurantId,
  );
  all.unshift(created);
  await writeWamdPayments(all);
  return { payment: created, order: stampOrderWamdFields(order, created) };
}

async function approveWamdPayment({
  paymentId,
  restaurantId,
  body,
  readWamdPayments,
  writeWamdPayments,
  readOrders,
  writeOrders,
  reviewerId,
  reviewerName,
}) {
  const all = await readWamdPayments();
  const index = all.findIndex(
    (row) =>
      String(row.id) === String(paymentId) &&
      String(row.restaurantId || row.restaurant_id) === String(restaurantId),
  );
  if (index < 0) {
    throw Object.assign(new Error('عملية ومض غير موجودة'), { code: 'NOT_FOUND' });
  }
  const current = normalizeWamdPayment(all[index], restaurantId);
  assertWamdPending(current, 'اعتماد هذه العملية');

  let next = clearShiftCloseLiabilityOnApprove({
    ...current,
    status: 'approved',
    reviewedBy: { id: reviewerId, name: reviewerName },
    reviewedAt: new Date().toISOString(),
  });
  next = appendAuditLog(next, {
    action: 'approved',
    reviewerId,
    reviewerName,
    note: body?.note || null,
  });
  all[index] = normalizeWamdPayment(next, restaurantId);
  await writeWamdPayments(all);

  const orders = await readOrders();
  const orderIndex = orders.findIndex(
    (row) => String(row.id) === String(current.orderId),
  );
  if (orderIndex >= 0) {
    orders[orderIndex] = stampOrderWamdFields(orders[orderIndex], all[index]);
    orders[orderIndex].updatedAt = new Date().toISOString();
    await writeOrders(orders);
  }

  return all[index];
}

async function rejectWamdPayment({
  paymentId,
  restaurantId,
  body,
  readWamdPayments,
  writeWamdPayments,
  readOrders,
  writeOrders,
  readStaffUsers,
  reviewerId,
  reviewerName,
}) {
  const reason = String(body.rejectionReason || body.reason || '').trim();
  if (!reason) {
    throw Object.assign(new Error('سبب الرفض مطلوب'), {
      code: 'REJECTION_REASON_REQUIRED',
    });
  }
  const all = await readWamdPayments();
  const index = all.findIndex(
    (row) =>
      String(row.id) === String(paymentId) &&
      String(row.restaurantId || row.restaurant_id) === String(restaurantId),
  );
  if (index < 0) {
    throw Object.assign(new Error('عملية ومض غير موجودة'), { code: 'NOT_FOUND' });
  }
  const current = normalizeWamdPayment(all[index], restaurantId);
  assertWamdPending(current, 'رفض هذه العملية');
  if (current.liabilityRecorded) {
    throw Object.assign(new Error('سجل المديونية موجود مسبقاً لهذه الفاتورة'), {
      code: 'LIABILITY_ALREADY_RECORDED',
    });
  }

  const staff = typeof readStaffUsers === 'function' ? await readStaffUsers() : [];
  const employeeId = resolveEmployeeIdForCashier(staff, current.cashierId);

  let next = {
    ...current,
    status: 'rejected',
    rejectionReason: reason,
    reviewedBy: { id: reviewerId, name: reviewerName },
    reviewedAt: new Date().toISOString(),
    liabilityRecorded: true,
    liabilitySource: 'manager_reject',
    liability_source: 'manager_reject',
    employeeId: employeeId || current.employeeId,
  };
  next = appendAuditLog(next, {
    action: 'rejected',
    reviewerId,
    reviewerName,
    rejectionReason: reason,
    liabilityAmount: current.amount,
  });
  all[index] = normalizeWamdPayment(next, restaurantId);
  await writeWamdPayments(all);

  const orders = await readOrders();
  const orderIndex = orders.findIndex(
    (row) => String(row.id) === String(current.orderId),
  );
  if (orderIndex >= 0) {
    orders[orderIndex] = stampOrderWamdFields(orders[orderIndex], all[index]);
    orders[orderIndex].updatedAt = new Date().toISOString();
    await writeOrders(orders);
  }

  return all[index];
}

module.exports = {
  orderUsesWamdPayment,
  wamdAmountOfOrder,
  stampOrderWamdFields,
  upsertWamdPaymentForOrder,
  approveWamdPayment,
  rejectWamdPayment,
};