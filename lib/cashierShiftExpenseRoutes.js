'use strict';

const { isCashier, isRestaurantAdmin, isSuperAdmin } = require('./adminAuth');
const { CASHIER_EXPENSE_CATEGORIES } = require('./cashierShiftExpenses');
const {
  createShiftExpense,
  patchShiftExpense,
  deleteShiftExpense,
  approveExpense,
  rejectExpense,
} = require('./cashierShiftExpenseService');
const { normalizeCashierShiftExpense } = require('./cashierShiftExpenses');

function matchShiftExpensePath(pathname) {
  const shifts =
    pathname.match(/^\/api\/(?:pos\/)?shifts\/([^/]+)\/expenses(?:\/([^/]+))?$/);
  if (shifts) {
    return {
      shiftId: decodeURIComponent(shifts[1]),
      expenseId: shifts[2] ? decodeURIComponent(shifts[2]) : null,
    };
  }
  return null;
}

function managerCanReview(auth) {
  return isRestaurantAdmin(auth) || isSuperAdmin(auth);
}

async function handleCashierShiftExpenseRoutes(req, res, url, deps) {
  const {
    readBody,
    sendJson,
    authError,
    requireAuth,
    assertRestaurantAccess,
    resolveScopedRestaurantId,
    filterByRestaurant,
    readCashierShiftExpenses,
    writeCashierShiftExpenses,
    readShiftSessions,
    writeShiftSessions,
    readLedgerExpenses,
    writeLedgerExpenses,
  } = deps;

  const pathname = url.pathname;

  if (pathname === '/api/expenses/pending-approvals' && req.method === 'GET') {
    const auth = requireAuth(req, res);
    if (!auth) return true;
    if (!managerCanReview(auth)) {
      sendJson(res, 403, {
        error: 'صلاحية اعتماد المصروفات للمدير فقط',
        code: 'MANAGER_REQUIRED',
      });
      return true;
    }
    const restaurantId = await resolveScopedRestaurantId(req, url, auth);
    if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
      return true;
    }
    const branchId = url.searchParams.get('branchId') || url.searchParams.get('branch_id');
    const cashierId = url.searchParams.get('cashierId') || url.searchParams.get('cashier_id');
    const from = url.searchParams.get('from');
    const to = url.searchParams.get('to');
  const shiftId = url.searchParams.get('shiftId') || url.searchParams.get('shift_id');

    let rows = filterByRestaurant(await readCashierShiftExpenses(), restaurantId).filter(
      (row) => String(row.status) === 'pending',
    );
    if (branchId) {
      rows = rows.filter((row) => String(row.branchId || row.branch_id) === String(branchId));
    }
    if (cashierId) {
      rows = rows.filter((row) => String(row.cashierId || row.cashier_id) === String(cashierId));
    }
    if (shiftId) {
      rows = rows.filter((row) => String(row.shiftId || row.shift_id) === String(shiftId));
    }
    if (from) {
      const fromMs = Date.parse(from);
      rows = rows.filter((row) => Date.parse(row.createdAt || 0) >= fromMs);
    }
    if (to) {
      const toMs = Date.parse(to);
      rows = rows.filter((row) => Date.parse(row.createdAt || 0) <= toMs);
    }
    rows.sort((a, b) => Date.parse(b.createdAt || 0) - Date.parse(a.createdAt || 0));
    sendJson(res, 200, {
      expenses: rows.map((row) => normalizeCashierShiftExpense(row, restaurantId)),
      categories: CASHIER_EXPENSE_CATEGORIES,
    });
    return true;
  }

  const approveMatch = pathname.match(/^\/api\/expenses\/([^/]+)\/approve$/);
  if (approveMatch && req.method === 'POST') {
    try {
      const auth = requireAuth(req, res);
      if (!auth) return true;
      if (!managerCanReview(auth)) {
        sendJson(res, 403, {
          error: 'صلاحية اعتماد المصروفات للمدير فقط',
          code: 'MANAGER_REQUIRED',
        });
        return true;
      }
      const restaurantId = await resolveScopedRestaurantId(req, url, auth);
      if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
        return true;
      }
      const body = JSON.parse((await readBody(req)) || '{}');
      const expenseId = decodeURIComponent(approveMatch[1]);
      const reviewerId = auth.staffId || auth.userId || auth.sub || null;
      const reviewerName = auth.staffName || auth.name || auth.email || 'مدير';
      const saved = await approveExpense({
        expenseId,
        restaurantId,
        body,
        readCashierExpenses: readCashierShiftExpenses,
        writeCashierExpenses: writeCashierShiftExpenses,
        readLedgerExpenses,
        writeLedgerExpenses,
        readShifts: readShiftSessions,
        reviewerId,
        reviewerName,
      });
      sendJson(res, 200, { expense: saved });
    } catch (error) {
      const code = error.code || 'APPROVE_FAILED';
      const status = code === 'NOT_FOUND' ? 404 : code === 'EXPENSE_LOCKED' ? 409 : 400;
      sendJson(res, status, { error: error.message || 'فشل الاعتماد', code });
    }
    return true;
  }

  const rejectMatch = pathname.match(/^\/api\/expenses\/([^/]+)\/reject$/);
  if (rejectMatch && req.method === 'POST') {
    try {
      const auth = requireAuth(req, res);
      if (!auth) return true;
      if (!managerCanReview(auth)) {
        sendJson(res, 403, {
          error: 'صلاحية رفض المصروفات للمدير فقط',
          code: 'MANAGER_REQUIRED',
        });
        return true;
      }
      const restaurantId = await resolveScopedRestaurantId(req, url, auth);
      if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
        return true;
      }
      const body = JSON.parse((await readBody(req)) || '{}');
      const expenseId = decodeURIComponent(rejectMatch[1]);
      const reviewerId = auth.staffId || auth.userId || auth.sub || null;
      const reviewerName = auth.staffName || auth.name || auth.email || 'مدير';
      const saved = await rejectExpense({
        expenseId,
        restaurantId,
        body,
        readCashierExpenses: readCashierShiftExpenses,
        writeCashierExpenses: writeCashierShiftExpenses,
        readShifts: readShiftSessions,
        writeShifts: writeShiftSessions,
        reviewerId,
        reviewerName,
      });
      sendJson(res, 200, { expense: saved });
    } catch (error) {
      const code = error.code || 'REJECT_FAILED';
      const status = code === 'NOT_FOUND' ? 404 : code === 'EXPENSE_LOCKED' ? 409 : 400;
      sendJson(res, status, { error: error.message || 'فشل الرفض', code });
    }
    return true;
  }

  const shiftPath = matchShiftExpensePath(pathname);
  if (!shiftPath) return false;

  const auth = requireAuth(req, res);
  if (!auth) return true;

  const restaurantId = await resolveScopedRestaurantId(req, url, auth);
  if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
    return true;
  }

  const { shiftId, expenseId } = shiftPath;
  const shifts = filterByRestaurant(await readShiftSessions(), restaurantId);
  const shift = shifts.find((row) => String(row.id) === String(shiftId));
  if (!shift) {
    sendJson(res, 404, { error: 'الوردية غير موجودة', code: 'SHIFT_NOT_FOUND' });
    return true;
  }

  const authStaffId = String(auth.staffId || auth.userId || '').trim();
  if (
    isCashier(auth) &&
    !managerCanReview(auth) &&
    authStaffId &&
    String(shift.cashierId || shift.cashier_id) !== authStaffId
  ) {
    sendJson(res, 403, {
      error: 'لا يمكنك إدارة مصروفات وردية كاشير آخر',
      code: 'SHIFT_FORBIDDEN',
    });
    return true;
  }

  if (!expenseId && req.method === 'GET') {
    const all = filterByRestaurant(await readCashierShiftExpenses(), restaurantId);
    const expenses = all
      .filter((row) => String(row.shiftId || row.shift_id) === String(shiftId))
      .map((row) => normalizeCashierShiftExpense(row, restaurantId));
    sendJson(res, 200, {
      expenses,
      categories: CASHIER_EXPENSE_CATEGORIES,
      shiftId,
    });
    return true;
  }

  if (!expenseId && req.method === 'POST') {
    try {
      const body = JSON.parse((await readBody(req)) || '{}');
      const cashierId = authStaffId || shift.cashierId;
      const cashierName =
        auth.staffName || auth.name || body.cashierName || shift.cashierName || '';
      const saved = await createShiftExpense({
        body,
        shiftId,
        restaurantId,
        shift,
        readExpenses: readCashierShiftExpenses,
        writeExpenses: writeCashierShiftExpenses,
        cashierId,
        cashierName,
      });
      sendJson(res, 201, { expense: saved });
    } catch (error) {
      const code = error.code || 'CREATE_FAILED';
      const status =
        code === 'SHIFT_CLOSED' ? 409 : code === 'INVALID_AMOUNT' ? 400 : 400;
      sendJson(res, status, { error: error.message || 'تعذّر إضافة المصروف', code });
    }
    return true;
  }

  if (expenseId && req.method === 'PATCH') {
    try {
      const body = JSON.parse((await readBody(req)) || '{}');
      const saved = await patchShiftExpense({
        expenseId,
        shiftId,
        restaurantId,
        body,
        readExpenses: readCashierShiftExpenses,
        writeExpenses: writeCashierShiftExpenses,
        editorId: authStaffId || null,
        editorName: auth.staffName || auth.name || null,
      });
      sendJson(res, 200, { expense: saved });
    } catch (error) {
      const code = error.code || 'PATCH_FAILED';
      const status =
        code === 'NOT_FOUND' ? 404 : code === 'EXPENSE_LOCKED' ? 409 : 400;
      sendJson(res, status, { error: error.message || 'تعذّر تعديل المصروف', code });
    }
    return true;
  }

  if (expenseId && req.method === 'DELETE') {
    try {
      const result = await deleteShiftExpense({
        expenseId,
        shiftId,
        restaurantId,
        readExpenses: readCashierShiftExpenses,
        writeExpenses: writeCashierShiftExpenses,
        editorId: authStaffId || null,
        editorName: auth.staffName || auth.name || null,
      });
      sendJson(res, 200, { ok: true, ...result });
    } catch (error) {
      const code = error.code || 'DELETE_FAILED';
      const status =
        code === 'NOT_FOUND' ? 404 : code === 'EXPENSE_LOCKED' ? 409 : 400;
      sendJson(res, status, { error: error.message || 'تعذّر حذف المصروف', code });
    }
    return true;
  }

  return false;
}

module.exports = { handleCashierShiftExpenseRoutes };