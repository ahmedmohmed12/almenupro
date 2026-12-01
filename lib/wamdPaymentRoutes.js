'use strict';

const { isRestaurantAdmin, isSuperAdmin } = require('./adminAuth');
const { normalizeWamdPayment, applyWamdPayrollDeductions } = require('./wamdPayments');
const { approveWamdPayment, rejectWamdPayment } = require('./wamdPaymentService');

function managerCanReview(auth) {
  return isRestaurantAdmin(auth) || isSuperAdmin(auth);
}

async function handleWamdPaymentRoutes(req, res, url, deps) {
  const {
    readBody,
    sendJson,
    authError,
    requireAuth,
    assertRestaurantAccess,
    resolveScopedRestaurantId,
    filterByRestaurant,
    readWamdPayments,
    writeWamdPayments,
    readOrders,
    writeOrders,
    readStaffUsers,
  } = deps;

  const pathname = url.pathname;

  if (pathname === '/api/wamd-payments/pending-approvals' && req.method === 'GET') {
    const auth = requireAuth(req, res);
    if (!auth) return true;
    if (!managerCanReview(auth)) {
      sendJson(res, 403, {
        error: 'صلاحية مراجعة ومض للمدير فقط',
        code: 'MANAGER_REQUIRED',
      });
      return true;
    }
    const restaurantId = await resolveScopedRestaurantId(req, url, auth);
    if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
      return true;
    }
    const cashierId = url.searchParams.get('cashierId') || url.searchParams.get('cashier_id');
    const from = url.searchParams.get('from');
    const to = url.searchParams.get('to');
    let rows = filterByRestaurant(await readWamdPayments(), restaurantId).filter(
      (row) => String(row.status) === 'pending',
    );
    if (cashierId) {
      rows = rows.filter((row) => String(row.cashierId || row.cashier_id) === String(cashierId));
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
      payments: rows.map((row) => normalizeWamdPayment(row, restaurantId)),
    });
    return true;
  }

  const approveMatch = pathname.match(/^\/api\/wamd-payments\/([^/]+)\/approve$/);
  if (approveMatch && req.method === 'POST') {
    try {
      const auth = requireAuth(req, res);
      if (!auth) return true;
      if (!managerCanReview(auth)) {
        sendJson(res, 403, {
          error: 'صلاحية اعتماد ومض للمدير فقط',
          code: 'MANAGER_REQUIRED',
        });
        return true;
      }
      const restaurantId = await resolveScopedRestaurantId(req, url, auth);
      if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
        return true;
      }
      const body = JSON.parse((await readBody(req)) || '{}');
      const paymentId = decodeURIComponent(approveMatch[1]);
      const reviewerId = auth.staffId || auth.userId || auth.sub || null;
      const reviewerName = auth.staffName || auth.name || auth.email || 'مدير';
      const saved = await approveWamdPayment({
        paymentId,
        restaurantId,
        body,
        readWamdPayments,
        writeWamdPayments,
        readOrders,
        writeOrders,
        reviewerId,
        reviewerName,
      });
      sendJson(res, 200, { payment: saved });
    } catch (error) {
      const code = error.code || 'APPROVE_FAILED';
      const status =
        code === 'NOT_FOUND' ? 404 : code === 'WAMD_LOCKED' ? 409 : 400;
      sendJson(res, status, { error: error.message || 'فشل اعتماد ومض', code });
    }
    return true;
  }

  const rejectMatch = pathname.match(/^\/api\/wamd-payments\/([^/]+)\/reject$/);
  if (rejectMatch && req.method === 'POST') {
    try {
      const auth = requireAuth(req, res);
      if (!auth) return true;
      if (!managerCanReview(auth)) {
        sendJson(res, 403, {
          error: 'صلاحية رفض ومض للمدير فقط',
          code: 'MANAGER_REQUIRED',
        });
        return true;
      }
      const restaurantId = await resolveScopedRestaurantId(req, url, auth);
      if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
        return true;
      }
      const body = JSON.parse((await readBody(req)) || '{}');
      const paymentId = decodeURIComponent(rejectMatch[1]);
      const reviewerId = auth.staffId || auth.userId || auth.sub || null;
      const reviewerName = auth.staffName || auth.name || auth.email || 'مدير';
      const saved = await rejectWamdPayment({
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
      });
      sendJson(res, 200, { payment: saved });
    } catch (error) {
      const code = error.code || 'REJECT_FAILED';
      const status =
        code === 'NOT_FOUND'
          ? 404
          : code === 'WAMD_LOCKED' || code === 'LIABILITY_ALREADY_RECORDED'
            ? 409
            : 400;
      sendJson(res, status, { error: error.message || 'فشل رفض ومض', code });
    }
    return true;
  }

  if (pathname === '/api/wamd-payments/payroll-deduct' && req.method === 'POST') {
    try {
      const auth = requireAuth(req, res);
      if (!auth) return true;
      if (!managerCanReview(auth)) {
        sendJson(res, 403, { error: 'صلاحية HR للمدير فقط', code: 'MANAGER_REQUIRED' });
        return true;
      }
      const restaurantId = await resolveScopedRestaurantId(req, url, auth);
      if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
        return true;
      }
      const body = JSON.parse((await readBody(req)) || '{}');
      const month = Number(body.month);
      const year = Number(body.year);
      const paymentIds = Array.isArray(body.paymentIds)
        ? body.paymentIds
        : Array.isArray(body.payment_ids)
          ? body.payment_ids
          : [];
      const rows = filterByRestaurant(await readWamdPayments(), restaurantId);
      const { updated, rows: next } = applyWamdPayrollDeductions(rows, {
        month,
        year,
        paymentIds,
      });
      await writeWamdPayments(next);
      sendJson(res, 200, { updated });
    } catch (error) {
      sendJson(res, 400, { error: error.message || 'فشل تحديث خصم الرواتب', code: 'PAYROLL_MARK_FAILED' });
    }
    return true;
  }

  return false;
}

module.exports = { handleWamdPaymentRoutes };