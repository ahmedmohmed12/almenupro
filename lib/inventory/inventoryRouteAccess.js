'use strict';

const { isSuperAdmin, isRestaurantAdmin, isCashier, isKitchen, isDriver } = require('../adminAuth');
const { PERMISSION_KEYS } = require('../posPermissions');

const PURCHASER_ALLOWED = [
  { method: 'GET', pattern: /^\/api\/inventory\/status$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/items$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/locations$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/suppliers$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/stock-alerts$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/suppliers\/[^/]+\/payments$/ },
  { method: 'POST', pattern: /^\/api\/inventory\/suppliers\/[^/]+\/payments$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/purchases$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/purchases\/[^/]+$/ },
  { method: 'POST', pattern: /^\/api\/inventory\/purchases$/ },
  { method: 'POST', pattern: /^\/api\/inventory\/purchase-line-preview$/ },
  { method: 'GET', pattern: /^\/api\/inventory\/unit-presets$/ },
  { method: 'PATCH', pattern: /^\/api\/inventory\/purchases\/[^/]+$/ },
  { method: 'POST', pattern: /^\/api\/inventory\/purchases\/[^/]+\/close$/ },
  { method: 'POST', pattern: /^\/api\/inventory\/purchases\/[^/]+\/approve$/ },
];

function isPurchaserStaff(auth) {
  if (!auth || !isCashier(auth)) return false;
  const roleId = String(auth.roleId || '').toLowerCase();
  if (roleId === 'purchaser') return true;
  const perms = auth.permissions || {};
  return perms[PERMISSION_KEYS.MANAGE_PURCHASES] === true;
}

function staffCanManagePurchases(auth) {
  if (!auth) return false;
  if (isSuperAdmin(auth) || isRestaurantAdmin(auth)) return true;
  if (isPurchaserStaff(auth)) return true;
  const perms = auth.permissions || {};
  return perms[PERMISSION_KEYS.MANAGE_PURCHASES] === true;
}

function purchaserPathAllowed(pathname, method) {
  const verb = String(method || 'GET').toUpperCase();
  return PURCHASER_ALLOWED.some(
    (rule) => rule.method === verb && rule.pattern.test(pathname),
  );
}

function gateInventoryRequest(auth, pathname, method) {
  if (isSuperAdmin(auth) || isRestaurantAdmin(auth)) {
    return { ok: true };
  }
  if (isKitchen(auth) || isDriver(auth)) {
    return {
      ok: false,
      code: 'STATION_FORBIDDEN',
      error: 'غير مسموح لهذه المحطة بالوصول إلى المخزون',
    };
  }
  if (isCashier(auth)) {
    if (isPurchaserStaff(auth)) {
      if (purchaserPathAllowed(pathname, method)) return { ok: true };
      return {
        ok: false,
        code: 'PURCHASER_FORBIDDEN',
        error: 'دور المشتريات يسمح فقط بإدخال وعرض فواتير الشراء',
      };
    }
    if (method === 'GET' && pathname === '/api/inventory/status') {
      return { ok: true };
    }
    return {
      ok: false,
      code: 'STATION_FORBIDDEN',
      error: 'غير مسموح للكاشير بإدارة المخزون',
    };
  }
  return { ok: true };
}

function isPurchaserBlockedAdminPath(pathname, method = 'GET') {
  const path = String(pathname || '');
  const verb = String(method || 'GET').toUpperCase();
  if (path.startsWith('/api/auth/')) return false;
  if (path.startsWith('/api/inventory')) {
    return !purchaserPathAllowed(path, verb);
  }
  if (path.startsWith('/api/analytics')) return true;
  if (path.startsWith('/api/expenses')) return true;
  if (path.startsWith('/api/items')) return true;
  if (path.startsWith('/api/menu')) return true;
  if (path.startsWith('/api/staff')) return true;
  if (path.startsWith('/api/pos/')) return true;
  if (path.startsWith('/api/settings')) return true;
  return true;
}

module.exports = {
  isPurchaserStaff,
  staffCanManagePurchases,
  purchaserPathAllowed,
  gateInventoryRequest,
  isPurchaserBlockedAdminPath,
};