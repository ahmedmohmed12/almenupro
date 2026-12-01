#!/usr/bin/env node
'use strict';

const API = (process.env.API_BASE_URL || 'https://backend.u-menus.com/api').replace(
  /\/$/,
  '',
);
const USER = process.env.SUPER_ADMIN_USER || 'superadmin';
const PASS = process.env.SUPER_ADMIN_PASSWORD || 'almenupro2026';
const RESTAURANT_ID =
  process.env.PROBE_RESTAURANT_ID || 'rest_1791364026166_z8z2';

async function main() {
  const loginRes = await fetch(`${API}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: USER, password: PASS }),
  });
  const login = await loginRes.json();
  if (!loginRes.ok || !login.token) {
    console.error('login failed', loginRes.status, login);
    process.exit(1);
  }
  console.log('login role', login.role, login.user?.role ?? login.staffRole);
  try {
    const payload = JSON.parse(
      Buffer.from(String(login.token).split('.')[0], 'base64url').toString('utf8'),
    );
    console.log('token payload', payload);
  } catch (_) {}
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${login.token}`,
  };

  const beforeRes = await fetch(`${API}/restaurants/${encodeURIComponent(RESTAURANT_ID)}`, {
    headers,
  });
  const beforeGet = beforeRes.ok ? await beforeRes.json() : null;
  console.log('GET single (if route exists):', beforeRes.status, beforeGet?.features);

  const listRes = await fetch(`${API}/restaurants`, { headers });
  const list = await listRes.json();
  const row = list.find((r) => r.id === RESTAURANT_ID);
  console.log('before PATCH', {
    inventoryEnabled: row?.inventoryEnabled,
    inventoryFeatureEnabled: row?.inventoryFeatureEnabled,
    features: row?.features,
  });

  const patchRes = await fetch(`${API}/restaurants/${encodeURIComponent(RESTAURANT_ID)}`, {
    method: 'PATCH',
    headers,
    body: JSON.stringify({
      inventoryEnabled: true,
      features: { inventoryEnabled: true },
    }),
  });
  const patched = await patchRes.json();
  console.log('PATCH status', patchRes.status, JSON.stringify(patched, null, 2));

  const list2Res = await fetch(`${API}/restaurants`, { headers });
  const list2 = await list2Res.json();
  const row2 = list2.find((r) => r.id === RESTAURANT_ID);
  console.log('after PATCH list', {
    inventoryEnabled: row2?.inventoryEnabled,
    inventoryFeatureEnabled: row2?.inventoryFeatureEnabled,
    features: row2?.features,
  });

  const settingsRes = await fetch(
    `${API}/settings?restaurant_id=${encodeURIComponent(RESTAURANT_ID)}`,
    { headers },
  );
  const settings = await settingsRes.json();
  console.log('settings inventoryEnabled', settings.inventoryEnabled);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});