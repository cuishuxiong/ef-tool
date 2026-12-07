/**
 * ef_secure 回归用例,对应 tools/ef-secure-java(端口18093)。
 * 覆盖:握手、GCM/CBC加密请求响应、GET中文参数、表单、请求篡改、响应篡改、重放、本地过期/服务端失效自动重握手、
 * 错误公钥、业务异常、并发只握手一次、ArkTS↔Java国密对照表、TLCP参数校验。
 * 结果同时输出到 hilog(tag: EFVERIFY)。
 */
import { rcp } from '@kit.RemoteCommunicationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { EfRcp, EfRcpClientApi, EfRcpResponse } from '@yunkss/ef_rcp';
import { EfSecure, EfSecureInterceptor, EfTlcp, SecureCipher } from '@yunkss/ef_secure';
import { SM2Sync, SM3Sync, SM4Sync } from '@yunkss/eftool';
import { AppConfig } from './AppConfig';

/**
 * Java服务端地址(电脑局域网IP)
 */
const SECURE_URL: string = AppConfig.SECURE_URL;

/**
 * 对照表向量,与 tools/ef-secure-java SecureCryptoTest 完全一致
 */
const PLAIN: string = 'eftool国密对照 SM2/SM3/SM4 ✓';
const KEY_HEX: string = '0123456789abcdeffedcba9876543210';
const IV_HEX: string = '00112233445566778899aabbccddeeff';
const TEST_PRI: string = '3425a79fbdc27ed37aec19ea64167f1b9d76fea013ab0dcb5b825919ac2d9494';
const TEST_PUB: string =
  '044c109d3b699e90046ce19c13a47e74aed396582fa44a042eaec1aee0ad3081d3cad99e49f8fe6986c5c784ac6ac7c8cc7c5dd13e3d1da866832ee297400c74be';

interface ApiResult {
  code?: number;
  msg?: string;
  data?: Record<string, Object>;
}

interface PubKeyResult {
  code?: number;
  data?: string;
}

/**
 * 篡改/抓包拦截器:放在EfSecure拦截器之后,看到的是加密后的请求
 */
class TamperInterceptor implements rcp.Interceptor {
  /**
   * '' | 'request' 篡改请求密文 | 'response' 篡改响应密文 | 'capture' 记录加密请求
   */
  static mode: string = '';
  static capturedUrl: string = '';
  static capturedMethod: string = '';
  static capturedHeaders: rcp.RequestHeaders = {};
  static capturedContent: string = '';

  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    const req = context.request;
    const sealed = !!req.headers && req.headers['x-ef-sign'] !== undefined;
    const mode = sealed ? TamperInterceptor.mode : '';
    if (mode) {
      TamperInterceptor.mode = '';
    }
    if (mode === 'request' && typeof req.content === 'string') {
      const text = req.content as string;
      req.content = (text.charAt(0) === 'A' ? 'B' : 'A') + text.substring(1);
    }
    if (mode === 'capture') {
      TamperInterceptor.capturedUrl = req.url.href;
      TamperInterceptor.capturedMethod = req.method;
      const headers: rcp.RequestHeaders = {};
      Object.entries(req.headers ?? {}).forEach((row) => {
        headers[row[0]] = row[1];
      });
      TamperInterceptor.capturedHeaders = headers;
      TamperInterceptor.capturedContent = typeof req.content === 'string' ? req.content as string : '';
    }
    const response = await next.handle(context);
    if (mode === 'response') {
      return new TamperedResponse(response);
    }
    return response;
  }
}

/**
 * 响应密文被改掉一个字符
 */
class TamperedResponse implements rcp.Response {
  readonly request: rcp.Request;
  readonly statusCode: number;
  readonly headers: rcp.ResponseHeaders;
  private readonly text: string;

  constructor(origin: rcp.Response) {
    this.request = origin.request;
    this.statusCode = origin.statusCode;
    this.headers = origin.headers;
    const text = origin.toString() ?? '';
    this.text = text.length > 0 ? (text.charAt(0) === 'A' ? 'B' : 'A') + text.substring(1) : 'AAAA';
  }

  toString(): string | null {
    return this.text;
  }

  toJSON(): object | null {
    return null;
  }
}

