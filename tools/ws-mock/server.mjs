/**
 * ef_socket 本地 WebSocket 模拟服务(零依赖,Node 18+)
 * 用于 ef_socket 的联调和 DevVerify "socket回归"。
 *
 * 启动: node tools/ws-mock/server.mjs [--port 18092]
 * 平板与电脑需在同一局域网,示例应用地址在 entry/src/main/ets/common/AppConfig.ets 的 WS_URL 中配置。
 *
 * 路径:
 *   /echo    原样回显文本和二进制;'ping' 回 'pong',{"type":"ping"} 回 {"type":"pong"}
 *            文本 JSON 指令:
 *              {"cmd":"push","types":["news","chat"]}  按 type 依次推送 {"type":x,"seq":i}
 *              {"cmd":"kick"}                          服务端发送关闭帧主动断开(code 4000)
 *              {"cmd":"drop"}                          直接销毁 TCP,不发关闭帧
 *              {"cmd":"bin","size":1024}               推送 size 字节的二进制(第 i 字节为 i%256)
 *              {"cmd":"info"}                          回复本次连接的请求头/子协议/url 参数
 *   /silent  不回复应用层心跳 'ping'(用于应用层心跳超时测试),协议层 Ping 仍回 Pong
 *   /nopong  不回复协议层 Ping 帧(用于系统心跳 pingInterval/pongTimeout 测试),其余同 /echo
 *   /auth    要求请求头 authorization: Bearer ef-token 且子协议 ef.v1,否则返回 401 拒绝握手
 *   /demo    演示页(SocketPage)使用,同 /echo,另外:
 *              连上后推送 {"type":"notice","text":"欢迎..."}
 *              收到 {"type":"chat","text":x} 时以服务端身份回复 {"type":"chat","from":"server","text":"收到「x」"}
 *   所有路径通用的演示指令:
 *              {"cmd":"notice","text":"..."}           推送一条 {"type":"notice"} 通知
 *              {"cmd":"mute","ms":20000}               ms 内不回复任何消息(含应用层 pong 和协议层 Pong),模拟心跳不回
 *              {"cmd":"pause","ms":8000}               主动断开当前连接,并在 ms 内拒绝该路径的新连接(返回 503),模拟服务端宕机
 *   GET /stats  返回连接统计 JSON
 */
import http from 'node:http';
import crypto from 'node:crypto';
import os from 'node:os';

const portArg = process.argv.indexOf('--port');
const PORT = portArg > 0 ? Number(process.argv[portArg + 1]) : 18092;
const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const stats = { connections: 0, open: 0, byPath: {}, received: 0 };
/** 各路径暂停服务截止时间(pause 指令) */
const pausedUntil = {};

function log(...args) {
  console.log(new Date().toISOString().slice(11, 23), ...args);
}

/** 编码一帧(服务端发出的帧不加掩码) */
function encodeFrame(opcode, payload) {
  const len = payload.length;
  let header;
  if (len < 126) {
    header = Buffer.alloc(2);
    header[1] = len;
  } else if (len < 65536) {
    header = Buffer.alloc(4);
    header[1] = 126;
    header.writeUInt16BE(len, 2);
  } else {
    header = Buffer.alloc(10);
    header[1] = 127;
    header.writeBigUInt64BE(BigInt(len), 2);
  }
  header[0] = 0x80 | opcode;
  return Buffer.concat([header, payload]);
}

