/**
 * eftool 本地模拟后台(零依赖,Node 18+)
 * 用于 entry 示例应用与 ef_rcp / ef_axios 的联调和回归测试,替代已停用的 aliyunmr.com:18088。
 *
 * 启动: node tools/mock-server/server.mjs [--port 18088]
 * 手机/平板与电脑需在同一局域网,示例应用的地址在 entry/src/main/ets/common/AppConfig.ets 中配置。
 */
import http from 'node:http';
import os from 'node:os';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const portArg = process.argv.indexOf('--port');
const PORT = portArg > 0 ? Number(process.argv[portArg + 1]) : 18088;
const ACCOUNT = 'efadmin';
const PASSWORD = '123456';
const TOKEN = 'mock-token-eftool-3.0';
const SAMPLE_PNG = path.resolve(__dirname, '../../entry/src/main/resources/base/media/startIcon.png');

const ok = (msg, dataRow = null, dataTable = []) => ({ success: true, msg, code: 200, dataRow, dataTable });
const fail = (msg, code = 500) => ({ success: false, msg, code, dataRow: null, dataTable: [] });

function readBody(req) {
  return new Promise((resolve) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => resolve(Buffer.concat(chunks)));
  });
}

function parseBody(req, raw) {
  const type = (req.headers['content-type'] || '').toLowerCase();
  const text = raw.toString('utf8');
  if (!text) return {};
  if (type.includes('application/json')) {
    try { return JSON.parse(text); } catch { return { _raw: text }; }
  }
  if (type.includes('application/x-www-form-urlencoded')) {
    return Object.fromEntries(new URLSearchParams(text));
  }
  if (type.includes('multipart/form-data')) {
    const names = [...text.matchAll(/name="([^"]+)"(?:; filename="([^"]+)")?/g)].map((m) => m[2] ? `${m[1]}=<file:${m[2]}>` : m[1]);
    return { _multipart: names, _bytes: raw.length };
  }
  try { return JSON.parse(text); } catch { return { _raw: text.slice(0, 500) }; }
}

function send(res, status, body, headers = {}) {
  if (body === undefined) {
    res.writeHead(status, headers);
    return res.end();
  }
  if (Buffer.isBuffer(body)) {
    res.writeHead(status, { 'content-length': body.length, ...headers });
    return res.end(body);
  }
  const isText = typeof body === 'string';
  const payload = isText ? body : JSON.stringify(body);
  res.writeHead(status, {
    'content-type': isText ? 'text/plain; charset=utf-8' : 'application/json; charset=utf-8',
    ...headers,
  });
  res.end(payload);
}

