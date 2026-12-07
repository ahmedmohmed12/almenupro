'use strict';

const {
  getConfigForRestaurant,
  findClaimById,
  computeSpinDiscount,
  activeClaimForPhone,
} = require('./spinWheelStore');
const { normalizePhoneDigits } = require('./customersStore');

function money3(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Number(n.toFixed(3));
}

function isSpinGiftLine(line) {
  return line.isSpinGift === true || line.is_spin_gift === true;
}

function lineMenuItemId(line) {
  return String(
    line.menuItemId ?? line.menu_item_id ?? line.menuItem?.id ?? '',
  ).trim();
}

function payableSubtotalFromItems(items) {
  return (Array.isArray(items) ? items : []).reduce((sum, raw) => {
    const line = raw || {};
    if (isSpinGiftLine(line)) return sum;
    const qty = Math.max(1, Number(line.quantity) || 1);
    const unit = Number(line.unitPrice ?? line.unit_price ?? line.price) || 0;
    const total =
      Number(line.lineTotal ?? line.line_total) || unit * qty;
    return sum + (Number.isFinite(total) ? total : 0);
  }, 0);
}

function spinGiftLines(items) {
  return (Array.isArray(items) ? items : []).filter(isSpinGiftLine);
}

function menuItemById(rows, id, restaurantId) {
  const wanted = String(id || '').trim();
  const rid = String(restaurantId || '');
  if (!wanted) return null;
  return (Array.isArray(rows) ? rows : []).find((row) => {
    const rowRid = String(row.restaurant_id || row.restaurantId || '');
    if (rid && rowRid && rowRid !== rid) return false;
    const itemId = String(row.id ?? row.menuItemId ?? '');
    return itemId === wanted;
  });
}

function buildSpinGiftLine(catalogItem, claim, menuListPrice) {
  const price = menuListPrice > 0 ? menuListPrice : Number(catalogItem.price) || 0;
  return {
    id: `spin_gift_${claim.id}`,
    menuItemId: String(catalogItem.id),
    menu_item_id: String(catalogItem.id),
    name: String(catalogItem.name || catalogItem.nameAr || 'هدية عجلة الحظ'),
    unitPrice: 0,
    quantity: 1,
    selectedOptions: [],
    originalPrice: price > 0 ? money3(price) : undefined,
    isSpinGift: true,
    is_spin_gift: true,
    spinClaimId: claim.id,
    spin_claim_id: claim.id,
    lineTotal: 0,
  };
}

function applyError(message, code, status = 400) {
  const err = new Error(message);
  err.code = code;
  err.status = status;
  return err;
}

/**
 * Validates spin claim and mutates order body: items, discountAmount, totals, spinClaimId.
 */
