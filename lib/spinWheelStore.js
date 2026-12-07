'use strict';

const { randomUUID } = require('crypto');
const { normalizePhoneDigits } = require('./customersStore');

const REWARD_TYPES = new Set([
  'discount_percentage',
  'discount_fixed',
  'free_item',
  'no_reward',
]);

function money3(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Number(n.toFixed(3));
}

function normalizeSegment(row, index = 0) {
  const rewardType = String(row.rewardType || row.reward_type || 'no_reward').trim();
  return {
    id: String(row.id || `seg_${index}_${randomUUID().slice(0, 8)}`),
    title: String(row.title || row.label || 'شريحة').trim(),
    color: String(row.color || '#6B1124').trim(),
    textColor: String(row.textColor || row.text_color || '#FFFFFF').trim(),
    rewardType: REWARD_TYPES.has(rewardType) ? rewardType : 'no_reward',
    rewardValue: money3(row.rewardValue ?? row.reward_value ?? 0),
    freeMenuItemId:
      row.freeMenuItemId != null
        ? String(row.freeMenuItemId)
        : row.free_menu_item_id != null
          ? String(row.free_menu_item_id)
          : null,
    probabilityWeight: Math.max(0, Number(row.probabilityWeight ?? row.probability_weight ?? 1) || 0),
    sortOrder: Number(row.sortOrder ?? row.sort_order ?? index) || index,
  };
}

function normalizeConfig(row, restaurantId) {
  const segmentsIn = Array.isArray(row.segments) ? row.segments : [];
  const segments = segmentsIn
    .map((s, i) => normalizeSegment(s, i))
    .sort((a, b) => a.sortOrder - b.sortOrder);
  return {
    restaurant_id: String(restaurantId || row.restaurant_id || row.restaurantId || 'default'),
    restaurantId: String(restaurantId || row.restaurant_id || row.restaurantId || 'default'),
    isEnabled: row.isEnabled === true || row.is_enabled === true,
    minOrderAmount: money3(row.minOrderAmount ?? row.min_order_amount ?? 0),
    rewardValidityHours: Math.max(
      1,
      Number(row.rewardValidityHours ?? row.reward_validity_hours ?? 24) || 24,
    ),
    repeatPolicyHours: Math.max(
      0,
      Number(row.repeatPolicyHours ?? row.repeat_policy_hours ?? 168) || 0,
    ),
    allowSkip: row.allowSkip !== false && row.allow_skip !== false,
    segments,
    updatedAt: row.updatedAt || new Date().toISOString(),
  };
}

function filterRestaurant(rows, restaurantId) {
  const rid = String(restaurantId || 'default');
  return (Array.isArray(rows) ? rows : []).filter(
    (r) => String(r.restaurant_id || r.restaurantId) === rid,
  );
}

function getConfigForRestaurant(rows, restaurantId) {
  const match = filterRestaurant(rows, restaurantId)[0];
  if (!match) {
    return normalizeConfig({ isEnabled: false, segments: [] }, restaurantId);
  }
  return normalizeConfig(match, restaurantId);
}

function saveConfigForRestaurant(rows, restaurantId, patch) {
  const list = Array.isArray(rows) ? [...rows] : [];
  const rid = String(restaurantId);
  const idx = list.findIndex((r) => String(r.restaurant_id || r.restaurantId) === rid);
  const next = normalizeConfig(
  { ...(idx >= 0 ? list[idx] : {}), ...patch, segments: patch.segments ?? (idx >= 0 ? list[idx].segments : []) },
    rid,
  );
  next.updatedAt = new Date().toISOString();
  if (idx >= 0) list[idx] = next;
  else list.push(next);
  return { list, config: next };
}

function publicConfig(config) {
  const segments = (config.segments || []).map((s, index) => ({
    id: s.id,
    title: s.title,
    color: s.color,
    textColor: s.textColor,
    sortOrder: s.sortOrder,
    segmentIndex: index,
  }));
  return {
    isEnabled: config.isEnabled,
    minOrderAmount: config.minOrderAmount,
    rewardValidityHours: config.rewardValidityHours,
    allowSkip: config.allowSkip,
    segments,
  };
}

function pickWeightedSegment(segments) {
  const pool = (segments || []).filter((s) => s.probabilityWeight > 0);
  if (!pool.length) return null;
  const total = pool.reduce((sum, s) => sum + s.probabilityWeight, 0);
  if (total <= 0) return pool[0];
  let roll = Math.random() * total;
  for (const seg of pool) {
    roll -= seg.probabilityWeight;
    if (roll <= 0) return seg;
  }
  return pool[pool.length - 1];
}

function segmentIndexInConfig(config, segmentId) {
  return (config.segments || []).findIndex((s) => String(s.id) === String(segmentId));
}

