/**
 Copyright 2026 csx - @yunkss/ef_secure

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import { rcp } from '@kit.RemoteCommunicationKit';
import { JSON, url } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { EfRcpError } from '@yunkss/ef_rcp';
import { efSecureConfig } from './efSecureConfig';
import { SecureConst } from './SecureConst';
import { SecureCipher } from './SecureCipher';
import { SecureResponse } from './SecureResponse';

/**
 * 握手请求体
 */
interface HandshakeBody {
  /**
   * 协议版本
   */
  v: string;
  /**
   * 加密模式
   */
  mode: string;
  /**
   * SM2(C1C3C2,04开头)加密后的会话密钥,16进制
   */
  key: string;
  /**
   * 随机数,参与握手响应签名
   */
  nonce: string;
}

/**
 * 握手响应体
 */
interface HandshakeResult {
  code?: number;
  msg?: string;
  sessionId?: string;
  expiresIn?: number;
  serverTime?: number;
  sign?: string;
}

/**
 * 服务端拒绝时的响应体
 */
interface RejectBody {
  code?: number;
  msg?: string;
}

/**
 * 一次握手得到的会话
 */
class SecureSession {
  /**
   * 会话ID
   */
  sessionId: string = '';
  /**
   * SM4加密密钥(16字节)
   */
  encKey: Uint8Array = new Uint8Array(0);
  /**
   * HMAC-SM3签名密钥(16字节)
   */
  macKey: Uint8Array = new Uint8Array(0);
  /**
   * 本地过期时间(毫秒)
   */
  expireAt: number = 0;
}

/**
 * 请求明文
 */
