/**
 * eftool AI 流式 mock 服务(零依赖,Node 18+),用于 ef_rcp 的 sse()/stream() 和 ef_ai 的回归测试。
 *
 * 启动: node tools/ai-mock/server.mjs [--port 18091]
 *
 * 一、SSE 规范用例(ef_rcp)
 *   GET  /sse/basic        多行 data、event/id/retry、注释心跳、\r\n 换行、汉字被拆在两个分块中、[DONE] 后的内容应被忽略
 *   POST /sse/echo         把收到的 method、请求头、请求体用一条 SSE 消息返回
 *   GET  /sse/echo?a=1     同上(GET 参数)
 *   GET  /sse/status/:code 返回 JSON 错误(401/429/500 等)
 *   GET  /sse/drop         发一条消息后强制断开连接(不发结束块)
 *   GET  /sse/slow         每 300ms 一条,共 50 条(用于测试取消)
 *   GET  /sse/idle         发一条消息后不再发送也不断开(用于测试空闲超时)
 *   GET  /stream/ndjson    非 SSE 的原始流(NDJSON,汉字被拆开)
 *
 * 二、OpenAI Chat Completions 兼容接口(ef_ai)
 *   POST /v1/chat/completions(或 /chat/completions),Key 必须是 Bearer sk-mock,否则 401
 *   通过 model 选择场景:
 *     mock-chat      普通回答(回答内容里带上收到的消息条数,用于验证多轮会话)
 *     mock-reasoner  先返回 reasoning_content 再返回 content
 *     mock-tools     返回 tool_calls(name/arguments 分多段)
 *     mock-429 / mock-500 / mock-400  返回对应错误
 *     mock-drop      返回两段后断开,没有 finish_reason 和 [DONE]
 *     mock-slow      慢速返回,用于测试取消
 *     mock-stream-error 流中返回 {"error":{...}}
 *     mock-demo-chat / mock-demo-reasoner  给 demo 的 AiPage 用:回答较长、逐字慢速输出,reasoner 先输出思考过程
 *
 * 三、真实 DeepSeek 转发(可选,只在本机临时使用)
 *   DEEPSEEK_API_KEY=sk-xxx node tools/ai-mock/server.mjs
 *   POST /relay/deepseek/chat/completions 会带上环境变量里的 Key 转发到 https://api.deepseek.com
 *   Key 只从环境变量读取,不写入任何文件;设备端请求本接口时 apiKey 随便填(如 relay)
 */
import http from 'node:http';
import https from 'node:https';
import os from 'node:os';

const portArg = process.argv.indexOf('--port');
const PORT = portArg > 0 ? Number(process.argv[portArg + 1]) : 18091;
const MOCK_KEY = 'sk-mock';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function readBody(req) {
  return new Promise((resolve) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
  });
}

function sendJson(res, status, obj) {
  const text = JSON.stringify(obj);
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'content-length': Buffer.byteLength(text) });
  res.end(text);
}

function sseHead(res) {
  res.writeHead(200, { 'content-type': 'text/event-stream; charset=utf-8', 'cache-control': 'no-cache', connection: 'keep-alive' });
}

/** 按字节写入,可以把一个汉字拆到两次写入里 */
async function writeSplit(res, text, cuts, delay = 30) {
  const buf = Buffer.from(text, 'utf8');
  let start = 0;
  for (const cut of [...cuts, buf.length]) {
    if (cut <= start) continue;
    res.write(buf.subarray(start, cut));
    start = cut;
    await sleep(delay);
  }
}

// ---------------- SSE 规范用例 ----------------
async function sseBasic(res) {
  sseHead(res);
  const text = ': heartbeat\n\n' +
    'event: greet\nid: 1\ndata: 第一行\ndata: 第二行\n\n' +
    ': ping\n' +
    'retry: 3000\r\ndata: {"a":1}\r\n\r\n' +
    'data:no-space\r\rdata: 汉字拆分测试\n\n' +
    'data: [DONE]\n\n' +
    'data: after-done\n\n';
  const buf = Buffer.from(text, 'utf8');
  // 切点:心跳中间、"第一行"的"一"字中间、\r\n 的 \r 后面、"汉字"的"字"中间
  const cuts = [];
  cuts.push(5);
  const yi = buf.indexOf(Buffer.from('一'));
  cuts.push(yi + 1);
  const cr = buf.indexOf(Buffer.from('retry: 3000\r')) + 'retry: 3000\r'.length;
  cuts.push(cr);
  const zi = buf.indexOf(Buffer.from('字拆'));
  cuts.push(zi + 2);
  await writeSplit(res, text, cuts.sort((a, b) => a - b));
  res.end();
}

async function sseEcho(req, res, url) {
  const body = await readBody(req);
  sseHead(res);
  const payload = { method: req.method, headers: req.headers, query: Object.fromEntries(url.searchParams), body };
  res.write(`data: ${JSON.stringify(payload)}\n\n`);
  res.end();
}

async function sseDrop(res) {
  sseHead(res);
  res.write('data: before-drop\n\n');
  await sleep(200);
  res.write('data: half');
  await sleep(100);
  res.socket.destroy();
}