function wheelRotationForIndex(index, segmentCount) {
  if (segmentCount <= 0) return 0;
  const slice = 360 / segmentCount;
  const center = index * slice + slice / 2;
  // Pointer at top (12 o'clock) — rotate wheel so slice center aligns.
  return 360 * 5 + (270 - center);
}

function claimPhoneAllowed(claims, { restaurantId, phone, repeatPolicyHours, now = Date.now() }) {
  const digits = normalizePhoneDigits(phone);
  if (digits.length < 8) return { ok: false, error: 'رقم الهاتف غير صالح' };
  if (repeatPolicyHours <= 0) return { ok: true, digits };
  const fromMs = now - repeatPolicyHours * 3600000;
  const recent = (claims || []).some((c) => {
    if (String(c.restaurant_id || c.restaurantId) !== String(restaurantId)) return false;
    if (normalizePhoneDigits(c.phone) !== digits) return false;
    const ts = Date.parse(c.spunAt || c.createdAt || 0) || 0;
    return ts >= fromMs && c.rewardType !== 'no_reward';
  });
  if (recent) {
    return {
      ok: false,
      error: 'سبق لك الفوز بعجلة الحظ خلال الفترة المحددة لهذا الرقم',
      code: 'SPIN_REPEAT_BLOCKED',
    };
  }
  return { ok: true, digits };
}

function createSpinClaim(config, segment, { sessionToken }) {
  const now = new Date();
  const expires = new Date(now.getTime() + config.rewardValidityHours * 3600000);
  const segIndex = segmentIndexInConfig(config, segment.id);
  return {
    id: `spin_${randomUUID()}`,
    restaurant_id: config.restaurant_id,
    restaurantId: config.restaurantId,
    sessionToken: String(sessionToken || randomUUID()),
    segmentId: segment.id,
    segmentTitle: segment.title,
    rewardType: segment.rewardType,
    rewardValue: segment.rewardValue,
    freeMenuItemId: segment.freeMenuItemId,
    phone: null,
    status: 'pending_phone',
    spunAt: now.toISOString(),
    expiresAt: expires.toISOString(),
    redeemedOrderId: null,
    segmentIndex: segIndex >= 0 ? segIndex : 0,
    rotationDegrees: wheelRotationForIndex(
      segIndex >= 0 ? segIndex : 0,
      (config.segments || []).length,
    ),
  };
}

function bindPhoneToClaim(claim, phone, claims, config) {
  const check = claimPhoneAllowed(claims, {
    restaurantId: claim.restaurant_id || claim.restaurantId,
    phone,
    repeatPolicyHours: config.repeatPolicyHours,
  });
  if (!check.ok) {
    const err = new Error(check.error);
    err.code = check.code || 'SPIN_PHONE_INVALID';
    err.status = 400;
    throw err;
  }
  const expiresMs = Date.parse(claim.expiresAt || 0) || 0;
  if (expiresMs > 0 && Date.now() > expiresMs) {
    const err = new Error('انتهت صلاحية الجائزة — أعد لف العجلة');
    err.code = 'SPIN_CLAIM_EXPIRED';
    err.status = 400;
    throw err;
  }
  return {
    ...claim,
    phone: check.digits,
    status: 'claimed',
    phoneBoundAt: new Date().toISOString(),
  };
}

function findClaimById(claims, claimId) {
  return (claims || []).find((c) => String(c.id) === String(claimId)) || null;
}

function activeClaimForPhone(claims, restaurantId, phone) {
  const digits = normalizePhoneDigits(phone);
  if (digits.length < 8) return null;
  const now = Date.now();
  return (claims || []).find((c) => {
    if (String(c.restaurant_id || c.restaurantId) !== String(restaurantId)) return false;
    if (normalizePhoneDigits(c.phone) !== digits) return false;
    if (c.status !== 'claimed') return false;
    if (c.redeemedOrderId) return false;
    const exp = Date.parse(c.expiresAt || 0) || 0;
    return exp <= 0 || exp >= now;
  });
}

function computeSpinDiscount(claim, subtotal, minOrderAmount) {
  if (!claim || claim.status !== 'claimed') return 0;
  if (subtotal + 1e-9 < minOrderAmount) return 0;
  if (claim.rewardType === 'discount_percentage') {
    return money3((subtotal * claim.rewardValue) / 100);
  }
  if (claim.rewardType === 'discount_fixed') {
    return money3(Math.min(subtotal, claim.rewardValue));
  }
  return 0;
}

module.exports = {
  normalizeConfig,
  normalizeSegment,
  getConfigForRestaurant,
  saveConfigForRestaurant,
  publicConfig,
  pickWeightedSegment,
  createSpinClaim,
  bindPhoneToClaim,
  findClaimById,
  activeClaimForPhone,
  computeSpinDiscount,
  claimPhoneAllowed,
  REWARD_TYPES,
};