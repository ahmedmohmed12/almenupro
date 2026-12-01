'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { computeShiftSummary } = require('../lib/shiftSessions');
const {
  createShiftExpense,
  patchShiftExpense,
  deleteShiftExpense,
  approveExpense,
  rejectExpense,
  drawerExpenseAdjustments,
} = require('../lib/cashierShiftExpenseService');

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

const shift = {
  id: 'shift_test_1',
  restaurantId: 'rest_1',
  status: 'open',
  openingFloat: 100,
  cashierId: 'cashier_1',
  cashierName: 'كاشير',
};

const orders = [];

test('pending drawer expense reduces expected cash', async () => {
  const cashierStore = memoryStore();
  await createShiftExpense({
    body: { amount: 5, categoryId: 'petty_cash', note: 'ماء' },
    shiftId: shift.id,
    restaurantId: 'rest_1',
    shift,
    readExpenses: cashierStore.read,
    writeExpenses: cashierStore.write,
    cashierId: 'cashier_1',
    cashierName: 'كاشير',
  });
  const adj = drawerExpenseAdjustments(cashierStore.snapshot(), shift.id, 'rest_1');
  const summary = computeShiftSummary(orders, shift, null, [], adj);
  assert.equal(summary.pendingDrawerExpenses, 5);
  assert.equal(summary.expectedCash, 95);
});

test('cashier can patch and delete while pending only', async () => {
  const cashierStore = memoryStore();
  const created = await createShiftExpense({
    body: { amount: 4, categoryId: 'other' },
    shiftId: shift.id,
    restaurantId: 'rest_1',
    shift,
    readExpenses: cashierStore.read,
    writeExpenses: cashierStore.write,
    cashierId: 'cashier_1',
    cashierName: 'كاشير',
  });
  await patchShiftExpense({
    expenseId: created.id,
    shiftId: shift.id,
    restaurantId: 'rest_1',
    body: { amount: 6 },
    readExpenses: cashierStore.read,
    writeExpenses: cashierStore.write,
    editorId: 'cashier_1',
  });
  let adj = drawerExpenseAdjustments(cashierStore.snapshot(), shift.id, 'rest_1');
  assert.equal(adj.pendingDrawerExpenses, 6);

  const ledger = memoryStore();
  const approved = await approveExpense({
    expenseId: created.id,
    restaurantId: 'rest_1',
    body: {},
    readCashierExpenses: cashierStore.read,
    writeCashierExpenses: cashierStore.write,
    readLedgerExpenses: ledger.read,
    writeLedgerExpenses: ledger.write,
    readShifts: async () => [shift],
    reviewerId: 'mgr',
    reviewerName: 'مدير',
  });
  assert.equal(approved.status, 'approved');
  assert.equal(ledger.snapshot().length, 1);
  assert.equal(ledger.snapshot()[0].paymentSource, 'cash_drawer');

  await assert.rejects(
    () =>
      patchShiftExpense({
        expenseId: created.id,
        shiftId: shift.id,
        restaurantId: 'rest_1',
        body: { amount: 1 },
        readExpenses: cashierStore.read,
        writeExpenses: cashierStore.write,
      }),
    (error) => error.code === 'EXPENSE_LOCKED',
  );

  await assert.rejects(
    () =>
      deleteShiftExpense({
        expenseId: created.id,
        shiftId: shift.id,
        restaurantId: 'rest_1',
        readExpenses: cashierStore.read,
        writeExpenses: cashierStore.write,
      }),
    (error) => error.code === 'EXPENSE_LOCKED',
  );
});

test('reject restores drawer deduction and records shortage', async () => {
  const cashierStore = memoryStore();
  const shiftStore = memoryStore([{ ...shift }]);
  const created = await createShiftExpense({
    body: { amount: 3.5, categoryId: 'groceries' },
    shiftId: shift.id,
    restaurantId: 'rest_1',
    shift,
    readExpenses: cashierStore.read,
    writeExpenses: cashierStore.write,
    cashierId: 'cashier_1',
    cashierName: 'كاشير',
  });
  const rejected = await rejectExpense({
    expenseId: created.id,
    restaurantId: 'rest_1',
    body: { rejectionReason: 'بدون إيصال' },
    readCashierExpenses: cashierStore.read,
    writeCashierExpenses: cashierStore.write,
    readShifts: shiftStore.read,
    writeShifts: shiftStore.write,
    reviewerId: 'mgr',
    reviewerName: 'مدير',
  });
  assert.equal(rejected.status, 'rejected');

  const adj = drawerExpenseAdjustments(cashierStore.snapshot(), shift.id, 'rest_1');
  const summary = computeShiftSummary(orders, shift, null, [], {
    ...adj,
    cashShortageFromRejectedExpenses: 3.5,
  });
  assert.equal(summary.rejectedDrawerExpenses, 3.5);
  assert.equal(summary.expectedCash, 100);
  assert.equal(shiftStore.snapshot()[0].summary.cashShortageFromRejectedExpenses, 3.5);
});