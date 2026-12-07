/**
 * ef_socket 1.0.0 回归。结果输出到 hilog(tag: EFVERIFY)
 * 需先启动 node tools/ws-mock/server.mjs (端口18092),平板与电脑同一局域网
 */
import { EfSocket, EfSocketError, EfSocketMessage, EfSocketState } from '@yunkss/ef_socket';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConfig } from './AppConfig';

interface ChatMsg {
  type: string;
  text: string;
}

interface PushMsg {
  type: string;
  seq: number;
}

interface InfoMsg {
  type: string;
  authorization: string;
  protocol: string;
  custom: string;
  query: Record<string, string>;
}

export class SocketRegression {
  /**
   * ws mock 地址(tools/ws-mock/server.mjs)
   */
  static readonly WS_URL: string = AppConfig.WS_HOST;
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} socket ${name} ${ok ? '' : detail.slice(0, 200)}`;
    if (!ok) {
      SocketRegression.failed++;
    }
    SocketRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(resolve, ms);
    });
  }

  /**
   * 等待条件成立
   */
  private static async waitFor(cond: () => boolean, timeout: number): Promise<boolean> {
    const start = Date.now();
    while (Date.now() - start < timeout) {
      if (cond()) {
        return true;
      }
      await SocketRegression.sleep(50);
    }
    return cond();
  }

  static async run(): Promise<string> {
    SocketRegression.lines = [];
    SocketRegression.failed = 0;
    const base = SocketRegression.WS_URL;
    hilog.info(0x0000, 'EFVERIFY', 'socket回归开始 api=%{public}d', EfSocket.apiVersion());

    // 1. 一行创建+连接,状态 connecting -> open
    const ws = EfSocket.create({ url: base + '/echo', log: true });
    const states: EfSocketState[] = [];
    ws.onState((s) => {
      states.push(s);
    });
    const msgs: EfSocketMessage[] = [];
    ws.onMessage((m) => {
      msgs.push(m);
    });
    const r1 = await ws.connect();
    SocketRegression.check('一行connect', r1.data === true && ws.isOpen() && states.join(',') === 'connecting,open',
      `${JSON.stringify(r1)} ${states.join(',')}`);
    SocketRegression.check('心跳方式按API自动选择',
      ws.heartbeatMode() === (EfSocket.apiVersion() >= 21 ? 'system' : 'app'), ws.heartbeatMode());

    // 2. 文本回显
    const s1 = await ws.send('hello');
    let ok = await SocketRegression.waitFor(() => msgs.some((m) => m.text === 'hello' && !m.isBinary), 3000);
    SocketRegression.check('文本回显', s1.data === 'sent' && ok, JSON.stringify(s1));

    // 3. JSON自动解析 + 按type分发
    let chat: ChatMsg | undefined = undefined;
    ws.on<ChatMsg>('chat', (data) => {
      chat = data;
    });
    const chatBody: ChatMsg = { type: 'chat', text: '你好' };
    await ws.send(chatBody);
    ok = await SocketRegression.waitFor(() => chat !== undefined, 3000);
    SocketRegression.check('JSON解析+on(type)分发', ok && (chat as ChatMsg | undefined)?.text === '你好', JSON.stringify(chat));

    // 4. 服务端按type推送
    const news: PushMsg[] = [];
    const offNews = ws.on<PushMsg>('news', (data) => {
      news.push(data);
    });
    let alerts = 0;
    ws.on<PushMsg>('alert', () => {
      alerts++;
    });
    await ws.send(`{"cmd":"push","types":["news","alert","news"]}`);
    ok = await SocketRegression.waitFor(() => news.length === 2 && alerts === 1, 3000);
    SocketRegression.check('服务端按type推送', ok && news[0].seq === 0 && news[1].seq === 2,
      `news=${JSON.stringify(news)} alerts=${alerts}`);
    offNews();
    await ws.send(`{"cmd":"push","types":["news"]}`);
    await SocketRegression.sleep(500);
    SocketRegression.check('取消订阅后不再收到', news.length === 2, `news=${news.length}`);

    // 5. 二进制收发
    const bins: ArrayBuffer[] = [];
    ws.onBinary((buf) => {
      bins.push(buf);
    });
    const s2 = await ws.send(new Uint8Array([1, 2, 3, 250]));
    await ws.send(`{"cmd":"bin","size":70000}`);
    ok = await SocketRegression.waitFor(() => bins.length >= 2, 5000);
    const b0 = bins.length > 0 ? new Uint8Array(bins[0]) : new Uint8Array(0);
    const b1 = bins.length > 1 ? new Uint8Array(bins[1]) : new Uint8Array(0);
    SocketRegression.check('二进制收发', s2.data === 'sent' && ok && b0.length === 4 && b0[3] === 250 &&
      b1.length === 70000 && b1[69999] === 69999 % 256 && msgs.some((m) => m.isBinary && m.text === undefined),
      `bins=${bins.length} len0=${b0.length} len1=${b1.length}`);

    // 6. 服务端主动断开 -> 自动重连 + 离线队列按序补发
    states.length = 0;
    msgs.length = 0;
    const errors: EfSocketError[] = [];
    const offErr = ws.onError((e) => {
      errors.push(e);
    });
    await ws.send('{"cmd":"kick"}');
    ok = await SocketRegression.waitFor(() => ws.state === 'reconnecting', 3000);
    const q1 = await ws.send('q1');
    const q2 = await ws.send('q2');
    const qBody: Record<string, Object> = { 'type': 'q', 'n': 3 };
    const q3 = await ws.send(qBody);
    const queued = q1.data === 'queued' && q2.data === 'queued' && q3.data === 'queued';
    SocketRegression.check('服务端断开后进入重连+消息入队', ok && queued && errors.length > 0,
      `state=${ws.state} q=${q1.data},${q2.data},${q3.data} err=${errors.length > 0 ? errors[0].message : ''}`);
    ok = await SocketRegression.waitFor(() => ws.isOpen(), 6000);
    await SocketRegression.waitFor(() => msgs.length >= 3, 3000);
    const order = msgs.map((m) => m.text).join('|');
    SocketRegression.check('自动重连+队列按序补发', ok && ws.queueSize() === 0 && order === 'q1|q2|{"type":"q","n":3}',
      `state=${states.join(',')} order=${order}`);
    hilog.info(0x0000, 'EFVERIFY', 'socket 断开提示: %{public}s', errors.length > 0 ? errors[0].message : '');
    offErr();

    // 7. 直接断TCP(无关闭帧)也能重连
    states.length = 0;
    await ws.send('{"cmd":"drop"}');
    ok = await SocketRegression.waitFor(() => states.includes('reconnecting') && ws.isOpen(), 8000);
    SocketRegression.check('TCP被断开后重连', ok, states.join(','));

    // 8. 主动close不重连,close后send返回中文错误
    ws.close();
    await SocketRegression.sleep(2500);
    const s3 = await ws.send('after close');
    SocketRegression.check('主动close后不重连', ws.state === 'closed' &&
      s3.error?.code === EfSocketError.NOT_CONNECTED, `state=${ws.state} err=${s3.error?.message}`);
    hilog.info(0x0000, 'EFVERIFY', 'socket close后send提示: %{public}s', s3.error?.message ?? '');

    // 9. 请求头/token/子协议
    const auth = EfSocket.create({
      name: 'auth', url: base + '/auth?room=1', token: 'Bearer ef-token', protocol: 'ef.v1',
      headers: { 'x-ef-client': 'ef_socket' }
    });
    let info: InfoMsg | undefined = undefined;
    auth.on<InfoMsg>('info', (data) => {
      info = data;
    });
    const r2 = await auth.connect();
    await auth.send('{"cmd":"info"}');
    ok = await SocketRegression.waitFor(() => info !== undefined, 3000);
    const i = info as InfoMsg | undefined;
    SocketRegression.check('请求头+token+子协议', r2.data === true && ok && i?.authorization === 'Bearer ef-token' &&
      i?.protocol === 'ef.v1' && i?.custom === 'ef_socket' && i?.query['room'] === '1', JSON.stringify(info));
    auth.close();

    // 10. token错误被拒绝时返回中文错误
    const bad = EfSocket.create({ name: 'bad', url: base + '/auth', token: 'wrong', reconnect: { enable: false } });
    const r3 = await bad.connect();
    SocketRegression.check('握手被拒返回error', r3.error !== undefined && bad.state === 'closed',
      `${JSON.stringify(r3)} state=${bad.state}`);
    hilog.info(0x0000, 'EFVERIFY', 'socket 握手被拒提示: %{public}s', r3.error?.message ?? '');

    // 11. 多连接按名字区分
    const a = EfSocket.create({ name: 'a', url: base + '/echo' });
    const b = EfSocket.create({ name: 'b', url: base + '/echo' });
    const gotA: string[] = [];
    const gotB: string[] = [];
    a.onMessage((m) => {
      gotA.push(m.text ?? '');
    });
    b.onMessage((m) => {
      gotB.push(m.text ?? '');
    });
    await Promise.all([a.connect(), b.connect()]);
    await a.send('from-a');
    await b.send('from-b');
    ok = await SocketRegression.waitFor(() => gotA.length === 1 && gotB.length === 1, 3000);
    SocketRegression.check('多连接按名字区分', ok && gotA[0] === 'from-a' && gotB[0] === 'from-b' &&
      EfSocket.get('a') === a && EfSocket.get('b') === b, `a=${gotA} b=${gotB}`);
    // 同名再次create会关闭旧连接
    const a2 = EfSocket.create({ name: 'a', url: base + '/echo' });
    SocketRegression.check('同名create替换旧连接', a.state === 'closed' && EfSocket.get('a') === a2, a.state);
    EfSocket.closeAll();

    // 12. 应用层心跳:服务端不回心跳 -> 判定断线并重连
    const silent = EfSocket.create({
      name: 'silent', url: base + '/silent', log: true,
      heartbeat: { mode: 'app', interval: 1000, timeout: 1000 }
    });
    const silentErr: EfSocketError[] = [];
    silent.onError((e) => {
      silentErr.push(e);
    });
    const silentStates: EfSocketState[] = [];
    silent.onState((s) => {
      silentStates.push(s);
    });
    await silent.connect();
    ok = await SocketRegression.waitFor(() => silentErr.some((e) => e.code === EfSocketError.HEARTBEAT_TIMEOUT), 5000);
    SocketRegression.check('应用层心跳超时判定断线', ok && silent.heartbeatMode() === 'app',
      `states=${silentStates.join(',')} errs=${silentErr.map((e) => e.code).join(',')}`);
    ok = await SocketRegression.waitFor(() => silentStates.filter((s) => s === 'open').length >= 2, 6000);
    SocketRegression.check('心跳超时后自动重连', ok, silentStates.join(','));
    silent.close();

    // 13. 应用层心跳:服务端正常回 pong 时不断线,且 pong 不分发给业务
    const alive = EfSocket.create({ name: 'alive', url: base + '/echo', heartbeat: { mode: 'app', interval: 800, timeout: 600 } });
    const aliveMsgs: string[] = [];
    alive.onMessage((m) => {
      aliveMsgs.push(m.text ?? '');
    });
    const aliveStates: EfSocketState[] = [];
    alive.onState((s) => {
      aliveStates.push(s);
    });
    await alive.connect();
    await SocketRegression.sleep(3500);
    SocketRegression.check('心跳正常不断线且pong被过滤', alive.isOpen() && aliveStates.join(',') === 'connecting,open' &&
      aliveMsgs.length === 0, `states=${aliveStates.join(',')} msgs=${aliveMsgs.join('|')}`);
    alive.close();

    // 14. 系统心跳(API21+):服务端不回Pong帧 -> 系统断开 -> 自动重连
    if (EfSocket.apiVersion() >= 21) {
      const noPong = EfSocket.create({
        name: 'nopong', url: base + '/nopong', log: true,
        heartbeat: { mode: 'system', interval: 1000, timeout: 1000 }
      });
      const npStates: EfSocketState[] = [];
      noPong.onState((s) => {
        npStates.push(s);
      });
      const npErr: string[] = [];
      noPong.onError((e) => {
        npErr.push(e.message);
      });
      await noPong.connect();
      ok = await SocketRegression.waitFor(() => npStates.includes('reconnecting'), 8000);
      SocketRegression.check('系统心跳超时判定断线', ok && noPong.heartbeatMode() === 'system',
        `states=${npStates.join(',')} err=${npErr.join('|')}`);
      hilog.info(0x0000, 'EFVERIFY', 'socket 系统心跳断开提示: %{public}s', npErr.length > 0 ? npErr[0] : '');
      noPong.close();
    } else {
      SocketRegression.check('系统心跳(API<21跳过)', true);
    }

    // 15. 离线队列上限 + 重连次数用尽
    const dead = EfSocket.create({
      name: 'dead', url: `ws://${AppConfig.LAN_HOST}:18099/none`, connectTimeout: 2000,
      reconnect: { maxRetries: 2, delay: 200 }, queue: { max: 2 }
    });
    const deadErr: EfSocketError[] = [];
    dead.onError((e) => {
      deadErr.push(e);
    });
    const r4 = await dead.connect();
    const d1 = await dead.send('1');
    const d2 = await dead.send('2');
    const d3 = await dead.send('3');
    SocketRegression.check('连不上返回error', r4.error !== undefined, JSON.stringify(r4));
    SocketRegression.check('离线队列上限', d1.data === 'queued' && d2.data === 'queued' &&
      d3.error?.code === EfSocketError.QUEUE_FULL, `${d1.data} ${d2.data} ${d3.error?.message}`);
    ok = await SocketRegression.waitFor(() => deadErr.some((e) => e.code === EfSocketError.RECONNECT_EXHAUSTED), 10000);
    SocketRegression.check('重连次数用尽后停止', ok && dead.state === 'closed',
      `state=${dead.state} errs=${deadErr.map((e) => e.code).join(',')}`);
    hilog.info(0x0000, 'EFVERIFY', 'socket 重连用尽提示: %{public}s',
      deadErr.find((e) => e.code === EfSocketError.RECONNECT_EXHAUSTED)?.message ?? '');
    dead.close();

    // 16. url格式错误
    const wrong = EfSocket.create({ name: 'wrong', url: `http://${AppConfig.LAN_HOST}:18092/echo` });
    const r5 = await wrong.connect();
    SocketRegression.check('url格式错误', r5.error?.code === EfSocketError.INVALID_PARAM, JSON.stringify(r5));
    hilog.info(0x0000, 'EFVERIFY', 'socket url错误提示: %{public}s', r5.error?.message ?? '');
    wrong.close();

    const summary = `socket回归完成: ${SocketRegression.lines.length - SocketRegression.failed}/${SocketRegression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + SocketRegression.lines.join('\n');
  }

  /**
   * 断网重连手工测试:建立连接后保持,关开Wi-Fi观察hilog
   * 断网期间每2秒send一条,网络恢复后应按序补发
   */
  private static netSocket?: EfSocket;
  private static netTimer: number = -1;

  static startNetTest(): string {
    SocketRegression.stopNetTest();
    const ws = EfSocket.create({ name: 'net', url: SocketRegression.WS_URL + '/echo', log: true });
    SocketRegression.netSocket = ws;
    ws.onState((s, prev) => {
      hilog.info(0x0000, 'EFVERIFY', 'socket net state %{public}s -> %{public}s retry=%{public}d queue=%{public}d',
        prev, s, ws.retryCount(), ws.queueSize());
    });
    ws.onError((e) => {
      hilog.info(0x0000, 'EFVERIFY', 'socket net error %{public}d %{public}s', e.code, e.message);
    });
    ws.onMessage((m) => {
      hilog.info(0x0000, 'EFVERIFY', 'socket net recv %{public}s', m.text ?? '');
    });
    ws.connect();
    let seq = 0;
    SocketRegression.netTimer = setInterval(async () => {
      seq++;
      const r = await ws.send(`net-${seq}`);
      hilog.info(0x0000, 'EFVERIFY', 'socket net send net-%{public}d %{public}s', seq, r.data ?? r.error?.message ?? '');
    }, 2000);
    return '断网重连测试已开始,关开Wi-Fi后查看hilog(EFVERIFY)';
  }

  static stopNetTest(): string {
    if (SocketRegression.netTimer !== -1) {
      clearInterval(SocketRegression.netTimer);
      SocketRegression.netTimer = -1;
    }
    SocketRegression.netSocket?.close();
    SocketRegression.netSocket = undefined;
    return '断网重连测试已停止';
  }
}