async function sseSlow(req, res) {
  sseHead(res);
  let closed = false;
  req.on('close', () => { closed = true; });
  for (let i = 1; i <= 50 && !closed; i++) {
    res.write(`id: ${i}\ndata: tick-${i}\n\n`);
    await sleep(300);
  }
  if (!closed) res.end();
}

async function sseIdle(req, res) {
  sseHead(res);
  res.write('data: first\n\n');
  // 不再发送,也不断开,直到客户端超时断开(最长 120 秒)
  const timer = setTimeout(() => res.end(), 120000);
  req.on('close', () => clearTimeout(timer));
}

async function ndjson(res) {
  res.writeHead(200, { 'content-type': 'application/x-ndjson; charset=utf-8' });
  const text = '{"n":1,"t":"你好"}\n{"n":2,"t":"世界"}\n{"n":3,"t":"结束"}\n';
  const buf = Buffer.from(text, 'utf8');
  const cuts = [buf.indexOf(Buffer.from('好')) + 1, buf.indexOf(Buffer.from('界')) + 2];
  await writeSplit(res, text, cuts, 50);
  res.end();
}

// ---------------- OpenAI 兼容接口 ----------------
const usage = (p, c, r = 0) => ({
  prompt_tokens: p, completion_tokens: c, total_tokens: p + c, prompt_cache_hit_tokens: 0,
  completion_tokens_details: { reasoning_tokens: r }
});

function chunk(model, delta, finish = null) {
  return { id: 'chatcmpl-mock', object: 'chat.completion.chunk', created: 1, model, choices: [{ index: 0, delta, finish_reason: finish }] };
}

async function writeEvents(res, list, delay = 40) {
  for (const item of list) {
    if (typeof item === 'string') {
      res.write(item);
    } else {
      res.write(`data: ${JSON.stringify(item)}\n\n`);
    }
    await sleep(delay);
  }
}

async function chatCompletions(req, res) {
  const raw = await readBody(req);
  const auth = req.headers['authorization'] || '';
  if (auth !== `Bearer ${MOCK_KEY}`) {
    return sendJson(res, 401, { error: { message: 'Authentication Fails (no such user)', type: 'authentication_error', code: 'invalid_request_error' } });
  }
  let body;
  try {
    body = JSON.parse(raw);
  } catch (e) {
    return sendJson(res, 400, { error: { message: 'invalid json body' } });
  }
  const model = body.model || 'mock-chat';
  const count = Array.isArray(body.messages) ? body.messages.length : 0;
  const last = count > 0 ? body.messages[count - 1] : {};
  if (model === 'mock-429') return sendJson(res, 429, { error: { message: 'Rate limit reached for requests', type: 'rate_limit' } });
  if (model === 'mock-500') return sendJson(res, 500, { error: { message: 'The server had an error', type: 'server_error' } });
  if (model === 'mock-400') return sendJson(res, 400, { error: { message: `Model Not Exist`, type: 'invalid_request_error' } });

  const answer = `收到${count}条消息,最后一条:${last.role}/${String(last.content ?? '').slice(0, 20)}`;
  const reasoning = '先想一想。\n再想一想。';
  const usageOn = !!(body.stream_options && body.stream_options.include_usage);

  // 非流式
  if (!body.stream) {
    const message = { role: 'assistant', content: answer };
    let finish = 'stop';
    if (model === 'mock-reasoner') message.reasoning_content = reasoning;
    if (model === 'mock-tools') {
      message.content = '';
      message.tool_calls = [{ id: 'call_1', type: 'function', function: { name: 'get_weather', arguments: '{"city":"北京"}' } }];
      finish = 'tool_calls';
    }
    return sendJson(res, 200, {
      id: 'chatcmpl-mock', object: 'chat.completion', created: 1, model,
      choices: [{ index: 0, message, finish_reason: finish }], usage: usage(count * 10, 20, model === 'mock-reasoner' ? 8 : 0)
    });
  }

  // demo 页面(AiPage)用的模拟模型:像真实大模型一样逐字输出
  if (model.startsWith('mock-demo') && body.stream) {
    const rounds = body.messages.filter((m) => m.role === 'user').length;
    const q = String(last.content ?? '').slice(0, 30);
    const think = `用户问的是「${q}」。\n这是第 ${rounds} 轮对话,前面的历史会一起带上。\n先梳理要点,再组织成简短的回答。`;
    const text = `(本地模拟回答)你问的是「${q}」。\n这是本次会话的第 ${rounds} 轮,共带上 ${count} 条消息,说明多轮会话的历史已经自动带上。\n` +
      'ef_ai 会把服务端返回的内容一段一段推给你,页面用 EfStreamText 边收边显示,生成中可以随时点「停止」。';
    sseHead(res);
    let closedDemo = false;
    req.on('close', () => { closedDemo = true; });
    const ev = [chunk(model, { role: 'assistant', content: '' })];
    if (model === 'mock-demo-reasoner') (think.match(/.{1,3}/gsu) || []).forEach((p) => ev.push(chunk(model, { reasoning_content: p, content: null })));
    (text.match(/.{1,3}/gsu) || []).forEach((p) => ev.push(chunk(model, { content: p })));
    ev.push(chunk(model, {}, 'stop'));
    if (usageOn) ev.push({ id: 'chatcmpl-mock', object: 'chat.completion.chunk', created: 1, model, choices: [],
      usage: usage(count * 12, text.length, model === 'mock-demo-reasoner' ? think.length : 0) });
    ev.push('data: [DONE]\n\n');
    for (const item of ev) {
      if (closedDemo) return;
      await writeEvents(res, [item], 150);
    }
    res.end();
    return;
  }

  // 流式
  sseHead(res);
  let closed = false;
  req.on('close', () => { closed = true; });
  const events = [': keep-alive\n\n', chunk(model, { role: 'assistant', content: '' })];
  if (model === 'mock-reasoner' || model === 'mock-slow') {
    for (const part of ['先想', '一想。\n', '再想一想。']) events.push(chunk(model, { reasoning_content: part, content: null }));
  }
  if (model === 'mock-tools') {
    events.push(chunk(model, { tool_calls: [{ index: 0, id: 'call_1', type: 'function', function: { name: 'get_', arguments: '' } }] }));
    events.push(chunk(model, { tool_calls: [{ index: 0, function: { name: 'weather', arguments: '{"city":' } }] }));
    events.push(chunk(model, { tool_calls: [{ index: 0, function: { arguments: '"北京"}' } }] }));
    events.push(chunk(model, {}, 'tool_calls'));
  } else if (model === 'mock-stream-error') {
    events.push(chunk(model, { content: '部分' }));
    events.push({ error: { message: 'Content Exists Risk', type: 'content_filter' } });
  } else {
    // 回答拆成多段
    const text = model === 'mock-slow' ? answer + '\n' + 'eftool 是一个鸿蒙工具库,ef_ai 提供流式对话能力。'.repeat(12) : answer;
    const parts = text.match(/.{1,4}/gsu) || [text];
    parts.forEach((p) => events.push(chunk(model, { content: p })));
    if (model !== 'mock-drop') events.push(chunk(model, {}, 'stop'));
  }
  if (model === 'mock-drop') {
    await writeEvents(res, events.slice(0, 4));
    res.socket.destroy();
    return;
  }
  if (usageOn) {
    events.push({ id: 'chatcmpl-mock', object: 'chat.completion.chunk', created: 1, model, choices: [], usage: usage(count * 10, 20, model === 'mock-reasoner' ? 8 : 0) });
  }
  events.push('data: [DONE]\n\n');
  const delay = model === 'mock-slow' ? 120 : 30;
  for (const item of events) {
    if (closed) return;
    await writeEvents(res, [item], delay);
  }
  res.end();
}