const routes = [
  // ---------- entry 示例使用的接口 ----------
  ['POST', /^\/api\/eftool\/login$/, (req, body, url) => {
    const p = { ...Object.fromEntries(url.searchParams), ...body };
    if (p.account === ACCOUNT && String(p.pwd) === PASSWORD) {
      return [200, ok('登录成功', { account: ACCOUNT, token: TOKEN })];
    }
    return [200, fail('账号或密码错误', 401)];
  }],
  ['POST', /^\/api\/eftool\/post$/, (req, body, url) => [200, ok('post成功', { body, query: Object.fromEntries(url.searchParams) })]],
  ['POST', /^\/api\/eftool\/postFormData$/, (req, body) => [200, ok('postFormData成功', body)]],
  ['GET', /^\/api\/eftool\/get\/(\w+)$/, (req, body, url, m) => [200, ok('get成功', { id: m[1], header: req.headers['testheader'] ?? null, cookie: req.headers['cookie'] ?? null })]],
  ['PUT', /^\/api\/eftool\/put$/, (req, body) => [200, ok('put成功', body)]],
  ['DELETE', /^\/api\/eftool\/delete\/(\w+)$/, (req, body, url, m) => [200, ok('delete成功', m[1])]],
  ['PATCH', /^\/api\/eftool\/patch\/(\w+)$/, (req, body, url, m) => [200, ok('patch成功', { id: m[1], body })]],
  ['POST', /^\/api\/eftool\/upload$/, (req, body) => [200, ok('上传成功', body)]],
  ['GET', /^\/api\/eftool\/download\/(.+)$/, () => [200, fs.readFileSync(SAMPLE_PNG), { 'content-type': 'image/png' }]],

  // ---------- issue 复现接口(P2 回归用) ----------
  // IJS9NC: 非2xx但返回JSON
  ['ANY', /^\/api\/test\/status\/(\d{3})$/, (req, body, url, m) => [Number(m[1]), { timestamp: Date.now(), status: Number(m[1]), error: 'mock status', path: url.pathname }]],
  // IB7M8Q: 返回布尔值
  ['ANY', /^\/api\/test\/bool\/(true|false)$/, (req, body, url, m) => [200, m[1] === 'true' ? true : false]],
  // IB97XV: 204 无内容
  ['ANY', /^\/api\/test\/nocontent$/, () => [204, undefined]],
  // IAR6DL: text/plain
  ['ANY', /^\/api\/test\/text$/, () => [200, 'plain text from eftool mock']],
  // IBWAWF: 业务code为数字
  ['ANY', /^\/api\/test\/bizcode\/(\d+)$/, (req, body, url, m) => [200, { code: Number(m[1]), data: null, msg: '业务异常(mock)' }]],
  // 私信反馈: addCodeEvent 业务码字段名为 status_code 且为数字
  ['ANY', /^\/api\/test\/statuscode\/(\d+)$/, (req, body, url, m) => [200, { status_code: Number(m[1]), data: { id: 1 }, message: 'mock' }]],
  // 慢接口: 测 Loading / 超时 / 取消
  ['ANY', /^\/api\/test\/slow\/(\d+)$/, async (req, body, url, m) => {
    await new Promise((r) => setTimeout(r, Number(m[1])));
    return [200, ok(`延迟${m[1]}ms返回`)];
  }],
  // ef_crypto 与 Java 互通: fixtures 由 tools/crypto-interop/CryptoInterop.java gen 生成
  ['GET', /^\/api\/test\/crypto\/fixtures$/, () => {
    const file = path.resolve(__dirname, 'crypto-fixtures.json');
    return [200, JSON.parse(fs.readFileSync(file, 'utf8'))];
  }],
  ['POST', /^\/api\/test\/crypto\/result$/, (req, body) => {
    fs.writeFileSync(path.resolve(__dirname, 'crypto-result.json'), JSON.stringify(body, null, 2));
    return [200, ok('已保存设备端加密结果')];
  }],
  // 回显: 查看请求头/参数/body
  ['ANY', /^\/api\/test\/echo$/, (req, body, url) => [200, ok('echo', { method: req.method, headers: req.headers, query: Object.fromEntries(url.searchParams), body })]],
];

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);
  const raw = await readBody(req);
  const body = parseBody(req, raw);
  const route = routes.find(([method, re]) => (method === 'ANY' || method === req.method) && re.test(url.pathname));
  let status = 404;
  let result = fail(`mock未定义的接口: ${req.method} ${url.pathname}`, 404);
  let headers = {};
  if (route) {
    try {
      [status, result, headers = {}] = await route[2](req, body, url, url.pathname.match(route[1]));
    } catch (e) {
      [status, result, headers] = [500, fail(`mock处理异常: ${e.message}`), {}];
    }
  }
  const brief = Buffer.isBuffer(result) ? `<binary ${result.length}B>` : JSON.stringify(result)?.slice(0, 160);
  console.log(`${new Date().toISOString().slice(11, 19)} ${req.method} ${url.pathname}${url.search} body=${JSON.stringify(body).slice(0, 160)} -> ${status} ${brief ?? ''}`);
  send(res, status, result, headers);
});

server.listen(PORT, '0.0.0.0', () => {
  const ips = Object.values(os.networkInterfaces()).flat().filter((i) => i && i.family === 'IPv4' && !i.internal).map((i) => i.address);
  console.log(`eftool mock server listening on port ${PORT}`);
  ips.forEach((ip) => console.log(`  http://${ip}:${PORT}`));
});
