const crypto = require('crypto');

const SECRET = process.env.ADMIN_AUTH_SECRET || 'almenupro-dev-secret';
const SUPER_ADMIN_USER = process.env.SUPER_ADMIN_USER || 'superadmin';
const SUPER_ADMIN_PASSWORD = process.env.SUPER_ADMIN_PASSWORD || 'almenupro2026';
const DEFAULT_RESTAURANT_ID = 'rest_molton';

const ROLES = {
  SUPER_ADMIN: 'super_admin',
  RESTAURANT_ADMIN: 'restaurant_admin',
  CASHIER: 'cashier',
  KITCHEN: 'kitchen',
  DRIVER: 'driver',
};

function signToken(payload) {
  const data = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const signature = crypto
    .createHmac('sha256', SECRET)
    .update(data)
    .digest('base64url');
  return `${data}.${signature}`;
}

function verifyToken(token) {
  if (!token || typeof token !== 'string') return null;
  const parts = token.split('.');
  if (parts.length !== 2) return null;

  const [data, signature] = parts;
  const expected = crypto
    .createHmac('sha256', SECRET)
    .update(data)
    .digest('base64url');

  if (signature !== expected) return null;

  try {
    const payload = JSON.parse(Buffer.from(data, 'base64url').toString('utf8'));
    if (!payload?.role) return null;
    return payload;
  } catch {
    return null;
  }
}

function issueSession({
  role,
  restaurantId = null,
  restaurantName = null,
  staffId = null,
  staffName = null,
  kitchenId = null,
  kitchenName = null,
}) {
  return signToken({
    role,
    restaurantId,
    restaurantName,
    staffId,
    staffName,
    kitchenId,
    kitchenName,
    iat: Date.now(),
  });
}

function loginSuperAdmin(username, password) {
  if (
    String(username || '').trim() !== SUPER_ADMIN_USER ||
    String(password || '') !== SUPER_ADMIN_PASSWORD
  ) {
    return null;
  }

  return issueSession({ role: ROLES.SUPER_ADMIN, staffId: 'super_admin', staffName: SUPER_ADMIN_USER });
}

function loginRestaurantAdmin(restaurantSlug, password, restaurants) {
  const slug = String(restaurantSlug || '').trim().toLowerCase();
  const restaurant = restaurants.find(
    (entry) => String(entry.slug || '').toLowerCase() === slug,
  );

  if (!restaurant) return null;
  if (String(password || '') !== String(restaurant.adminPassword || '')) {
    return null;
  }

  return issueSession({
    role: ROLES.RESTAURANT_ADMIN,
    restaurantId: restaurant.id,
    restaurantName: restaurant.name,
    staffId: `admin:${restaurant.id}`,
    staffName: restaurant.name,
  });
}

function loginCashierSession({
  restaurantId,
  restaurantName,
  staffId,
  staffName,
  kitchenId = null,
  kitchenName = null,
  asKitchen = false,
  asDriver = false,
  roleId = null,
  permissions = null,
}) {
  const role = asDriver
    ? ROLES.DRIVER
    : asKitchen || kitchenId
      ? ROLES.KITCHEN
      : ROLES.CASHIER;
  return issueSession({
    role,
    restaurantId,
    restaurantName,
    staffId,
    staffName,
    kitchenId,
    kitchenName,
    roleId: roleId ? String(roleId) : null,
    permissions: permissions && typeof permissions === 'object' ? permissions : null,
  });
}

function parseAuthHeader(req) {
  const header = req.headers.authorization || req.headers.Authorization || '';
  const match = String(header).match(/^Bearer\s+(.+)$/i);
  if (!match) return null;
  return verifyToken(match[1]);
}

function isSuperAdmin(auth) {
  return auth?.role === ROLES.SUPER_ADMIN;
}

function isRestaurantAdmin(auth) {
  return auth?.role === ROLES.RESTAURANT_ADMIN;
}

function isCashier(auth) {
  return auth?.role === ROLES.CASHIER;
}

function isKitchen(auth) {
  return auth?.role === ROLES.KITCHEN;
}

function isDriver(auth) {
  return auth?.role === ROLES.DRIVER;
}

function isPurchaserStaff(auth) {
  if (!auth || auth.role !== ROLES.CASHIER) return false;
  if (String(auth.roleId || '').toLowerCase() === 'purchaser') return true;
  const perms = auth.permissions || {};
  return perms.manage_purchases === true;
}

function authRestaurantId(auth) {
  if (!auth) return null;
  const raw = auth.restaurantId ?? auth.restaurant_id;
  if (raw == null || raw === '') return null;
  return String(raw);
}

function canAccessRestaurant(auth, restaurantId) {
  if (!auth) return false;
  if (isSuperAdmin(auth)) return true;
  const scopedId = authRestaurantId(auth);
  if (!scopedId) return false;
  if (isRestaurantAdmin(auth) && scopedId === String(restaurantId)) return true;
  if (isCashier(auth) && scopedId === String(restaurantId)) return true;
  if (isDriver(auth) && scopedId === String(restaurantId)) return true;
  return isKitchen(auth) && scopedId === String(restaurantId);
}