// ---------------- 真实 DeepSeek 转发 ----------------
async function relayDeepSeek(req, res, path) {
  const key = process.env.DEEPSEEK_API_KEY;
  if (!key) return sendJson(res, 500, { error: { message: '未设置环境变量 DEEPSEEK_API_KEY' } });
  const body = await readBody(req);
  const upstream = https.request({
    host: 'api.deepseek.com', path, method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${key}`, accept: req.headers['accept'] || '*/*', 'content-length': Buffer.byteLength(body) }
  }, (up) => {
    const headers = { 'content-type': up.headers['content-type'] || 'application/json' };
    res.writeHead(up.statusCode || 502, headers);
    up.pipe(res);
  });
  upstream.on('error', (e) => sendJson(res, 502, { error: { message: 'relay error: ' + e.message } }));
  req.on('close', () => { if (!res.writableEnded) upstream.destroy(); });
  upstream.end(body);
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);
  const p = url.pathname;
  console.log(new Date().toISOString(), req.method, req.url);
  try {
    if (p === '/sse/basic') return await sseBasic(res);
    if (p === '/sse/echo') return await sseEcho(req, res, url);
    if (p.startsWith('/sse/status/')) {
      const code = Number(p.split('/').pop()) || 500;
      return sendJson(res, code, { error: { message: `mock status ${code}` } });
    }
    if (p === '/sse/drop') return await sseDrop(res);
    if (p === '/sse/slow') return await sseSlow(req, res);
    if (p === '/sse/idle') return await sseIdle(req, res);
    if (p === '/stream/ndjson') return await ndjson(res);
    if (req.method === 'POST' && (p === '/v1/chat/completions' || p === '/chat/completions')) return await chatCompletions(req, res);
    if (req.method === 'POST' && p.startsWith('/relay/deepseek/')) return await relayDeepSeek(req, res, p.substring('/relay/deepseek'.length));
    sendJson(res, 404, { error: { message: 'not found: ' + p } });
  } catch (e) {
    console.error(e);
    if (!res.headersSent) sendJson(res, 500, { error: { message: String(e) } });
  }
});

server.listen(PORT, '0.0.0.0', () => {
  const ips = Object.values(os.networkInterfaces()).flat().filter((i) => i && i.family === 'IPv4' && !i.internal).map((i) => i.address);
  console.log(`eftool ai mock server listening on port ${PORT}`);
  ips.forEach((ip) => console.log(`  http://${ip}:${PORT}`));
});