async function applySpinWheelToNewOrder({
  body,
  restaurantId,
  spinConfigRows,
  claims,
  menuItems,
}) {
  const claimId = String(body.spinClaimId || body.spin_claim_id || '').trim();
  if (!claimId) {
    return { ok: true, body, claims };
  }

  const config = getConfigForRestaurant(spinConfigRows, restaurantId);
  if (!config.isEnabled) {
    throw applyError('عجلة الحظ غير مفعّلة', 'SPIN_DISABLED');
  }

  const claim = findClaimById(claims, claimId);
  if (!claim) {
    throw applyError('جائزة عجلة الحظ غير موجودة', 'SPIN_CLAIM_NOT_FOUND');
  }
  if (String(claim.restaurant_id || claim.restaurantId) !== String(restaurantId)) {
    throw applyError('جائزة غير صالحة لهذا المطعم', 'SPIN_CLAIM_RESTAURANT');
  }
  if (claim.status !== 'claimed') {
    throw applyError('أكمل ربط الجائزة برقم الهاتف أولاً', 'SPIN_CLAIM_NOT_BOUND');
  }
  if (claim.redeemedOrderId) {
    throw applyError('تم استخدام هذه الجائزة مسبقاً', 'SPIN_CLAIM_REDEEMED');
  }
  const exp = Date.parse(claim.expiresAt || 0) || 0;
  if (exp > 0 && Date.now() > exp) {
    throw applyError('انتهت صلاحية الجائزة', 'SPIN_CLAIM_EXPIRED');
  }

  const orderPhone = normalizePhoneDigits(body.phone);
  const claimPhone = normalizePhoneDigits(claim.phone);
  if (!orderPhone || orderPhone !== claimPhone) {
    throw applyError('رقم الهاتف لا يطابق جائزة عجلة الحظ', 'SPIN_PHONE_MISMATCH');
  }

  let items = Array.isArray(body.items) ? [...body.items] : [];
  const subtotal = money3(payableSubtotalFromItems(items));
  const minOrder = money3(config.minOrderAmount);

  if (claim.rewardType === 'no_reward') {
    const next = {
      ...body,
      items,
      spinClaimId: claim.id,
      spin_claim_id: claim.id,
      spinRewardTitle: claim.segmentTitle,
      spin_reward_title: claim.segmentTitle,
    };
    return {
      ok: true,
      body: next,
      claims,
      redeemClaimId: claim.id,
    };
  }

  if (claim.rewardType === 'discount_percentage' || claim.rewardType === 'discount_fixed') {
    const spinDiscount = computeSpinDiscount(claim, subtotal, minOrder);
    const existingDiscount = money3(
      body.discountAmount ?? body.discount_amount ?? 0,
    );
    const offerPart = Math.max(0, existingDiscount);
    const totalDiscount = money3(offerPart + spinDiscount);
    const fee = money3(body.deliveryFee ?? body.delivery_fee ?? 0);
    const wallet = money3(body.walletRedeemAmount ?? body.wallet_redeem_amount ?? 0);
    const nextTotal = Math.max(0, money3(subtotal + fee - totalDiscount - wallet));

    const next = {
      ...body,
      items,
      discountAmount: totalDiscount > 0 ? totalDiscount : undefined,
      discount_amount: totalDiscount > 0 ? totalDiscount : undefined,
      spinDiscountAmount: spinDiscount > 0 ? spinDiscount : undefined,
      spin_discount_amount: spinDiscount > 0 ? spinDiscount : undefined,
      spinClaimId: claim.id,
      spin_claim_id: claim.id,
      spinRewardTitle: claim.segmentTitle,
      spin_reward_title: claim.segmentTitle,
      totalPrice: nextTotal,
      total_price: nextTotal,
    };
    return {
      ok: true,
      body: next,
      claims,
      redeemClaimId: claim.id,
    };
  }

  if (claim.rewardType === 'free_item') {
    const menuId = String(claim.freeMenuItemId || '').trim();
    if (!menuId) {
      throw applyError('الجائزة غير مُعدّة بصنف من المنيو', 'SPIN_FREE_ITEM_MISSING');
    }

    const gifts = spinGiftLines(items);
    const foreignGifts = gifts.filter(
      (g) => String(g.spinClaimId || g.spin_claim_id || '') !== claim.id,
    );
    if (foreignGifts.length > 0) {
      throw applyError('سطر هدية غير صالح في السلة', 'SPIN_GIFT_INVALID');
    }

    const catalogItem = menuItemById(menuItems, menuId, restaurantId);
    if (!catalogItem) {
      throw applyError('صنف الهدية غير موجود في المنيو', 'SPIN_MENU_ITEM_NOT_FOUND');
    }

    const listPrice = money3(catalogItem.price ?? catalogItem.unitPrice ?? 0);
    const normalizedGift = buildSpinGiftLine(catalogItem, claim, listPrice);

    items = items.filter((line) => !isSpinGiftLine(line));
    items.push(normalizedGift);

    const next = {
      ...body,
      items,
      spinClaimId: claim.id,
      spin_claim_id: claim.id,
      spinRewardTitle: claim.segmentTitle,
      spin_reward_title: claim.segmentTitle,
    };
    return {
      ok: true,
      body: next,
      claims,
      redeemClaimId: claim.id,
    };
  }

  throw applyError('نوع جائزة غير مدعوم', 'SPIN_REWARD_UNSUPPORTED');
}

function markClaimRedeemed(claims, claimId, orderId) {
  const list = Array.isArray(claims) ? [...claims] : [];
  const idx = list.findIndex((c) => String(c.id) === String(claimId));
  if (idx < 0) return list;
  list[idx] = {
    ...list[idx],
    status: 'redeemed',
    redeemedOrderId: orderId,
    redeemedAt: new Date().toISOString(),
  };
  return list;
}

module.exports = {
  applySpinWheelToNewOrder,
  markClaimRedeemed,
  activeClaimForPhone,
  payableSubtotalFromItems,
};