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

async function handleCentralKitchenRoutes(req, res, url, deps) {
  if (!url.pathname.startsWith('/api/central-kitchen')) {
    return false;
  }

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
    allowPublicDefault: false,
  });
  if (!restaurantId || !assertRestaurantAccess(auth, restaurantId, authError, res)) {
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
    if (url.pathname === '/api/central-kitchen' && req.method === 'GET') {
      const bucket = await loadBucket();
      sendJson(res, 200, buildStateResponse(bucket));
      return true;
    }

    if (url.pathname === '/api/central-kitchen/products' && req.method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const record = upsertProduct(bucket, body);
      await saveBucket(bucket);
      sendJson(res, body.id ? 200 : 201, { product: record, ...buildStateResponse(bucket) });
      return true;
    }

    const productMatch = url.pathname.match(/^\/api\/central-kitchen\/products\/([^/]+)$/);
    if (productMatch && req.method === 'DELETE') {
      const bucket = await loadBucket();
      deleteProduct(bucket, decodeURIComponent(productMatch[1]));
      await saveBucket(bucket);
      sendJson(res, 200, buildStateResponse(bucket));
      return true;
    }

    if (url.pathname === '/api/central-kitchen/branches' && req.method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const record = upsertBranch(bucket, body);
      await saveBucket(bucket);
      sendJson(res, body.id ? 200 : 201, { branch: record, ...buildStateResponse(bucket) });
      return true;
    }

    const branchMatch = url.pathname.match(/^\/api\/central-kitchen\/branches\/([^/]+)$/);
    if (branchMatch && req.method === 'DELETE') {
      const bucket = await loadBucket();
      deleteBranch(bucket, decodeURIComponent(branchMatch[1]));
      await saveBucket(bucket);
      sendJson(res, 200, buildStateResponse(bucket));
      return true;
    }

    if (url.pathname === '/api/central-kitchen/dispatches' && req.method === 'POST') {
      const body = JSON.parse((await readBody(req)) || '{}');
      const bucket = await loadBucket();
      const dispatch = createDispatch(bucket, body);
      await saveBucket(bucket);
      sendJson(res, 201, { dispatch, ...buildStateResponse(bucket) });
      return true;
    }

    if (url.pathname === '/api/central-kitchen/settle' && req.method === 'POST') {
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