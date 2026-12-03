'use strict';

const {
  findRestaurantBucket,
  buildStateResponse,
  upsertProduct,
  deleteProduct,
  upsertBranch,
  deleteBranch,
  createDispatch,
  settleBalances,
} = require('./centralKitchenStore');

function normalizeCentralKitchenPath(pathname) {
  const path = String(pathname || '');
  if (!path.startsWith('/api/central-kitchen')) return path;
  if (path.length > '/api/central-kitchen'.length && path.endsWith('/')) {
    return path.slice(0, -1);
  }
  return path;
}

async function handleCentralKitchenRoutes(req, res, url, deps) {
  const pathname = normalizeCentralKitchenPath(url.pathname);
  if (!pathname.startsWith('/api/central-kitchen')) {
    return false;
  }
  const method = String(req.method || 'GET').toUpperCase();

  const {
    readBody,
    sendJson,
    authError,
    requireAuth,
    assertRestaurantAccess,
    resolveScopedRestaurantId,
    readCentralKitchen,
    writeCentralKitchen,
    rejectCashier,
  } = deps;

  const auth = requireAuth(req, res);
  if (!auth) return true;
  if (
    rejectCashier?.(auth, res, 'لا يمكن إدارة المطبخ المركزي من محطة الكاشير')
  ) {
    return true;
  }

  const restaurantId = await resolveScopedRestaurantId(req, url, auth, {
    allowPublicDefault: true,
  });
  if (!restaurantId) {
    sendJson(res, 400, { error: 'restaurant_id مطلوب' });
    return true;
  }
  if (!assertRestaurantAccess(auth, restaurantId, authError, res)) {
    return true;
  }

  const loadBucket = async () => {
    const all = await readCentralKitchen();
    return findRestaurantBucket(Array.isArray(all) ? all : [], restaurantId);
  };

  const saveBucket = async (bucket) => {
    const all = await readCentralKitchen();
    const rows = Array.isArray(all) ? all : [];
    const rid = String(restaurantId);
    const index = rows.findIndex(
      (row) => String(row.restaurant_id || row.restaurantId) === rid,
    );
    if (index >= 0) rows[index] = bucket;
    else rows.push(bucket);
    await writeCentralKitchen(rows);
    return bucket;
  };

  try {
    if (pathname === '/api/central-kitchen' && method === 'GET') {
      const bucket = await loadBucket();
      sendJson(res, 200, buildStateResponse(bucket));
      return true;
    }

    if (pathname === '/api/central-kitchen/products' && method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const record = upsertProduct(bucket, body);
      await saveBucket(bucket);
      sendJson(res, body.id ? 200 : 201, { product: record, ...buildStateResponse(bucket) });
      return true;
    }

    const productMatch = pathname.match(/^\/api\/central-kitchen\/products\/([^/]+)$/);
    if (productMatch && method === 'DELETE') {
      const bucket = await loadBucket();
      deleteProduct(bucket, decodeURIComponent(productMatch[1]));
      await saveBucket(bucket);
      sendJson(res, 200, buildStateResponse(bucket));
      return true;
    }

    if (pathname === '/api/central-kitchen/branches' && method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const record = upsertBranch(bucket, body);
      await saveBucket(bucket);
      sendJson(res, body.id ? 200 : 201, { branch: record, ...buildStateResponse(bucket) });
      return true;
    }

    const branchMatch = pathname.match(/^\/api\/central-kitchen\/branches\/([^/]+)$/);
    if (branchMatch && method === 'DELETE') {
      const bucket = await loadBucket();
      deleteBranch(bucket, decodeURIComponent(branchMatch[1]));
      await saveBucket(bucket);
      sendJson(res, 200, buildStateResponse(bucket));
      return true;
    }

    if (pathname === '/api/central-kitchen/dispatches' && method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const dispatch = createDispatch(bucket, body);
      await saveBucket(bucket);
      sendJson(res, 201, { dispatch, ...buildStateResponse(bucket) });
      return true;
    }

    if (pathname === '/api/central-kitchen/settle' && method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const result = settleBalances(bucket, body);
      await saveBucket(bucket);
      sendJson(res, 200, { ...result, ...buildStateResponse(bucket) });
      return true;
    }
  } catch (error) {
    sendJson(res, error.code || 400, { error: error.message || 'طلب غير صالح' });
    return true;
  }

  sendJson(res, 404, { error: 'Not found' });
  return true;
}

module.exports = { handleCentralKitchenRoutes };