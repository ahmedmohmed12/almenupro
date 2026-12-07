'use strict';

const { randomUUID } = require('crypto');
const {
  getConfigForRestaurant,
  saveConfigForRestaurant,
  publicConfig,
  pickWeightedSegment,
  createSpinClaim,
  bindPhoneToClaim,
  findClaimById,
  activeClaimForPhone,
  normalizeConfig,
  normalizeSegment,
  REWARD_TYPES,
} = require('./spinWheelStore');

function parseJsonBody(raw) {
  if (!raw) return {};
  if (typeof raw === 'object') return raw;
  try {
    return JSON.parse(String(raw));
  } catch {
    return {};
  }
}

function sanitizeAdminConfig(config) {
  const c = config || {};
  return {
    ...c,
    segments: (c.segments || []).map((s, i) => ({
      ...normalizeSegment(s, i),
      probabilityWeight: normalizeSegment(s, i).probabilityWeight,
    })),
  };
}

async function handleSpinWheelRoutes(req, res, url, deps) {
  const path = String(url.pathname || '');
  if (!path.startsWith('/api/spin-wheel')) {
    return false;
  }

  const {
    readBody,
    sendJson,
    parseJson,
    authError,
    requireAuth,
    assertRestaurantAccess,
    resolveScopedRestaurantId,
    readSpinWheel,
    writeSpinWheel,
    readSpinClaims,
    writeSpinClaims,
    rejectCashier,
  } = deps;

  const method = String(req.method || 'GET').toUpperCase();

  // --- Public: wheel config ---
  if (path === '/api/spin-wheel/config' && method === 'GET') {
    const auth = deps.parseAuthHeader?.(req) || null;
    const restaurantId = await resolveScopedRestaurantId(req, url, auth, {
      allowPublicDefault: true,
    });
    if (!restaurantId) {
      sendJson(res, 404, { error: 'Restaurant not found' });
      return true;
    }
    const rows = await readSpinWheel();
    const config = getConfigForRestaurant(rows, restaurantId);
    sendJson(res, 200, publicConfig(config));
    return true;
  }

  // --- Public: spin ---
  if (path === '/api/spin-wheel/spin' && method === 'POST') {
    const body = parseJson ? parseJson(await readBody(req)) : parseJsonBody(await readBody(req));
    const auth = deps.parseAuthHeader?.(req) || null;
    const restaurantId =
      body.restaurantId ||
      body.restaurant_id ||
      (await resolveScopedRestaurantId(req, url, auth, { allowPublicDefault: true }));
    if (!restaurantId) {
      sendJson(res, 400, { error: 'restaurant_id مطلوب' });
      return true;
    }
    const rows = await readSpinWheel();
    const config = getConfigForRestaurant(rows, restaurantId);
    if (!config.isEnabled) {
      sendJson(res, 403, { error: 'عجلة الحظ غير مفعّلة', code: 'SPIN_DISABLED' });
      return true;
    }
    if (!config.segments?.length) {
      sendJson(res, 400, { error: 'لا توجد شرائح على العجلة', code: 'SPIN_NO_SEGMENTS' });
      return true;
    }
    const segment = pickWeightedSegment(config.segments);
    if (!segment) {
      sendJson(res, 400, { error: 'تعذر اختيار جائزة', code: 'SPIN_PICK_FAILED' });
      return true;
    }
    const sessionToken = String(body.sessionToken || body.session_token || randomUUID());
    const claim = createSpinClaim(config, segment, { sessionToken });
    const claims = await readSpinClaims();
    claims.push(claim);
    await writeSpinClaims(claims);

    sendJson(res, 200, {
      claimId: claim.id,
      sessionToken: claim.sessionToken,
      segmentId: claim.segmentId,
      segmentIndex: claim.segmentIndex,
      rotationDegrees: claim.rotationDegrees,
      rewardType: claim.rewardType,
      segmentTitle: claim.segmentTitle,
      rewardValue: claim.rewardValue,
      freeMenuItemId: claim.freeMenuItemId,
      expiresAt: claim.expiresAt,
    });
    return true;
  }

  // --- Public: bind phone ---
  if (path === '/api/spin-wheel/claim-phone' && method === 'POST') {
    const body = parseJson ? parseJson(await readBody(req)) : parseJsonBody(await readBody(req));
    const claimId = String(body.claimId || body.claim_id || '').trim();
    const phone = body.phone;
    if (!claimId) {
      sendJson(res, 400, { error: 'claimId مطلوب' });
      return true;
    }
  const claims = await readSpinClaims();
    const claim = findClaimById(claims, claimId);
    if (!claim) {
      sendJson(res, 404, { error: 'جائزة غير موجودة', code: 'SPIN_CLAIM_NOT_FOUND' });
      return true;
    }
    const restaurantId = String(claim.restaurant_id || claim.restaurantId);
    const rows = await readSpinWheel();
    const config = getConfigForRestaurant(rows, restaurantId);
    try {
      const updated = bindPhoneToClaim(claim, phone, claims, config);
      const idx = claims.findIndex((c) => String(c.id) === claimId);
      if (idx >= 0) claims[idx] = updated;
      else claims.push(updated);
      await writeSpinClaims(claims);
      sendJson(res, 200, {
        ok: true,
        claim: {
          id: updated.id,
          segmentTitle: updated.segmentTitle,
          rewardType: updated.rewardType,
          rewardValue: updated.rewardValue,
          freeMenuItemId: updated.freeMenuItemId,
          phone: updated.phone,
          expiresAt: updated.expiresAt,
          status: updated.status,
        },
      });
    } catch (error) {
      sendJson(res, error.status || 400, {
        error: error.message,
        code: error.code || 'SPIN_CLAIM_PHONE_FAILED',
      });
    }
    return true;
  }

  // --- Public: active claim for phone (restore menu session) ---
  if (path === '/api/spin-wheel/active' && method === 'GET') {
    const auth = deps.parseAuthHeader?.(req) || null;
    const restaurantId = await resolveScopedRestaurantId(req, url, auth, {
      allowPublicDefault: true,
    });
    const phone = url.searchParams.get('phone') || '';
    if (!restaurantId || !phone) {
      sendJson(res, 400, { error: 'restaurant and phone required' });
      return true;
    }
    const claims = await readSpinClaims();
    const active = activeClaimForPhone(claims, restaurantId, phone);
    if (!active) {
      sendJson(res, 200, { active: false });
      return true;
    }
    sendJson(res, 200, {
      active: true,
      claim: {
        id: active.id,
        segmentTitle: active.segmentTitle,
        rewardType: active.rewardType,
        rewardValue: active.rewardValue,
        freeMenuItemId: active.freeMenuItemId,
        expiresAt: active.expiresAt,
      },
    });
    return true;
  }

  // --- Admin ---
  const auth = requireAuth(req, res);
  if (!auth) return true;
  if (rejectCashier?.(auth, res, 'لا يمكن إدارة عجلة الحظ من محطة الكاشير')) {
    return true;
  }

  const restaurantId = await resolveScopedRestaurantId(req, url, auth, {
    allowPublicDefault: false,
  });
  if (!restaurantId) {
    sendJson(res, 400, { error: 'restaurant_id مطلوب' });
    return true;
  }
  if (!assertRestaurantAccess(auth, restaurantId, authError, res)) {
    return true;
  }

  if (path === '/api/spin-wheel/admin' && method === 'GET') {
    const rows = await readSpinWheel();
    const config = sanitizeAdminConfig(getConfigForRestaurant(rows, restaurantId));
    sendJson(res, 200, config);
    return true;
  }

  if (path === '/api/spin-wheel/admin' && method === 'PUT') {
    const body = parseJson ? parseJson(await readBody(req)) : parseJsonBody(await readBody(req));
    const rows = await readSpinWheel();
    const segmentsIn = Array.isArray(body.segments) ? body.segments : undefined;
    if (segmentsIn) {
      for (const seg of segmentsIn) {
        const rt = String(seg.rewardType || seg.reward_type || '');
        if (rt && !REWARD_TYPES.has(rt)) {
          sendJson(res, 400, { error: `نوع جائزة غير صالح: ${rt}` });
          return true;
        }
      }
    }
    const { list, config } = saveConfigForRestaurant(rows, restaurantId, {
      isEnabled: body.isEnabled ?? body.is_enabled,
      minOrderAmount: body.minOrderAmount ?? body.min_order_amount,
      rewardValidityHours: body.rewardValidityHours ?? body.reward_validity_hours,
      repeatPolicyHours: body.repeatPolicyHours ?? body.repeat_policy_hours,
      allowSkip: body.allowSkip ?? body.allow_skip,
      segments: segmentsIn,
    });
    await writeSpinWheel(list);
    sendJson(res, 200, sanitizeAdminConfig(config));
    return true;
  }

  sendJson(res, 404, { error: 'Not found' });
  return true;
}

module.exports = { handleSpinWheelRoutes };