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

function lookupPlatformPrice(map, channelKey, extraAliases = []) {
  const mapObj = map && typeof map === 'object' ? map : {};
  const candidates = new Set(
    [channelKey, ...extraAliases].map((v) => normalizeChannelKey(v)).filter(Boolean),
  );
  for (const id of candidates) {
    if (mapObj[id] != null && money(mapObj[id]) > 0) return money(mapObj[id]);
  }
  for (const id of candidates) {
    if (id.length < 3) continue;
    for (const [key, value] of Object.entries(mapObj)) {
      const norm = normalizeChannelKey(key);
      if (norm.length < 3) continue;
      if (norm === id || norm.includes(id) || id.includes(norm)) {
        const amount = money(value);
        if (amount > 0) return amount;
      }
    }
  }
  return null;
}

function resolveItemUnitPrice(item, channelKey, extraAliases = []) {
  const base = money(item?.price ?? 0, 0);
  const channel = normalizeChannelKey(channelKey);
  if (!channel && (!extraAliases || !extraAliases.length)) return base;
  const map = parsePlatformPrices(item);
  const hit = lookupPlatformPrice(map, channel, extraAliases);
  if (hit != null) return hit;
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
  lookupPlatformPrice,
  resolveItemUnitPrice,
  normalizeItemPlatformPricesFields,
  resolveSalesChannelKey,
};