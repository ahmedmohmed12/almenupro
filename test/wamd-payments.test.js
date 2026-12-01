'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { computeShiftSummary } = require('../lib/shiftSessions');
const { orderCountsTowardShiftRevenue } = require('../lib/orderPaymentStatus');
const {
  upsertWamdPaymentForOrder,
  approveWamdPayment,
  rejectWamdPayment,
} = require('../lib/wamdPaymentService');
const { validatePaymentsForTotal } = require('../lib/orderPayments');

function memoryStore(seed = []) {
  let rows = [...seed];
  return {
    async read() {
      return rows;
    },
    async write(next) {
      rows = [...next];
      return rows;
    },
    snapshot() {
      return rows;
    },
  };
}

const shift = { id: 'shift_wamd_1', openingFloat: 0 };

test('pending wamd order is excluded from shift revenue', () => {
  const order = {
    id: 'ord_p1',
    shiftId: shift.id,
    status: 'delivered',
    paymentStatus: 'paid',
    paymentMethod: 'ومض',
    payments: [{ method: 'wamd', amount: 12.5 }],
    totalPrice: 12.5,
    wamdStatus: 'pending',
    createdFromPos: true,
    orderType: 'pickup',
  };
  assert.equal(orderCountsTowardShiftRevenue(order), false);
  const summary = computeShiftSummary([order], shift);
  assert.equal(summary.grossSales, 0);
  assert.equal(summary.knetSales, 0);
});

test('approved wamd order counts like electronic sales', () => {
  const order = {
    id: 'ord_a1',
    shiftId: shift.id,
    status: 'delivered',
    paymentStatus: 'paid',
    paymentMethod: 'ومض',
    payments: [{ method: 'wamd', amount: 7 }],
    totalPrice: 7,
    wamdStatus: 'approved',
    createdFromPos: true,
    orderType: 'pickup',
  };
  assert.equal(orderCountsTowardShiftRevenue(order), true);
  const summary = computeShiftSummary([order], shift);
  assert.equal(summary.grossSales, 7);
  assert.equal(summary.knetSales, 7);
});

test('reject wamd records liability once and blocks duplicate reject', async () => {
  const wamdStore = memoryStore();
  const ordersStore = memoryStore([
    {
      id: 'ord_r1',
      restaurantId: 'rest_1',
      shiftId: shift.id,
      cashierId: 'cashier_1',
      paymentMethod: 'ومض',
      payments: [{ method: 'wamd', amount: 9 }],
      totalPrice: 9,
    },
  ]);

  const synced = await upsertWamdPaymentForOrder({
    order: ordersStore.snapshot()[0],
    restaurantId: 'rest_1',
    readWamdPayments: wamdStore.read,
    writeWamdPayments: wamdStore.write,
  });
  assert.equal(synced.payment.status, 'pending');
  await ordersStore.write([synced.order]);

  await rejectWamdPayment({
    paymentId: synced.payment.id,
    restaurantId: 'rest_1',
    body: { rejectionReason: 'لم يصل التحويل' },
    readWamdPayments: wamdStore.read,
    writeWamdPayments: wamdStore.write,
    readOrders: ordersStore.read,
    writeOrders: ordersStore.write,
    readStaffUsers: async () => [],
    reviewerId: 'mgr_1',
    reviewerName: 'مدير',
  });

  const row = wamdStore.snapshot()[0];
  assert.equal(row.status, 'rejected');
  assert.equal(row.liabilityRecorded, true);

  await assert.rejects(
    () =>
      rejectWamdPayment({
        paymentId: synced.payment.id,
        restaurantId: 'rest_1',
        body: { rejectionReason: 'تكرار' },
        readWamdPayments: wamdStore.read,
        writeWamdPayments: wamdStore.write,
        readOrders: ordersStore.read,
        writeOrders: ordersStore.write,
        readStaffUsers: async () => [],
        reviewerId: 'mgr_1',
        reviewerName: 'مدير',
      }),
    (error) => error.code === 'WAMD_LOCKED',
  );
});

test('approve wamd unlocks revenue path', async () => {
  const wamdStore = memoryStore();
  const ordersStore = memoryStore([
    {
      id: 'ord_ap1',
      restaurantId: 'rest_1',
      shiftId: shift.id,
      paymentMethod: 'ومض',
      payments: [{ method: 'wamd', amount: 5 }],
      totalPrice: 5,
      wamdStatus: 'pending',
    },
  ]);

  const synced = await upsertWamdPaymentForOrder({
    order: ordersStore.snapshot()[0],
    restaurantId: 'rest_1',
    readWamdPayments: wamdStore.read,
    writeWamdPayments: wamdStore.write,
  });
  await ordersStore.write([synced.order]);

  await approveWamdPayment({
    paymentId: synced.payment.id,
    restaurantId: 'rest_1',
    body: {},
    readWamdPayments: wamdStore.read,
    writeWamdPayments: wamdStore.write,
    readOrders: ordersStore.read,
    writeOrders: ordersStore.write,
    reviewerId: 'mgr_1',
    reviewerName: 'مدير',
  });

  const order = ordersStore.snapshot()[0];
  assert.equal(order.wamdStatus, 'approved');
  assert.equal(orderCountsTowardShiftRevenue(order), true);
});

test('wamd full invoice only — no split with cash', () => {
  const check = validatePaymentsForTotal(
    [
      { method: 'wamd', amount: 5 },
      { method: 'cash', amount: 5 },
    ],
    10,
  );
  assert.equal(check.ok, false);
  assert.equal(check.code, 'WAMD_SPLIT_NOT_ALLOWED');
});