/** 处理一个已升级的连接 */
function handleConnection(socket, req, url) {
  const path = url.pathname;
  const id = ++stats.connections;
  stats.open++;
  stats.byPath[path] = (stats.byPath[path] || 0) + 1;
  log(`#${id} open ${path}${url.search} from ${socket.remoteAddress}`);
  let buffer = Buffer.alloc(0);
  let fragments = [];
  let fragOpcode = 0;
  let closed = false;
  let mutedUntil = 0;
  const muted = () => Date.now() < mutedUntil;

  const sendText = (text) => !closed && socket.write(encodeFrame(0x1, Buffer.from(text, 'utf8')));
  const sendBinary = (buf) => !closed && socket.write(encodeFrame(0x2, buf));
  const sendClose = (code, reason) => {
    if (closed) return;
    const payload = Buffer.alloc(2 + Buffer.byteLength(reason));
    payload.writeUInt16BE(code, 0);
    payload.write(reason, 2);
    socket.write(encodeFrame(0x8, payload));
    closed = true;
    setTimeout(() => socket.end(), 100);
  };

  const onText = (text) => {
    stats.received++;
    if (muted()) {
      log(`#${id} muted, ignore ${text.slice(0, 40)}`);
      return;
    }
    if (text === 'ping') {
      if (path !== '/silent') sendText('pong');
      return;
    }
    let json = null;
    try { json = JSON.parse(text); } catch { /* 普通文本 */ }
    if (json && json.type === 'ping') {
      if (path !== '/silent') sendText(JSON.stringify({ type: 'pong' }));
      return;
    }
    if (json && json.cmd) {
      switch (json.cmd) {
        case 'push':
          (json.types || []).forEach((t, i) => sendText(JSON.stringify({ type: t, seq: i, from: 'server' })));
          return;
        case 'kick':
          log(`#${id} kick`);
          sendClose(4000, 'kicked by server');
          return;
        case 'drop':
          log(`#${id} drop`);
          closed = true;
          socket.destroy();
          return;
        case 'bin': {
          const size = Number(json.size) || 16;
          const buf = Buffer.alloc(size);
          for (let i = 0; i < size; i++) buf[i] = i % 256;
          sendBinary(buf);
          return;
        }
        case 'notice':
          sendText(JSON.stringify({ type: 'notice', text: json.text || '这是一条服务端通知' }));
          return;
        case 'mute':
          mutedUntil = Date.now() + (Number(json.ms) || 20000);
          log(`#${id} mute ${json.ms}ms`);
          return;
        case 'pause':
          pausedUntil[path] = Date.now() + (Number(json.ms) || 8000);
          log(`pause ${path} ${json.ms}ms`);
          sendClose(4001, 'server paused');
          return;
        case 'info':
          sendText(JSON.stringify({
            type: 'info', path, query: Object.fromEntries(url.searchParams),
            authorization: req.headers['authorization'] || '', protocol: req.headers['sec-websocket-protocol'] || '',
            custom: req.headers['x-ef-client'] || ''
          }));
          return;
      }
    }
    if (path === '/demo' && json && json.type === 'chat') {
      setTimeout(() => sendText(JSON.stringify({ type: 'chat', from: 'server', text: `收到「${json.text}」` })), 300);
      return;
    }
    sendText(text);
  };

  const onFrame = (fin, opcode, payload) => {
    if (opcode === 0x8) {
      const code = payload.length >= 2 ? payload.readUInt16BE(0) : 1005;
      log(`#${id} client close code=${code} ${payload.slice(2).toString()}`);
      if (!closed) {
        socket.write(encodeFrame(0x8, payload.slice(0, 2)));
        closed = true;
      }
      socket.end();
      return;
    }
    if (opcode === 0x9) {
      if (path === '/nopong' || muted()) {
        log(`#${id} ping ignored`);
      } else {
        socket.write(encodeFrame(0xA, payload));
      }
      return;
    }
    if (opcode === 0xA) return;
    if (opcode !== 0) {
      fragOpcode = opcode;
      fragments = [];
    }
    fragments.push(payload);
    if (!fin) return;
    const data = Buffer.concat(fragments);
    fragments = [];
    if (fragOpcode === 0x1) {
      onText(data.toString('utf8'));
    } else if (fragOpcode === 0x2) {
      stats.received++;
      log(`#${id} binary ${data.length} bytes`);
      sendBinary(data);
    }
  };

  if (path === '/demo') {
    sendText(JSON.stringify({ type: 'notice', text: `欢迎连接 ef_socket 演示服务(连接 #${id})` }));
  }
  socket.on('data', (chunk) => {
    buffer = Buffer.concat([buffer, chunk]);
    while (buffer.length >= 2) {
      const fin = (buffer[0] & 0x80) !== 0;
      const opcode = buffer[0] & 0x0f;
      const masked = (buffer[1] & 0x80) !== 0;
      let len = buffer[1] & 0x7f;
      let offset = 2;
      if (len === 126) {
        if (buffer.length < 4) return;
        len = buffer.readUInt16BE(2);
        offset = 4;
      } else if (len === 127) {
        if (buffer.length < 10) return;
        len = Number(buffer.readBigUInt64BE(2));
        offset = 10;
      }
      const maskLen = masked ? 4 : 0;
      if (buffer.length < offset + maskLen + len) return;
      const mask = masked ? buffer.slice(offset, offset + 4) : null;
      const payload = Buffer.from(buffer.slice(offset + maskLen, offset + maskLen + len));
      if (mask) {
        for (let i = 0; i < payload.length; i++) payload[i] ^= mask[i % 4];
      }
      buffer = buffer.slice(offset + maskLen + len);
      onFrame(fin, opcode, payload);
    }
  });
  socket.on('close', () => {
    stats.open--;
    log(`#${id} closed`);
  });
  socket.on('error', (e) => log(`#${id} error ${e.code}`));
}

const server = http.createServer((req, res) => {
  if (req.url.startsWith('/stats')) {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify(stats));
    return;
  }
  res.writeHead(426, { 'content-type': 'text/plain; charset=utf-8' });
  res.end('请使用 WebSocket 连接');
});

server.on('upgrade', (req, socket) => {
  const url = new URL(req.url, 'http://localhost');
  const key = req.headers['sec-websocket-key'];
  const known = ['/echo', '/silent', '/nopong', '/auth', '/demo'];
  if (!key || !known.includes(url.pathname)) {
    socket.end('HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n');
    return;
  }
  if (Date.now() < (pausedUntil[url.pathname] || 0)) {
    log(`reject ${url.pathname} (paused)`);
    socket.end('HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\n\r\n');
    return;
  }
  const protocol = req.headers['sec-websocket-protocol'];
  if (url.pathname === '/auth') {
    const ok = req.headers['authorization'] === 'Bearer ef-token' && (protocol || '').split(',').map((p) => p.trim()).includes('ef.v1');
    if (!ok) {
      log(`reject /auth authorization=${req.headers['authorization']} protocol=${protocol}`);
      socket.end('HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\n\r\n');
      return;
    }
  }
  const accept = crypto.createHash('sha1').update(key + GUID).digest('base64');
  const lines = ['HTTP/1.1 101 Switching Protocols', 'Upgrade: websocket', 'Connection: Upgrade', `Sec-WebSocket-Accept: ${accept}`];
  if (protocol) lines.push(`Sec-WebSocket-Protocol: ${protocol.split(',')[0].trim()}`);
  socket.write(lines.join('\r\n') + '\r\n\r\n');
  socket.setNoDelay(true);
  handleConnection(socket, req, url);
});

server.listen(PORT, '0.0.0.0', () => {
  const ips = Object.values(os.networkInterfaces()).flat().filter((n) => n && n.family === 'IPv4' && !n.internal).map((n) => n.address);
  log(`ef_socket ws-mock listening on ${PORT}: ${ips.map((ip) => `ws://${ip}:${PORT}`).join(' ')}`);
});
