'use strict';

/**
 * AlMenuPro local thermal print bridge (Windows / LAN).
 * Listens on HTTP (default :9105) and forwards ESC/POS bytes to printers on TCP 9100.
 *
 *   npm run print:bridge
 *   PRINT_BRIDGE_PORT=9105 node scripts/print-bridge.js
 */

const http = require('http');
const net = require('net');
const { URL } = require('url');

let iconv;
try {
  iconv = require('iconv-lite');
} catch (_) {
  console.warn('[print-bridge] iconv-lite not found — Arabic may be limited. Run npm install.');
}

const PORT = Number(process.env.PRINT_BRIDGE_PORT || 9105);
const HOST = process.env.PRINT_BRIDGE_HOST || '127.0.0.1';
const CONNECT_MS = Number(process.env.PRINT_BRIDGE_CONNECT_MS || 8000);

const ESC = '\x1b';
const GS = '\x1d';

function sendJson(res, status, body) {
  const json = JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
  });
  res.end(json);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (chunk) => chunks.push(chunk));
    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8');
        resolve(raw ? JSON.parse(raw) : {});
      } catch (error) {
        reject(error);
      }
    });
    req.on('error', reject);
  });
}

function encodeText(text, arabic) {
  const normalized = String(text || '').replace(/\r\n/g, '\n');
  const useArabic = arabic !== false;
  if (iconv && useArabic) {
    try {
      return iconv.encode(normalized, 'cp864');
    } catch (_) {
      try {
        return iconv.encode(normalized, 'windows-1256');
      } catch (__) {
        return Buffer.from(normalized, 'utf8');
      }
    }
  }
  return Buffer.from(normalized, 'utf8');
}

function buildEscPosBuffer(text, { arabic = true, cut = true } = {}) {
  const parts = [];
  parts.push(Buffer.from(`${ESC}@`, 'ascii'));
  if (arabic) {
    parts.push(Buffer.from(`${ESC}t\x16`, 'ascii'));
  }
  parts.push(encodeText(`${text}\n\n`, arabic));
  if (cut) {
    parts.push(Buffer.from(`${GS}V\x42\x00`, 'ascii'));
  }
  return Buffer.concat(parts);
}

function tcpSend(host, port, buffer) {
  return new Promise((resolve, reject) => {
    const socket = new net.Socket();
    let settled = false;

    const finish = (err) => {
      if (settled) return;
      settled = true;
      try {
        socket.destroy();
      } catch (_) {}
      if (err) reject(err);
      else resolve();
    };

    socket.setTimeout(CONNECT_MS, () => {
      finish(new Error(`Printer timeout (${host}:${port})`));
    });

    socket.once('error', (err) => {
      finish(err);
    });

    socket.connect(port, host, () => {
      socket.write(buffer, (err) => {
        if (err) {
          finish(err);
          return;
        }
        socket.end(() => finish());
      });
    });
  });
}

async function handlePrint(body) {
  const ip = String(body.ip || '').trim();
  const port = Math.min(Math.max(Number(body.port) || 9100, 1), 65535);
  const text = String(body.text || body.payload || '').trim();
  const copies = Math.min(Math.max(Number(body.copies) || 1, 1), 5);
  const arabic = body.arabic !== false;
  const cut = body.cut !== false;

  if (!ip) {
    const error = new Error('Printer IP is required');
    error.code = 'MISSING_IP';
    throw error;
  }
  if (!text) {
    const error = new Error('Print text is empty');
    error.code = 'EMPTY_PAYLOAD';
    throw error;
  }

  const buffer = buildEscPosBuffer(text, { arabic, cut });
  for (let i = 0; i < copies; i++) {
    try {
      await tcpSend(ip, port, buffer);
    } catch (error) {
      error.code = error.code || 'PRINTER_UNREACHABLE';
      error.target = body.target;
      error.ip = ip;
      error.port = port;
      throw error;
    }
    if (i < copies - 1) {
      await new Promise((r) => setTimeout(r, 400));
    }
  }

  return { ok: true, copies, ip, port, target: body.target || null };
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);

  if (req.method === 'OPTIONS') {
    sendJson(res, 204, { ok: true });
    return;
  }

  if (req.method === 'GET' && url.pathname === '/health') {
    sendJson(res, 200, { ok: true, service: 'almenupro-print-bridge', port: PORT });
    return;
  }

  if (req.method === 'POST' && url.pathname === '/print') {
    try {
      const body = await readBody(req);
      const result = await handlePrint(body);
      sendJson(res, 200, result);
    } catch (error) {
      const code = error.code || 'BRIDGE_ERROR';
      const status = code === 'MISSING_IP' || code === 'EMPTY_PAYLOAD' ? 400 : 502;
      sendJson(res, status, {
        ok: false,
        code,
        error: error.message || String(error),
        ip: error.ip,
        port: error.port,
      });
    }
    return;
  }

  sendJson(res, 404, { ok: false, error: 'Not found' });
});

server.listen(PORT, HOST, () => {
  console.log(`[print-bridge] listening on http://${HOST}:${PORT}`);
  console.log('[print-bridge] POST /print  GET /health');
});