class PlainBody {
  /**
   * 明文字节
   */
  bytes: Uint8Array = new Uint8Array(0);
  /**
   * 原始content-type
   */
  contentType: string = '';
  /**
   * 不支持加密时的错误
   */
  error?: EfRcpError;
}

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfSecureInterceptor 国密加密通道拦截器,对业务代码透明:
 *  请求:SM4加密请求体 + timestamp + nonce + HMAC-SM3签名
 *  响应:HMAC-SM3验签 + SM4解密,交给 EfRcpClientApi 的就是明文
 *  会话:首次请求时用SM2握手下发会话密钥,到期或服务端提示失效时自动重新握手
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export class EfSecureInterceptor implements rcp.Interceptor {
  /**
   * 用户配置
   */
  private readonly options: efSecureConfig.secureOptions;
  /**
   * 加密模式
   */
  private readonly mode: efSecureConfig.secureMode;
  /**
   * 会话有效期(毫秒)
   */
  private readonly ttl: number;
  /**
   * 握手地址
   */
  private readonly handshakeUrl: string;
  /**
   * 握手地址的路径部分(用于排除)
   */
  private readonly handshakePath: string;
  /**
   * 不加密的路径前缀
   */
  private readonly excludes: string[];
  /**
   * 严格模式
   */
  private readonly strict: boolean;
  /**
   * 转换后的服务端公钥
   */
  private pubKey: string = '';
  /**
   * 当前会话
   */
  private session?: SecureSession;
  /**
   * 进行中的握手,并发请求共用一次握手
   */
  private pending?: Promise<SecureSession>;
  /**
   * 累计握手次数
   */
  private handshakeCount: number = 0;
  /**
   * 服务端时间 - 本机时间
   */
  private timeOffset: number = 0;
  /**
   * 会话失效后重试中的请求,只重试一次
   */
  private retryIds: Set<string> = new Set();

  /**
   * @param options 加密通道配置,详见efSecureConfig.secureOptions
   */
  constructor(options: efSecureConfig.secureOptions) {
    this.options = options;
    this.mode = options.mode === 'SM4-CBC' ? 'SM4-CBC' : 'SM4-GCM';
    this.ttl = options.ttl && options.ttl > 0 ? options.ttl : SecureConst.DEFAULT_TTL;
    this.handshakeUrl = options.handshakeUrl ? options.handshakeUrl : SecureConst.DEFAULT_HANDSHAKE_URL;
    this.handshakePath = EfSecureInterceptor.pathOfString(this.handshakeUrl);
    this.excludes = options.excludes ? options.excludes.filter((item) => !!item) : [];
    this.strict = options.strict !== false;
  }

  /**
   * 获取当前会话信息(不含密钥)
   * @returns 会话信息
   */
  info(): efSecureConfig.sessionInfo {
    return {
      sessionId: this.session ? this.session.sessionId : '',
      mode: this.mode,
      expireAt: this.session ? this.session.expireAt : 0,
      handshakeCount: this.handshakeCount,
      timeOffset: this.timeOffset
    };
  }

  /**
   * 清除当前会话,下次请求会重新握手(如退出登录、切换服务端时调用)
   */
  reset(): void {
    this.session = undefined;
  }

  /**
   * 拦截请求:加密签名 -> 发送 -> 验签解密
   * @param context 请求上下文
   * @param next 下一个处理器
   * @returns 解密后的响应
   */
  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    const request = context.request;
    //1.排除的地址(含握手地址)原样发送
    const path = request.url.pathname;
    if (this.isExcluded(path)) {
      return next.handle(context);
    }
    //2.读取明文请求体,不支持的类型直接返回错误
    const plain = EfSecureInterceptor.readContent(request);
    if (plain.error) {
      return Promise.reject(plain.error);
    }
    //3.保留原始请求头和请求体,会话失效重试时使用
    const originalHeaders = EfSecureInterceptor.copyHeaders(request.headers);
    const originalContent = request.content;
    try {
      //4.确保有可用会话,没有或已过期则握手
      const session = await this.ensureSession(context);
      //5.加密请求体并签名
      const nonce = this.seal(request, session, plain, path + request.url.search);
      //6.发送请求
      const response = await next.handle(context);
      //7.服务端提示会话失效(如服务端重启):重新握手后重试一次
      if (EfSecureInterceptor.header(response.headers, SecureConst.H_ERROR) === SecureConst.ERR_SESSION_INVALID &&
        !this.retryIds.has(request.id)) {
        this.log(`服务端会话已失效,重新握手后重试:${path}`);
        this.trace('retry', '服务端提示会话失效,自动重新握手并重试一次', path + request.url.search, {
          'status': String(response.statusCode),
          'error': SecureConst.ERR_SESSION_INVALID,
          'msg': EfSecureInterceptor.rejectMessage(response.toString() ?? '')
        });
        if (this.session === session) {
          this.session = undefined;
        }
        return await this.retry(context, originalHeaders, originalContent);
      }
      //8.验签并解密响应
      return this.open(response, session, nonce, path + request.url.search);
    } catch (e) {
      return Promise.reject(EfSecureInterceptor.toError(e as Object));
    } finally {
      this.retryIds.delete(request.id);
    }
  }

  /**
   * 是否为不加密的地址
   * @param path 请求路径
   */
  private isExcluded(path: string): boolean {
    if (path === this.handshakePath) {
      return true;
    }
    return this.excludes.some((prefix) => path.startsWith(prefix));
  }

  /**
   * 获取可用会话,过期则重新握手;并发请求只握手一次
   * @param context 请求上下文
   */
  private async ensureSession(context: rcp.RequestContext): Promise<SecureSession> {
    if (this.session && Date.now() < this.session.expireAt) {
      return this.session;
    }
    if (!this.pending) {
      this.pending = this.handshake(context).finally(() => {
        this.pending = undefined;
      });
    }
    return this.pending;
  }

  /**
   * SM2握手:生成会话密钥,用服务端公钥加密后发给服务端
   * @param context 请求上下文
   * @returns 新会话
   */
  private async handshake(context: rcp.RequestContext): Promise<SecureSession> {
    //1.校验并转换服务端公钥
    if (!this.pubKey) {
      this.pubKey = SecureCipher.normalizeSM2PubKey(this.options.serverPubKey ?? '');
      if (!this.pubKey) {
        throw new EfRcpError(SecureConst.CODE_CONFIG, 'ef_secure配置错误',
          'serverPubKey格式不正确,请在 EfSecure.interceptor({ serverPubKey }) 中填写服务端SM2公钥(04开头的130位16进制,ef-secure-java启动时会打印)');
      }
    }
    //2.生成32字节会话密钥:前16字节用于SM4加密,后16字节用于HMAC-SM3签名
    const secret = SecureCipher.randomBytes(32);
    const nonce = SecureCipher.randomHex(16);
    //3.SM2加密会话密钥(C1C3C2格式,与Java/BouncyCastle一致)
    let encrypted = '';
    try {
      encrypted = SecureCipher.sm2Encrypt(SecureCipher.toHex(secret), this.pubKey);
    } catch (e) {
      throw new EfRcpError(SecureConst.CODE_CONFIG, 'ef_secure配置错误',
        `使用serverPubKey加密失败:${(e as Error).message},请确认填写的是服务端的SM2公钥`);
    }
    const body: HandshakeBody = { v: SecureConst.VERSION, mode: this.mode, key: encrypted, nonce: nonce };
    //4.发送握手请求(握手地址自动排除,不会被再次加密)
    const handshakeUrl = this.resolveHandshakeUrl(context.request.url);
    const request = new rcp.Request(handshakeUrl, 'POST', { 'content-type': 'application/json' },
      JSON.stringify(body));
    let response: rcp.Response;
    try {
      response = await context.session.fetch(request);
    } catch (e) {
      const err = EfSecureInterceptor.toError(e as Object);
      throw new EfRcpError(SecureConst.CODE_HANDSHAKE, 'ef_secure握手失败',
        `握手请求发送失败(${err.code}:${err.message}),请检查握手地址 ${handshakeUrl} 能否访问`);
    }
    //5.解析握手结果
    const text = response.toString() ?? '';
    if (response.statusCode !== 200) {
      throw new EfRcpError(SecureConst.CODE_HANDSHAKE, 'ef_secure握手失败',
        `握手接口返回HTTP ${response.statusCode}:${EfSecureInterceptor.rejectMessage(text)},请确认服务端已部署ef-secure握手接口且公私钥匹配`);
    }
    let result: HandshakeResult;
    try {
      result = JSON.parse(text) as HandshakeResult;
    } catch (e) {
      throw new EfRcpError(SecureConst.CODE_HANDSHAKE, 'ef_secure握手失败', `握手接口返回的不是JSON:${text.slice(0, 100)}`);
    }
    if (result.code !== 0 || !result.sessionId) {
      throw new EfRcpError(SecureConst.CODE_HANDSHAKE, 'ef_secure握手失败', result.msg ?? '握手接口未返回sessionId');
    }
    //6.校验服务端签名:只有持有SM2私钥的服务端才能解出会话密钥并算出正确签名
    const macKey = secret.slice(16, 32);
    const expiresIn = result.expiresIn ?? 0;
    const serverTime = result.serverTime ?? 0;
    const signStr = `${result.sessionId}\n${expiresIn}\n${serverTime}\n${nonce}`;
    if (!SecureCipher.safeEquals(SecureCipher.hmacSM3(macKey, signStr), (result.sign ?? '').toLowerCase())) {
      throw new EfRcpError(SecureConst.CODE_HANDSHAKE, 'ef_secure握手失败',
        '握手签名校验失败:serverPubKey与服务端私钥不匹配,或握手响应被篡改');
    }
    //7.保存会话,有效期取本地ttl与服务端有效期中较小的
    this.timeOffset = serverTime > 0 ? serverTime - Date.now() : 0;
    let ttl = this.ttl;
    if (expiresIn > 0) {
      ttl = Math.min(ttl, expiresIn * 1000);
    }
    const session = new SecureSession();
    session.sessionId = result.sessionId;
    session.encKey = secret.slice(0, 16);
    session.macKey = macKey;
    session.expireAt = Date.now() + ttl - Math.min(SecureConst.EXPIRE_MARGIN, Math.floor(ttl / 10));
    this.session = session;
    this.handshakeCount++;
    this.log(`握手成功 sessionId=${session.sessionId} mode=${this.mode} ttl=${ttl}ms timeOffset=${this.timeOffset}ms`);
    this.trace('handshake', 'SM2握手成功,已建立会话', this.handshakePath, {
      'key': encrypted,
      'nonce': nonce,
      'sessionId': session.sessionId,
      'expiresIn': String(expiresIn),
      'serverTime': String(serverTime),
      'mode': this.mode
    });
    return session;
  }

  /**
   * 加密请求体、写入签名请求头
   * @param request 请求
   * @param session 会话
   * @param plain 明文
   * @param pathAndQuery 参与签名的路径和查询参数
   * @returns 本次请求的nonce(用于校验响应)
   */
  private seal(request: rcp.Request, session: SecureSession, plain: PlainBody, pathAndQuery: string): string {
    //1.时间戳按服务端时间校正,nonce为16字节随机数
    const timestamp = String(Date.now() + this.timeOffset);
    const nonce = SecureCipher.randomHex(16);
    //2.加密请求体(无请求体时不加密)
    let cipherText = '';
    if (plain.bytes.length > 0) {
      cipherText = SecureCipher.toBase64(SecureCipher.sm4Encrypt(this.mode, session.encKey, plain.bytes));
      request.content = cipherText;
    } else {
      request.content = undefined;
    }
    //3.拼接签名串并计算HMAC-SM3
    const method = request.method.toUpperCase();
    const signStr = `${method}\n${pathAndQuery}\n${timestamp}\n${nonce}\n${session.sessionId}\n${cipherText}`;
    const sign = SecureCipher.hmacSM3(session.macKey, signStr);
    //4.写入请求头,原content-type放到x-ef-content-type,服务端解密后还原
    const headers: rcp.RequestHeaders = {};
    if (request.headers) {
      Object.entries(request.headers).forEach((row) => {
        if (row[0].toLowerCase() !== 'content-type') {
          headers[row[0]] = row[1];
        }
      });
    }
    if (cipherText) {
      headers['content-type'] = SecureConst.CIPHER_CONTENT_TYPE;
      headers[SecureConst.H_CONTENT_TYPE] = plain.contentType ? plain.contentType : 'application/json';
    }
    headers[SecureConst.H_SESSION] = session.sessionId;
    headers[SecureConst.H_TIMESTAMP] = timestamp;
    headers[SecureConst.H_NONCE] = nonce;
    headers[SecureConst.H_SIGN] = sign;
    request.headers = headers;
    this.log(`加密请求 ${method} ${pathAndQuery} 签名串=${signStr.replace(/\n/g, '\\n').slice(0, 200)}`);
    this.trace('request', '请求已加密签名并发出', pathAndQuery, {
      'method': method,
      'plain': this.options.onTrace ? SecureCipher.fromUtf8(plain.bytes) : '',
      'body': cipherText,
      'sessionId': session.sessionId,
      'timestamp': timestamp,
      'nonce': nonce,
      'sign': sign,
      'signStr': signStr
    });
    return nonce;
  }

  /**
   * 校验响应签名并解密
   * @param response 服务端响应
   * @param session 会话
   * @param requestNonce 请求的nonce,响应签名会带上它,防止响应被替换
   * @param pathAndQuery 请求路径和查询参数(调试回调用)
   * @returns 解密后的响应
   */
  private open(response: rcp.Response, session: SecureSession, requestNonce: string, pathAndQuery: string): rcp.Response {
    const headers = response.headers;
    const text = response.toString() ?? '';
    //1.服务端拒绝(签名错误/重放/超时等):返回中文错误
    const errType = EfSecureInterceptor.header(headers, SecureConst.H_ERROR);
    if (errType) {
      this.trace('reject', '服务端拒绝了请求', pathAndQuery, {
        'status': String(response.statusCode),
        'error': errType,
        'msg': EfSecureInterceptor.rejectMessage(text)
      });
      throw new EfRcpError(response.statusCode, `ef_secure服务端拒绝(${errType})`,
        EfSecureInterceptor.rejectMessage(text));
    }
    //2.未加密的响应:错误状态码原样交给后续处理;2xx在严格模式下视为异常
    if (EfSecureInterceptor.header(headers, SecureConst.H_ENCRYPTED) !== '1') {
      if (this.strict && response.statusCode >= 200 && response.statusCode < 300) {
        throw new EfRcpError(SecureConst.CODE_RESPONSE_PLAIN, 'ef_secure响应未加密',
          '服务端返回了未加密的响应,请确认服务端EfSecureFilter已拦截该地址;如该地址本就不需要加密,请加入excludes');
      }
      return response;
    }
    //3.验签:状态码、时间戳、nonce、请求nonce、会话ID、密文
    const timestamp = EfSecureInterceptor.header(headers, SecureConst.H_TIMESTAMP);
    const nonce = EfSecureInterceptor.header(headers, SecureConst.H_NONCE);
    const sign = EfSecureInterceptor.header(headers, SecureConst.H_SIGN).toLowerCase();
    const cipherText = text.trim();
    const signStr = `${response.statusCode}\n${timestamp}\n${nonce}\n${requestNonce}\n${session.sessionId}\n${cipherText}`;
    if (!SecureCipher.safeEquals(SecureCipher.hmacSM3(session.macKey, signStr), sign)) {
      throw new EfRcpError(SecureConst.CODE_RESPONSE_SIGN, 'ef_secure响应验签失败', '响应签名不正确,数据可能在传输中被篡改,已丢弃该响应');
    }
    //4.解密响应体
    let body: ArrayBuffer | undefined = undefined;
    let plainText = '';
    if (cipherText.length > 0) {
      let bytes: Uint8Array;
      try {
        bytes = SecureCipher.sm4Decrypt(this.mode, session.encKey, SecureCipher.fromBase64(cipherText));
      } catch (e) {
        throw new EfRcpError(SecureConst.CODE_CRYPTO, 'ef_secure响应解密失败',
          `响应解密失败:${(e as Error).message},请确认客户端与服务端的mode一致`);
      }
      body = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      plainText = SecureCipher.fromUtf8(bytes);
    }
    //5.还原响应头:去掉协议头,content-type还原为原始类型
    const originType = EfSecureInterceptor.header(headers, SecureConst.H_CONTENT_TYPE);
    const plainHeaders: rcp.ResponseHeaders = {};
    Object.entries(headers).forEach((row) => {
      const key = row[0].toLowerCase();
      if (!key.startsWith('x-ef-') && key !== 'content-type' && key !== 'content-length') {
        plainHeaders[row[0]] = row[1];
      }
    });
    plainHeaders['content-type'] = originType ? originType : 'application/json';
    this.trace('response', '响应验签通过并已解密', pathAndQuery, {
      'status': String(response.statusCode),
      'body': cipherText,
      'timestamp': timestamp,
      'nonce': nonce,
      'sign': sign,
      'plain': plainText
    });
    return new SecureResponse(response, plainHeaders, body, plainText);
  }

  /**
   * 会话失效后,用原始明文请求重新发起一次(会再次经过本拦截器,自动握手加密)
   * @param context 请求上下文
   * @param headers 原始请求头
   * @param content 原始请求体
   */
  private async retry(context: rcp.RequestContext, headers: rcp.RequestHeaders,
    content?: rcp.RequestContent): Promise<rcp.Response> {
    const origin = context.request;
    const request = new rcp.Request(origin.url, origin.method, headers, content, origin.cookies, undefined,
      origin.configuration);
    this.retryIds.add(request.id);
    return context.session.fetch(request);
  }

  /**
   * 握手地址:绝对地址直接使用,相对地址拼接到当前请求的 协议://域名:端口 后
   * @param current 当前请求地址
   */
  private resolveHandshakeUrl(current: rcp.URL): string {
    if (this.handshakeUrl.startsWith('http://') || this.handshakeUrl.startsWith('https://')) {
      return this.handshakeUrl;
    }
    const path = this.handshakeUrl.startsWith('/') ? this.handshakeUrl : '/' + this.handshakeUrl;
    return current.origin + path;
  }

  /**
   * 调试回调,未设置onTrace时不做任何事;回调内的异常不影响请求
   */
  private trace(stage: efSecureConfig.traceStage, title: string, pathAndQuery: string,
    fields: Record<string, string>): void {
    if (!this.options.onTrace) {
      return;
    }
    try {
      this.options.onTrace({ stage: stage, title: title, url: pathAndQuery, fields: fields });
    } catch (e) {
      this.log(`onTrace回调异常:${(e as Error).message}`);
    }
  }

  /**
   * 打印调试日志
   */
  private log(msg: string): void {
    if (this.options.debug) {
      hilog.info(0xFF00, 'ef_secure', '%{public}s', msg);
    }
  }

  /**
   * 取地址中的路径部分
   * @param address 绝对或相对地址
   */
  private static pathOfString(address: string): string {
    let path = address;
    if (address.startsWith('http://') || address.startsWith('https://')) {
      try {
        path = url.URL.parseURL(address).pathname;
      } catch (e) {
        path = address;
      }
    }
    const index = path.indexOf('?');
    path = index >= 0 ? path.substring(0, index) : path;
    return path.startsWith('/') ? path : '/' + path;
  }

  /**
   * 读取请求体明文
   * @param request 请求
   * @returns 明文,不支持的类型带error
   */
  private static readContent(request: rcp.Request): PlainBody {
    const plain = new PlainBody();
    plain.contentType = EfSecureInterceptor.header(request.headers, 'content-type');
    const content = request.content;
    if (content === undefined || content === null) {
      return plain;
    }
    if (typeof content === 'string') {
      plain.bytes = SecureCipher.utf8(content as string);
      return plain;
    }
    if (content instanceof ArrayBuffer) {
      plain.bytes = new Uint8Array(content as ArrayBuffer);
      return plain;
    }
    if (content instanceof rcp.Form) {
      plain.bytes = SecureCipher.utf8(EfSecureInterceptor.formToString(content as rcp.Form));
      if (!plain.contentType) {
        plain.contentType = 'application/x-www-form-urlencoded';
      }
      return plain;
    }
    if (content instanceof rcp.MultipartForm || content instanceof rcp.UploadFromFile ||
      content instanceof rcp.UploadFromStream || typeof content === 'function') {
      plain.error = new EfRcpError(SecureConst.CODE_CONTENT, 'ef_secure不支持的请求体',
        `文件上传/multipart/流式请求体暂不支持加密,请把该地址加入 EfSecure.interceptor 的 excludes:${request.url.pathname}`);
      return plain;
    }
    plain.bytes = SecureCipher.utf8(JSON.stringify(content));
    return plain;
  }

  /**
   * 普通表单转为 a=1&b=2 格式
   */
  private static formToString(form: rcp.Form): string {
    const parts: string[] = [];
    Object.entries(form.fields).forEach((row) => {
      const values: Object[] = Array.isArray(row[1]) ? row[1] as Object[] : [row[1] as Object];
      values.forEach((value) => {
        parts.push(encodeURIComponent(row[0]) + '=' + encodeURIComponent(String(value)));
      });
    });
    return parts.join('&');
  }

  /**
   * 复制请求头
   */
  private static copyHeaders(headers?: rcp.RequestHeaders): rcp.RequestHeaders {
    const copy: rcp.RequestHeaders = {};
    if (headers) {
      Object.entries(headers).forEach((row) => {
        copy[row[0]] = row[1];
      });
    }
    return copy;
  }

  /**
   * 不区分大小写读取请求头/响应头
   */
  private static header(headers: rcp.RequestHeaders | rcp.ResponseHeaders | undefined, name: string): string {
    if (!headers) {
      return '';
    }
    const lower = name.toLowerCase();
    for (const entry of Object.entries(headers)) {
      if (entry[0].toLowerCase() === lower && entry[1] !== undefined && entry[1] !== null) {
        const value = entry[1] as string | string[];
        return Array.isArray(value) ? value.join(',') : value;
      }
    }
    return '';
  }

  /**
   * 解析服务端拒绝信息 {"code":xx,"msg":"中文提示"}
   */
  private static rejectMessage(text: string): string {
    try {
      const body = JSON.parse(text) as RejectBody;
      if (body && body.msg) {
        return body.msg;
      }
    } catch (e) {
      //非JSON直接返回原文
    }
    return text.slice(0, 200);
  }

  /**
   * 异常统一转换为EfRcpError
   */
  private static toError(e: Object): EfRcpError {
    if (e instanceof EfRcpError) {
      return e;
    }
    const b = e as BusinessError<Object>;
    if (b.code !== undefined) {
      return new EfRcpError(b.code, b.name ?? 'ef_secure请求异常', b.message ?? JSON.stringify(e));
    }
    return new EfRcpError(SecureConst.CODE_CRYPTO, 'ef_secure异常', (e as Error).message ?? JSON.stringify(e));
  }
}
