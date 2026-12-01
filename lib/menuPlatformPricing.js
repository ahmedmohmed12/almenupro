'use strict';

const { money } = require('./platformOrderFinance');

const BUILTIN_LOCAL_CHANNELS = [
  { id: 'pos_dine_in', name: 'طاولات', nameAr: 'طاولات' },
  { id: 'pos_takeaway', name: 'سفري', nameAr: 'سفري' },
  { id: 'pos_delivery', name: 'توصيل مباشر', nameAr: 'توصيل مباشر' },
];

function normalizeChannelKey(raw) {
  return String(raw ?? '')
    .trim()
    .toLowerCase()
    .replace(/\s+/g, '_')
    .replace(/-/g, '_');
}

function buildPricingChannels(salesPlatforms = []) {
  const rows = [...BUILTIN_LOCAL_CHANNELS];
  const seen = new Set(rows.map((row) => row.id));
  for (const platform of salesPlatforms || []) {
    const id = normalizeChannelKey(platform.id || platform.key);
    if (!id || seen.has(id) || id === 'pos') continue;
    seen.add(id);
    rows.push({
      id,
      name: String(platform.name || platform.label || id).trim() || id,
      nameAr: String(platform.name || platform.label || id).trim() || id,
    });
  }
  return rows;
}

function parsePlatformPrices(raw = {}) {
  const source = raw.platformPrices ?? raw.platform_prices;
  if (!source || typeof source !== 'object' || Array.isArray(source)) return {};
  const out = {};
  for (const [key, value] of Object.entries(source)) {
    const channel = normalizeChannelKey(key);
    if (!channel) continue;
    const amount = money(value, NaN);
    if (!Number.isFinite(amount) || amount <= 0) continue;
    out[channel] = amount;
  }
  return out;
}

function resolveItemUnitPrice(item, channelKey) {
  const base = money(item?.price ?? 0, 0);
  const channel = normalizeChannelKey(channelKey);
  if (!channel) return base;
  const map = parsePlatformPrices(item);
  if (map[channel] != null) return money(map[channel]);
  if (channel.startsWith('pos_') && map.pos != null) return money(map.pos);
  return base;
}

function normalizeItemPlatformPricesFields(item) {
  const map = parsePlatformPrices(item);
  if (!Object.keys(map).length) {
    const next = { ...item };
    delete next.platformPrices;
    delete next.platform_prices;
    return next;
  }
  return {
    ...item,
    platformPrices: map,
    platform_prices: map,
  };
}

function resolveSalesChannelKey(order = {}) {
  const source = String(order.orderSource || order.order_source || '')
    .trim()
    .toLowerCase();
  if (source.includes('dine') || source === 'pos_dine_in' || source === 'pos-dine-in') {
    return 'pos_dine_in';
  }
  if (source && source !== 'pos' && source !== 'pickup' && source !== 'delivery') {
    return normalizeChannelKey(source);
  }
  const type = String(order.orderType || order.order_type || '')
    .trim()
    .toLowerCase()
    .replace(/[_-]/g, '');
  if (type.includes('dine')) return 'pos_dine_in';
  if (type === 'delivery') return 'pos_delivery';
  return 'pos_takeaway';
}

module.exports = {
  BUILTIN_LOCAL_CHANNELS,
  buildPricingChannels,
  normalizeChannelKey,
  parsePlatformPrices,
  resolveItemUnitPrice,
  normalizeItemPlatformPricesFields,
  resolveSalesChannelKey,
};