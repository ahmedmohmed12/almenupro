/**
 * Root `npm run build` entry: Cloudflare Pages must run Flutter web → frontend/dist.
 * Railway / local API builds only sync menu uploads when CF_PAGES is unset.
 */
const path = require('path');
const { spawnSync } = require('child_process');

const repoRoot = path.join(__dirname, '..');

function runNode(rel, extraEnv = {}) {
  const result = spawnSync(process.execPath, [path.join(repoRoot, rel)], {
    cwd: repoRoot,
    stdio: 'inherit',
    env: { ...process.env, ...extraEnv },
  });
  process.exit(result.status ?? (result.error ? 1 : 0));
}

const isCloudflarePages =
  process.env.CF_PAGES === '1' || process.env.CF_PAGES === 'true';

if (isCloudflarePages) {
  const frontendBase =
    process.env.FRONTEND_BASE_URL ||
    process.env.FRONTEND_URL ||
    'https://almenupro.pages.dev';
  runNode('frontend/scripts/build.mjs', { FRONTEND_BASE_URL: frontendBase });
}

runNode('scripts/preparePublicUploads.js');