export class SecureRegression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${detail.slice(0, 200)}`;
    if (!ok) {
      SecureRegression.failed++;
    }
    SecureRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static brief<E>(res: EfRcpResponse<E>): string {
    return `status=${res.statusCode} data=${JSON.stringify(res.data)} err=${res.error ? res.error.code + ':' + res.error.message : ''}`;
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(resolve, ms);
    });
  }

  /**
   * 创建一个带加密通道的独立rcp实例
   */
  private static api(secure: EfSecureInterceptor, withTamper: boolean = false): EfRcpClientApi {
    const interceptors: rcp.Interceptor[] = withTamper ? [secure, new TamperInterceptor()] : [secure];
    const instance = EfRcp.newInstance().setBaseURL(SECURE_URL).addCustomInterceptors(interceptors).create();
    return new EfRcpClientApi(instance);
  }

  static async run(): Promise<string> {
    SecureRegression.lines = [];
    SecureRegression.failed = 0;
    SecureRegression.vectors();
    try {
      await SecureRegression.channel();
    } catch (e) {
      SecureRegression.check('通道用例异常', false, `${(e as Error).message} ${(e as Error).stack}`);
    }
    await SecureRegression.tlcp();
    const summary = `secure回归: ${SecureRegression.lines.length - SecureRegression.failed}/${SecureRegression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + SecureRegression.lines.join('\n');
  }

  /**
   * ArkTS↔Java 国密对照表:同一明文和密钥,两边结果一致
   */
  private static vectors(): void {
    const key = SecureCipher.fromHex(KEY_HEX);
    try {
      const sm3 = SecureCipher.sm3(PLAIN);
      SecureRegression.check('对照表 SM3', sm3 === '55ac1eb663f8f2323d39a9f943c10728c593de40037353ef9da29f3260416e32' &&
        SM3Sync.digest(PLAIN, 'hex') === sm3, sm3);
      const hmac = SecureCipher.hmacSM3(key, PLAIN);
      SecureRegression.check('对照表 HMAC-SM3', hmac === '13e35f8a543ecb7ffa4d69273f98111197c7dced41ecd442db9d9683c932b408', hmac);
      const ecb = SM4Sync.encodeECB(PLAIN, KEY_HEX, 'hex', 'hex');
      SecureRegression.check('对照表 SM4-ECB', ecb ===
        '13bffcb30096e881b15a0abd4a74f3bf5bd4f6a9d36a13802e9e1dafe6aa5e9c2946569cd7c92015ed779b839f24d343', ecb);
      const cbc = SM4Sync.encodeCBC(PLAIN, KEY_HEX, IV_HEX, 'hex', 'hex');
      SecureRegression.check('对照表 SM4-CBC', cbc ===
        '853de093a8b32a1e76e87a6562d5c465bcc11f389bdef078298d11215c48063b0cdbe95aa568eaa70e67764c4e0826ff', cbc);
      const gcm = SecureCipher.fromUtf8(SecureCipher.sm4Decrypt('SM4-GCM', key, SecureCipher.fromBase64(
        'wSY7jgX6O7J9henXLHROIw1yls4v7LM8zhO+Yu/25xb++9PJGKYWWawDuF7EQ1ABuhgdpEtx/Z+WLWhGZnQ=')));
      SecureRegression.check('对照表 SM4-GCM解密Java密文', gcm === PLAIN, gcm);
      const sm2Cipher = '04b9dc7372f5ab827e0f0dd21ae224c6525f623936ee178513190d332ffbed667e6c8a7fadfe49a9b112c3dc6746c273f55797bdf0472a01689f9bc949b09a2a0333c1799fe361ff76408307a3f7e700c10b463127047d991c583c7f5bc339e5137e3d8df7d16880e1104a64da1acd25cf9303dc304a0869bb9067ce3882f94e530bb4';
      const sm2 = SM2Sync.decode(sm2Cipher, SM2Sync.convertSM2PriKey(TEST_PRI), 'hex', 'hex', true);
      SecureRegression.check('对照表 SM2解密Java密文', sm2 === PLAIN, sm2);
      const der = SecureCipher.normalizeSM2PubKey(TEST_PUB);
      const roundTrip = SM2Sync.decode(SecureCipher.sm2Encrypt('k', der), SM2Sync.convertSM2PriKey(TEST_PRI), 'hex', 'hex',
        true);
      SecureRegression.check('公钥格式 04/128位/DER/base64 均可识别', der.startsWith('30') &&
        SecureCipher.normalizeSM2PubKey(TEST_PUB.substring(2)) === der &&
        SecureCipher.normalizeSM2PubKey(SecureCipher.toBase64(SecureCipher.fromHex(der))) === der && roundTrip === 'k',
        der.slice(0, 20));
      SecureRegression.check('无法识别的公钥返回空', SecureCipher.normalizeSM2PubKey('abc') === '');
    } catch (e) {
      SecureRegression.check('对照表异常', false, (e as Error).message);
    }
  }

  /**
   * 加密通道全流程,需要先启动 tools/ef-secure-java
   */
  private static async channel(): Promise<void> {
    //0.获取服务端公钥(演示接口;生产环境请把公钥内置在App中)
    const plainApi = new EfRcpClientApi(EfRcp.newInstance().setBaseURL(SECURE_URL).create());
    const pk = await plainApi.get<PubKeyResult>({ url: '/public/demo/pubKey', loading: false });
    const serverPubKey = pk.data?.data ?? '';
    SecureRegression.check('获取服务端公钥(排除路径明文)', serverPubKey.startsWith('04') && serverPubKey.length === 130,
      SecureRegression.brief(pk));

    //1.握手 + GCM加密POST
    const gcm = EfSecure.interceptor({ serverPubKey: serverPubKey, excludes: ['/public/'], debug: true });
    const api = SecureRegression.api(gcm, true);
    const echo = await api.post<ApiResult>({ url: '/api/echo', query: { name: '张三', amount: 100.5 }, loading: false });
    const body = echo.data?.data?.body as Record<string, Object> | undefined;
    SecureRegression.check('握手+SM4-GCM加密POST', !echo.error && body?.name === '张三' && body?.amount === 100.5 &&
      gcm.info().handshakeCount === 1 && gcm.info().sessionId.length === 32, SecureRegression.brief(echo));
    SecureRegression.check('服务端拿到的是原始content-type', echo.data?.data?.contentType === 'application/json',
      String(echo.data?.data?.contentType));

    //2.GET + 中文URL参数
    const user = await api.get<ApiResult>({ url: '/api/user/7', params: { 'name': '张三 李' } as Record<string, Object>, loading: false });
    SecureRegression.check('GET中文参数签名一致', !user.error && user.data?.data?.name === '张三 李' && user.data?.data?.id === 7,
      SecureRegression.brief(user));

    //3.普通表单
    const form = await api.postForm<ApiResult>({ url: '/api/form', query: { username: '李四', age: 20 }, loading: false });
    SecureRegression.check('普通表单加密', !form.error && form.data?.data?.username === '李四' && form.data?.data?.age === 20,
      SecureRegression.brief(form));

    //4.排除路径不加密
    const hello = await api.get<PubKeyResult>({ url: '/public/hello', loading: false });
    SecureRegression.check('excludes路径原样请求', !hello.error && hello.data?.data === 'hello ef_secure',
      SecureRegression.brief(hello));

    //5.篡改请求密文 -> 服务端拒绝
    TamperInterceptor.mode = 'request';
    const tampered = await api.post<ApiResult>({ url: '/api/echo', query: { pay: 1 }, loading: false });
    SecureRegression.check('篡改请求被拒(403 EF_BAD_SIGN)', tampered.error?.code === 403 &&
      (tampered.error?.message ?? '').includes('篡改'), SecureRegression.brief(tampered));

    //6.篡改响应密文 -> 客户端验签失败
    TamperInterceptor.mode = 'response';
    const badResp = await api.get<ApiResult>({ url: '/api/user/1', loading: false });
    SecureRegression.check('篡改响应被客户端拒绝(13004)', badResp.error?.code === 13004 && badResp.data === undefined,
      SecureRegression.brief(badResp));

    //7.重放:抓取一次正常请求后原样重发
    TamperInterceptor.mode = 'capture';
    const first = await api.post<ApiResult>({ url: '/api/echo', query: { order: 'A001' }, loading: false });
    const replaySession = rcp.createSession();
    const replay = await replaySession.fetch(new rcp.Request(TamperInterceptor.capturedUrl,
      TamperInterceptor.capturedMethod, TamperInterceptor.capturedHeaders, TamperInterceptor.capturedContent));
    replaySession.close();
    SecureRegression.check('重放被拒(403 EF_REPLAY)', !first.error && replay.statusCode === 403 &&
      replay.headers['x-ef-error'] === 'EF_REPLAY', `first=${SecureRegression.brief(first)} replay=${replay.statusCode} ${replay.toString()}`);

    //8.业务异常/404 也是加密返回,按HTTP状态码给出error
    const err = await api.get<ApiResult>({ url: '/api/error', loading: false });
    const notFound = await api.get<ApiResult>({ url: '/api/not-exists', loading: false });
    SecureRegression.check('业务异常加密返回500/404', err.error?.code === 500 && err.statusCode === 500 &&
      notFound.error?.code === 404, `${SecureRegression.brief(err)} | ${SecureRegression.brief(notFound)}`);

    //9.服务端会话失效(模拟重启) -> 自动重新握手并重试
    const before = gcm.info().handshakeCount;
    await plainApi.post<ApiResult>({ url: '/public/demo/expireSessions', loading: false });
    const afterExpire = await api.get<ApiResult>({ url: '/api/user/9', loading: false });
    SecureRegression.check('服务端会话失效自动重握手', !afterExpire.error && afterExpire.data?.data?.id === 9 &&
      gcm.info().handshakeCount === before + 1, `${SecureRegression.brief(afterExpire)} hs=${gcm.info().handshakeCount}`);

    //10.本地会话到期 -> 自动重新握手(CBC模式)
    const cbc = EfSecure.interceptor({ serverPubKey: serverPubKey, mode: 'SM4-CBC', ttl: 2000 });
    const cbcApi = SecureRegression.api(cbc);
    const c1 = await cbcApi.post<ApiResult>({ url: '/api/echo', query: { mode: 'cbc' }, loading: false });
    await SecureRegression.sleep(2500);
    const c2 = await cbcApi.post<ApiResult>({ url: '/api/echo', query: { mode: 'cbc2' }, loading: false });
    const c2Body = c2.data?.data?.body as Record<string, Object> | undefined;
    SecureRegression.check('SM4-CBC + 会话过期自动重握手', !c1.error && !c2.error && c2Body?.mode === 'cbc2' &&
      cbc.info().handshakeCount === 2, `${SecureRegression.brief(c2)} hs=${cbc.info().handshakeCount}`);

    //11.并发请求只握手一次
    const concurrent = EfSecure.interceptor({ serverPubKey: serverPubKey });
    const cApi = SecureRegression.api(concurrent);
    const tasks: Promise<EfRcpResponse<ApiResult>>[] = [];
    for (let i = 0; i < 5; i++) {
      tasks.push(cApi.get<ApiResult>({ url: `/api/user/${i}`, loading: false }));
    }
    const all = await Promise.all(tasks);
    SecureRegression.check('并发5个请求只握手一次', all.every((r) => !r.error) && concurrent.info().handshakeCount === 1,
      `hs=${concurrent.info().handshakeCount} ${all.map((r) => r.error?.message ?? 'ok').join(',')}`);

    //12.公钥不匹配 -> 中文错误
    const wrong = EfSecure.interceptor({ serverPubKey: TEST_PUB });
    const wrongRes = await SecureRegression.api(wrong).get<ApiResult>({ url: '/api/user/1', loading: false });
    SecureRegression.check('公钥不匹配握手失败(13003)', wrongRes.error?.code === 13003 &&
      (wrongRes.error?.message ?? '').includes('serverPubKey'), SecureRegression.brief(wrongRes));

    //13.公钥格式错误 -> 中文错误
    const bad = EfSecure.interceptor({ serverPubKey: 'xyz' });
    const badRes = await SecureRegression.api(bad).get<ApiResult>({ url: '/api/user/1', loading: false });
    SecureRegression.check('公钥格式错误(13001)', badRes.error?.code === 13001, SecureRegression.brief(badRes));

    //14.reset后重新握手
    gcm.reset();
    const afterReset = await api.get<ApiResult>({ url: '/api/user/3', loading: false });
    SecureRegression.check('reset后自动重新握手', !afterReset.error && gcm.info().sessionId.length === 32,
      SecureRegression.brief(afterReset));
  }

  /**
   * TLCP:参数校验(真机TLCP联调见 docs/TLCP测试部署方案.md)
   */
  private static async tlcp(): Promise<void> {
    const res = await EfTlcp.request<Object>({
      url: `${AppConfig.TLCP_HOST}:24443/`, caPath: '', clientCert: { certPath: '', keyPath: '' },
      clientEncCert: { certPath: '', keyPath: '' }
    });
    const expectCode = deviceInfo.sdkApiVersion >= 20 ? 13011 : 13010;
    SecureRegression.check(`TLCP参数校验(API${deviceInfo.sdkApiVersion})`, res.error?.code === expectCode,
      `${res.error?.code}:${res.error?.message}`);
  }
}