function resolveRestaurantId(auth, requestedRestaurantId, { allowPublicDefault = false } = {}) {
  if (auth && (isRestaurantAdmin(auth) || isCashier(auth) || isKitchen(auth) || isDriver(auth))) {
    return authRestaurantId(auth);
  }

  if (auth && isSuperAdmin(auth)) {
    return requestedRestaurantId || DEFAULT_RESTAURANT_ID;
  }

  if (allowPublicDefault) {
    return requestedRestaurantId || DEFAULT_RESTAURANT_ID;
  }

  return null;
}

const CORS_ALLOW_METHODS = 'GET, POST, PUT, PATCH, DELETE, OPTIONS';
const CORS_ALLOW_HEADERS =
  'Content-Type, Authorization, X-Restaurant-Id, X-Requested-With, X-Staff-Provision-Source';

/**
 * Public Bearer-token API (no cookies / no Access-Control-Allow-Credentials).
 * Reflect allowed browser Origins (Cloudflare Pages, FRONTEND_URL, extras).
 * Unknown/missing Origin falls back to * so non-browser clients still pass
 * simple CORS checks.
 */
function configuredCorsOrigins() {
  const set = new Set();
  for (const key of ['FRONTEND_URL', 'FRONTEND_ORIGIN']) {
    const raw = String(process.env[key] || '').trim();
    if (!raw) continue;
    try {
      set.add(new URL(raw).origin);
    } catch {
      /* ignore */
    }
  }
  for (const part of String(process.env.ALLOWED_ORIGINS || '').split(',')) {
    const raw = part.trim();
    if (!raw) continue;
    try {
      set.add(new URL(raw).origin);
    } catch {
      /* ignore */
    }
  }
  return set;
}

const EXPLICIT_CORS_ORIGINS = configuredCorsOrigins();

function isCloudflarePagesOrigin(hostname) {
  return (
    hostname === 'pages.dev' ||
    hostname.endsWith('.pages.dev') ||
    hostname.endsWith('.pages.cloudflare.com')
  );
}

function isAllowedCorsOrigin(origin) {
  if (!origin) return false;
  try {
    const parsed = new URL(origin);
    const { protocol, hostname } = parsed;
    if (protocol !== 'http:' && protocol !== 'https:') return false;
    if (isCloudflarePagesOrigin(hostname)) return true;
    if (EXPLICIT_CORS_ORIGINS.has(parsed.origin)) return true;
  } catch {
    return false;
  }
  const strict = /^1|true|yes$/i.test(String(process.env.STRICT_CORS || ''));
  if (strict) return false;
  try {
    const { protocol } = new URL(origin);
    return protocol === 'http:' || protocol === 'https:';
  } catch {
    return false;
  }
}

function requestOrigin(req) {
  return String(req?.headers?.origin || req?.headers?.Origin || '').trim();
}

function corsHeaders(req) {
  const origin = requestOrigin(req);
  const requested = String(req?.headers?.['access-control-request-headers'] || '').trim();
  const headers = {
    'Access-Control-Allow-Methods': CORS_ALLOW_METHODS,
    'Access-Control-Allow-Headers': requested || CORS_ALLOW_HEADERS,
    'Access-Control-Expose-Headers': 'X-Total-Count, X-Limit, X-Offset',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin, Access-Control-Request-Headers',
  };
  // Never pair '*' with credentials (credentials are not enabled).
  if (origin && isAllowedCorsOrigin(origin)) {
    headers['Access-Control-Allow-Origin'] = origin;
  } else {
    headers['Access-Control-Allow-Origin'] = '*';
  }
  return headers;
}

function applyCorsHeaders(req, res) {
  const source = req && req.headers ? req : res?.req;
  const headers = corsHeaders(source);
  for (const [key, value] of Object.entries(headers)) {
    if (!res.headersSent) {
      res.setHeader(key, value);
    }
  }
  return headers;
}

/**
 * Always answer CORS preflight with HTTP 200 before any route/datastore work.
 * Browsers reject non-2xx OPTIONS even when Allow-* headers are present.
 * Use writeHead so Vercel/@vercel/node commits status+headers in one shot.
 */
function handleCorsPreflight(req, res) {
  if (String(req.method || '').toUpperCase() !== 'OPTIONS') {
    applyCorsHeaders(req, res);
    return false;
  }
  if (res.headersSent || res.writableEnded) {
    return true;
  }
  res.writeHead(200, {
    ...corsHeaders(req),
    'Content-Length': '0',
  });
  res.end();
  return true;
}

function authError(res, statusCode, message) {
  const headers = corsHeaders(res.req || { headers: {} });
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    ...headers,
  });
  res.end(JSON.stringify({ error: message }));
}

module.exports = {
  ROLES,
  DEFAULT_RESTAURANT_ID,
  SUPER_ADMIN_USER,
  CORS_ALLOW_METHODS,
  CORS_ALLOW_HEADERS,
  corsHeaders,
  applyCorsHeaders,
  handleCorsPreflight,
  loginSuperAdmin,
  loginRestaurantAdmin,
  loginCashierSession,
  parseAuthHeader,
  isSuperAdmin,
  isRestaurantAdmin,
  isCashier,
  isKitchen,
  isDriver,
  isPurchaserStaff,
  canAccessRestaurant,
  resolveRestaurantId,
  authError,
};
