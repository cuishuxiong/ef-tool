/**
 * 3.1 AI 流式回归: ef_rcp 的 sse()/stream() 和 ef_ai,对应 tools/ai-mock/server.mjs(端口 18091)。
 * 结果同时输出到 hilog(tag: EFVERIFY),便于命令行抓取。
 */
import {
  EfRcp, EfRcpClientApi, efRcpConfig, EfRcpError, EfSseMessage, EfSseParser, EfRcpCancel
} from '@yunkss/ef_rcp';
import { EfAi, EfAiReply, EfAiResponse, EfAiMessage } from '@yunkss/ef_ai';
import { hilog } from '@kit.PerformanceAnalysisKit';

class SseResult {
  msgs: EfSseMessage[] = [];
  opens: number = 0;
  status: number = 0;
  closes: number = 0;
  error?: EfRcpError;
  cost: number = 0;
  timeout: boolean = false;
}

class EchoPayload {
  method?: string;
  headers?: Record<string, string>;
  query?: Record<string, string>;
  body?: string;
}

class StreamStat {
  deltas: number = 0;
  deltaText: string = '';
  reasoningText: string = '';
  dones: number = 0;
  errors: number = 0;
  doneReply?: EfAiReply;
  error?: EfRcpError;
}

export class AiRegression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${detail.slice(0, 200)}`;
    if (!ok) {
      AiRegression.failed++;
    }
    AiRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => setTimeout(resolve, ms));
  }

  private static brief(r: SseResult): string {
    return `msgs=${r.msgs.length} opens=${r.opens} status=${r.status} closes=${r.closes} err=${r.error?.code}:${r.error?.message} cost=${r.cost}`;
  }

  private static briefAi(res: EfAiResponse): string {
    return `content=${res.data?.content} reason=${res.data?.finishReason} err=${res.error?.code}:${res.error?.message}`;
  }

  /**
   * 执行一次 SSE 请求,收集结果;cancelAt>0 时在收到第 cancelAt 条消息后取消
   */
  private static runSse(api: EfRcpClientApi, param: efRcpConfig.streamParams, cancelAt: number = 0,
    limitMs: number = 15000): Promise<SseResult> {
    return new Promise<SseResult>((resolve) => {
      const r = new SseResult();
      const start = Date.now();
      let cancel: EfRcpCancel = () => {
      };
      let finished = false;
      const timer = setTimeout(() => {
        if (!finished) {
          finished = true;
          r.timeout = true;
          r.cost = Date.now() - start;
          cancel();
          resolve(r);
        }
      }, limitMs);
      cancel = api.sse(param, {
        onOpen: (status: number) => {
          r.opens++;
          r.status = status;
        },
        onMessage: (msg: EfSseMessage) => {
          r.msgs.push(msg);
          if (cancelAt > 0 && r.msgs.length === cancelAt) {
            cancel();
          }
        },
        onError: (err: EfRcpError) => {
          r.error = err;
        },
        onClose: () => {
          r.closes++;
          if (!finished) {
            finished = true;
            clearTimeout(timer);
            r.cost = Date.now() - start;
            //稍等一下,确认取消后不再有回调
            setTimeout(() => resolve(r), cancelAt > 0 ? 1000 : 50);
          }
        }
      });
    });
  }

  private static param(url: string): efRcpConfig.streamParams {
    const p = new efRcpConfig.streamParams();
    p.url = url;
    return p;
  }

  private static runStream(ai: EfAi, messages: string | EfAiMessage[], model: string, cancelAtDelta: number = 0,
    useWait: boolean = true): Promise<StreamStat> {
    return new Promise<StreamStat>((resolve) => {
      const s = new StreamStat();
      const task = ai.chatStream(messages, {
        onDelta: (t: string, full: string) => {
          s.deltas++;
          s.deltaText += t;
          if (cancelAtDelta > 0 && s.deltas === cancelAtDelta) {
            task.cancel();
          }
        },
        onReasoning: (t: string) => {
          s.reasoningText += t;
        },
        onDone: (reply: EfAiReply) => {
          s.dones++;
          s.doneReply = reply;
        },
        onError: (err: EfRcpError) => {
          s.errors++;
          s.error = err;
        }
      }, { model: model });
      task.wait().then(() => {
        //等一下确认没有多余回调
        setTimeout(() => resolve(s), 300);
      });
    });
  }

  static async run(baseURL: string): Promise<string> {
    AiRegression.lines = [];
    AiRegression.failed = 0;
    await AiRegression.runRcp(baseURL);
    await AiRegression.runAi(baseURL);
    const summary = `ai回归 ${AiRegression.failed === 0 ? '全部通过' : '失败' + AiRegression.failed + '项'} (${AiRegression.lines.length}项)`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + AiRegression.lines.join('\n');
  }

  /**
   * 真实 DeepSeek 联调(需要 Key)。Key 只由调用方从内存传入,这里不打印、不保存。
   * 覆盖:错误 Key 的 401 提示、chat、chatStream、deepseek-reasoner 思考回调、取消、多轮会话
   */
  static async runReal(apiKey: string): Promise<string> {
    AiRegression.lines = [];
    AiRegression.failed = 0;
    //1.错误 Key:应返回 401 和中文提示
    const bad = await EfAi.create({ apiKey: 'sk-invalid-for-test' }).chat('你好');
    AiRegression.check('real 401', bad.error?.code === 401 && !bad.data, `err=${bad.error?.code}:${bad.error?.message}`);
    const ai = EfAi.create({ apiKey: apiKey, maxTokens: 128 });
    //2.一次性对话
    const r1 = await ai.chat('用一句话介绍HarmonyOS,不超过30个字');
    AiRegression.check('real chat', !r1.error && (r1.data?.content.length ?? 0) > 0 && r1.data?.finishReason === 'stop' &&
      (r1.data?.usage?.totalTokens ?? 0) > 0,
      `model=${r1.data?.model} reason=${r1.data?.finishReason} tokens=${r1.data?.usage?.totalTokens} content=${r1.data?.content} err=${r1.error?.code}:${r1.error?.message}`);
    //3.流式对话
    const s1 = await AiRegression.runStream(ai, '从1数到20,用逗号分隔', 'deepseek-chat');
    AiRegression.check('real chatStream', s1.deltas > 1 && s1.dones === 1 && s1.errors === 0 &&
      s1.deltaText === s1.doneReply?.content && (s1.doneReply?.usage?.totalTokens ?? 0) > 0,
      `deltas=${s1.deltas} reason=${s1.doneReply?.finishReason} tokens=${s1.doneReply?.usage?.totalTokens} content=${s1.deltaText} err=${s1.error?.code}:${s1.error?.message}`);
    //4.思考模型:思考内容单独回调
    const reasoner = EfAi.create({ apiKey: apiKey, maxTokens: 2048 });
    const s2 = await AiRegression.runStream(reasoner, '9.11和9.9哪个大?只回答数字', 'deepseek-reasoner');
    AiRegression.check('real reasoner', s2.reasoningText.length > 0 && s2.deltaText.length > 0 && s2.dones === 1 &&
      s2.errors === 0 && s2.doneReply?.reasoning === s2.reasoningText,
      `reasoning=${s2.reasoningText.length}字 reasonTokens=${s2.doneReply?.usage?.reasoningTokens} reason=${s2.doneReply?.finishReason} content=${s2.deltaText} err=${s2.error?.code}:${s2.error?.message}`);
    //5.取消:收到第3段后取消,onDone 的 finishReason 为 cancel,不回调 onError
    const s3 = await AiRegression.runStream(ai, '写一篇300字的散文', 'deepseek-chat', 3);
    AiRegression.check('real cancel', s3.deltas === 3 && s3.dones === 1 && s3.errors === 0 &&
      s3.doneReply?.finishReason === 'cancel', `deltas=${s3.deltas} reason=${s3.doneReply?.finishReason} err=${s3.error?.code}`);
    //6.多轮会话:第二轮能记住第一轮内容
    const session = ai.session({ system: '回答尽量简短' });
    await session.send('我叫小明,记住我的名字');
    const r2 = await session.send('我叫什么名字?');
    AiRegression.check('real session', (r2.data?.content ?? '').includes('小明') && session.getMessages().length === 5,
      `msgs=${session.getMessages().length} content=${r2.data?.content} err=${r2.error?.code}:${r2.error?.message}`);
    const summary = `ai真实 ${AiRegression.failed === 0 ? '全部通过' : '失败' + AiRegression.failed + '项'} (${AiRegression.lines.length}项)`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + AiRegression.lines.join('\n');
  }

  private static async runRcp(baseURL: string): Promise<void> {
    //0.解析器单元测试:逐字符送入,覆盖 \r\n 被拆开
    const parsed: EfSseMessage[] = [];
    const parser = new EfSseParser((m: EfSseMessage) => parsed.push(m));
    const raw = '﻿: hi\r\nevent: e1\r\ndata: a\r\ndata: b\r\n\r\ndata: c\rid: 9\r\rdata\n\ndata: tail';
    for (let i = 0; i < raw.length; i++) {
      parser.feed(raw.charAt(i));
    }
    parser.end();
    AiRegression.check('parser 逐字符', parsed.length === 4 && parsed[0].event === 'e1' && parsed[0].data === 'a\nb' &&
      parsed[1].data === 'c' && parsed[1].id === '9' && parsed[2].data === '' && parsed[3].data === 'tail',
      JSON.stringify(parsed));

    const api = new EfRcpClientApi(EfRcp.newInstance().setBaseURL(baseURL)
      .addCommonHeaders({ 'x-common': 'c1' }).enableLogInterceptor().create());

    //1.SSE 规范:多行data、event/id/retry、心跳、\r\n、汉字拆分、[DONE]
    const basic = await AiRegression.runSse(api, AiRegression.param('/sse/basic'));
    const m = basic.msgs;
    AiRegression.check('sse basic', !basic.error && basic.opens === 1 && basic.closes === 1 && basic.status === 200 &&
      m.length === 4 && m[0].event === 'greet' && m[0].id === '1' && m[0].data === '第一行\n第二行' &&
      m[1].event === 'message' && m[1].retry === 3000 && m[1].json<Record<string, number>>()?.['a'] === 1 &&
      m[1].id === '1' && m[2].data === 'no-space' && m[3].data === '汉字拆分测试',
      AiRegression.brief(basic) + ' ' + JSON.stringify(m));

    //2.POST + JSON + token + 公共头
    efRcpConfig.token.tokenValue = 'tk-1';
    const post = AiRegression.param('/sse/echo');
    const q: Record<string, Object> = { 'q': '你好', 'n': 1 };
    post.query = q;
    const echo = await AiRegression.runSse(api, post);
    const ep = echo.msgs.length > 0 ? echo.msgs[0].json<EchoPayload>() : undefined;
    AiRegression.check('sse POST JSON+token+公共头', !echo.error && ep?.method === 'POST' &&
      ep?.body === '{"q":"你好","n":1}' && ep?.headers?.['authorization'] === 'tk-1' &&
      ep?.headers?.['x-common'] === 'c1' && ep?.headers?.['accept'] === 'text/event-stream' &&
      (ep?.headers?.['content-type'] ?? '').includes('application/json'), AiRegression.brief(echo) + JSON.stringify(ep));

    //3.GET + 参数,不带token
    const get = AiRegression.param('/sse/echo');
    get.method = 'GET';
    const gq: Record<string, Object> = { 'a': 'x y' };
    get.query = gq;
    get.withToken = false;
    const gecho = await AiRegression.runSse(api, get);
    const gp = gecho.msgs.length > 0 ? gecho.msgs[0].json<EchoPayload>() : undefined;
    AiRegression.check('sse GET 参数+withToken=false', gp?.method === 'GET' && gp?.query?.['a'] === 'x y' &&
      gp?.headers?.['authorization'] === undefined, JSON.stringify(gp));
    efRcpConfig.token.tokenValue = '';

    //4.非2xx走onError,code为HTTP状态码
    const codes: number[] = [401, 429, 500];
    for (const code of codes) {
      const r = await AiRegression.runSse(api, AiRegression.param('/sse/status/' + code));
      AiRegression.check(`sse ${code}->onError`, r.error?.code === code && r.msgs.length === 0 && r.opens === 0 &&
        r.closes === 1 && (r.error?.message ?? '').includes('mock status'), AiRegression.brief(r));
    }

    //5.中途断开
    const drop = await AiRegression.runSse(api, AiRegression.param('/sse/drop'));
    AiRegression.check('sse 中途断开->onError', drop.msgs.length === 1 && drop.msgs[0].data === 'before-drop' &&
      drop.error !== undefined && drop.closes === 1, AiRegression.brief(drop));

    //6.取消
    const slow = await AiRegression.runSse(api, AiRegression.param('/sse/slow'), 2);
    AiRegression.check('sse 取消', slow.error === undefined && slow.closes === 1 && slow.msgs.length === 2 &&
      slow.cost < 3000, AiRegression.brief(slow));

    //7.空闲超时
    const idle = AiRegression.param('/sse/idle');
    idle.idleTimeout = 1500;
    const idleRes = await AiRegression.runSse(api, idle);
    AiRegression.check('sse 空闲超时', idleRes.msgs.length === 1 && idleRes.error !== undefined && !idleRes.timeout &&
      idleRes.cost < 8000, AiRegression.brief(idleRes));

    //8.原始流
    const streamText = await new Promise<string>((resolve) => {
      let text = '';
      let bytes = 0;
      api.stream(AiRegression.param('/stream/ndjson'), {
        onData: (chunk: ArrayBuffer) => {
          bytes += chunk.byteLength;
        },
        onText: (t: string) => {
          text += t;
        },
        onError: (err: EfRcpError) => {
          text += 'ERR' + err.code;
        },
        onClose: () => resolve(`${bytes}|${text}`)
      });
    });
    AiRegression.check('stream 原始分块', streamText ===
      '63|{"n":1,"t":"你好"}\n{"n":2,"t":"世界"}\n{"n":3,"t":"结束"}\n', streamText);

    //9.原有post接口不受影响
    const old = await api.get<Object>({ url: '/sse/status/404', loading: false });
    AiRegression.check('旧接口 get 404', old.error?.code === 404 && old.statusCode === 404, JSON.stringify(old.error));
  }

  private static async runAi(baseURL: string): Promise<void> {
    //1.没有Key
    const noKey = await EfAi.create({}).chat('你好');
    AiRegression.check('ai 未传apiKey提示', (noKey.error?.message ?? '').includes('apiKey'), AiRegression.briefAi(noKey));

    //2.一次性对话
    const ai = EfAi.create({ apiKey: 'sk-mock', baseURL: baseURL + '/v1/', model: 'mock-chat', debug: true });
    const chat = await ai.chat('你好');
    AiRegression.check('ai chat', (chat.data?.content ?? '').startsWith('收到1条消息') &&
      chat.data?.usage?.totalTokens === 30 && chat.data?.finishReason === 'stop', AiRegression.briefAi(chat));
    const reasoner = await ai.chat([{ role: 'system', content: 's' }, { role: 'user', content: 'u' }],
      { model: 'mock-reasoner' });
    AiRegression.check('ai chat reasoning', reasoner.data?.reasoning === '先想一想。\n再想一想。' &&
      (reasoner.data?.content ?? '').startsWith('收到2条消息') && reasoner.data?.usage?.reasoningTokens === 8,
      AiRegression.briefAi(reasoner));

    //3.流式对话 + 思考内容 + 用量
    const s = await AiRegression.runStream(EfAi.get(), '讲个故事', 'mock-reasoner');
    AiRegression.check('ai chatStream', s.errors === 0 && s.dones === 1 && s.deltas > 1 &&
      s.deltaText === s.doneReply?.content && s.deltaText.startsWith('收到1条消息') &&
      s.reasoningText === '先想一想。\n再想一想。' && s.doneReply?.reasoning === s.reasoningText &&
      s.doneReply?.usage?.reasoningTokens === 8 && s.doneReply?.finishReason === 'stop',
      `deltas=${s.deltas} text=${s.deltaText} r=${s.reasoningText} err=${s.error?.message}`);

    //4.错误码翻译
    const bad = EfAi.create({ apiKey: 'sk-bad', baseURL: baseURL + '/v1', model: 'mock-chat' });
    const r401 = await bad.chat('hi');
    AiRegression.check('ai chat 401', r401.error?.code === 401 && (r401.error?.message ?? '').includes('apiKey') &&
      (r401.error?.message ?? '').includes('Authentication Fails'), AiRegression.briefAi(r401));
    const s401 = await AiRegression.runStream(bad, 'hi', 'mock-chat');
    AiRegression.check('ai stream 401', s401.errors === 1 && s401.dones === 0 && s401.error?.code === 401,
      `${s401.error?.code}:${s401.error?.message}`);
    const s429 = await AiRegression.runStream(ai, 'hi', 'mock-429');
    AiRegression.check('ai stream 429', s429.error?.code === 429 && (s429.error?.message ?? '').includes('太频繁'),
      `${s429.error?.code}:${s429.error?.message}`);
    const r500 = await ai.chat('hi', { model: 'mock-500' });
    AiRegression.check('ai chat 500', r500.error?.code === 500 && (r500.error?.message ?? '').includes('暂时不可用'),
      AiRegression.briefAi(r500));
    const r400 = await ai.chat('hi', { model: 'mock-400' });
    AiRegression.check('ai chat 400', r400.error?.code === 400 && (r400.error?.message ?? '').includes('Model Not Exist'),
      AiRegression.briefAi(r400));

    //5.中途断开、流中错误
    const drop = await AiRegression.runStream(ai, 'hi', 'mock-drop');
    AiRegression.check('ai stream 中途断开', drop.errors === 1 && drop.dones === 0 &&
      (drop.error?.message ?? '').includes('中途断开'), `${drop.error?.code}:${drop.error?.message}`);
    const se = await AiRegression.runStream(ai, 'hi', 'mock-stream-error');
    AiRegression.check('ai stream 流中错误', se.errors === 1 && (se.error?.message ?? '').includes('Content Exists Risk'),
      `${se.error?.code}:${se.error?.message}`);

    //6.取消
    const c = await AiRegression.runStream(ai, 'hi', 'mock-slow', 2);
    AiRegression.check('ai stream 取消', c.errors === 0 && c.dones === 1 && c.doneReply?.finishReason === 'cancel' &&
      c.deltas === 2 && c.doneReply?.content === c.deltaText, `deltas=${c.deltas} reason=${c.doneReply?.finishReason}`);

    //7.函数调用(只返回不执行)
    const t = await AiRegression.runStream(ai, '北京天气', 'mock-tools');
    const call = t.doneReply?.toolCalls[0];
    AiRegression.check('ai stream tool_calls', t.errors === 0 && t.doneReply?.toolCalls.length === 1 &&
      call?.id === 'call_1' && call?.function.name === 'get_weather' && call?.function.arguments === '{"city":"北京"}' &&
      t.doneReply?.finishReason === 'tool_calls', JSON.stringify(t.doneReply?.toolCalls));
    const tool = EfAi.tool('get_weather', '查询天气', {
      'type': 'object', 'properties': { 'city': { 'type': 'string' } as Record<string, Object> } as Record<string, Object>
    });
    const tc = await ai.chat('北京天气', { model: 'mock-tools', tools: [tool] });
    AiRegression.check('ai chat tool_calls', tc.data?.toolCalls[0]?.function.name === 'get_weather' &&
      tc.data?.finishReason === 'tool_calls', JSON.stringify(tc.data?.toolCalls));

    //8.多轮会话:maxRounds=2
    const session = ai.session({ system: '你是助手', maxRounds: 2 });
    await session.send('第1问');
    await session.send('第2问');
    await session.send('第3问');
    const r4 = await session.send('第4问');
    AiRegression.check('ai session maxRounds', (r4.data?.content ?? '').startsWith('收到6条消息') &&
      session.getMessages().length === 5 && session.getMessages()[1].content === '第3问',
      `${r4.data?.content} len=${session.getMessages().length}`);
    const stream5 = await new Promise<string>((resolve) => {
      session.sendStream('第5问', {
        onDone: (reply: EfAiReply) => resolve(reply.content),
        onError: (err: EfRcpError) => resolve('ERR' + err.message)
      });
    });
    AiRegression.check('ai session sendStream', stream5.startsWith('收到6条消息') && session.getMessages().length === 5 &&
      session.getMessages()[4].content === stream5, stream5);
    //忙碌时再发
    const busyTask = session.sendStream('a', {});
    const busy = await session.send('b');
    busyTask.cancel();
    await busyTask.wait();
    AiRegression.check('ai session 忙碌提示', (busy.error?.message ?? '').includes('还没回复完'), AiRegression.briefAi(busy));

    //9.会话中的函数调用:回传结果后继续
    const ts = ai.session({ maxRounds: 5, options: { model: 'mock-tools' } });
    const first = await ts.send('北京天气');
    const id = first.data?.toolCalls[0]?.id ?? '';
    ts.addToolResult(id, '{"temp":20}');
    const next = await ts.send(undefined, { model: 'mock-chat' });
    AiRegression.check('ai session tool结果回传', id === 'call_1' &&
      (next.data?.content ?? '').startsWith('收到3条消息,最后一条:tool/{"temp":20}') &&
      ts.getMessages()[1].tool_calls?.[0]?.id === 'call_1', AiRegression.briefAi(next));
  }
}
