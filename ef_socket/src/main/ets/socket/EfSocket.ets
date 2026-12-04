/**
 Copyright 2026 csx - @yunkss/ef_socket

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

import { connection, webSocket } from '@kit.NetworkKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { ApplicationStateChangeCallback } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { EfContext } from '@yunkss/ef_core';
import { EfSocketError } from './EfSocketError';
import {
  efSocketConfig, EfSocketMessage, EfSocketResponse, EfSocketSendStatus, EfSocketState
} from './efSocketConfig';

/**
 * 可发送的数据类型:字符串原样发送,ArrayBuffer/Uint8Array按二进制发送,其余对象转为JSON发送
 */
export type EfSocketData = string | ArrayBuffer | Uint8Array | Object;

/**
 * 取消订阅的方法,调用即可取消
 */
export type EfSocketOff = () => void;

/**
 * 连接结果回调(connect的Promise)
 */
type ConnectWaiter = (res: EfSocketResponse<boolean>) => void;

/**
 * @Author csx
 * @DateTime 2026/12/04 10:00
 * @TODO EfSocket WebSocket长连接工具类,内置心跳、断线重连、离线队列、按type分发、多连接、前后台策略
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_socket
 */
export class EfSocket {
  /**
   * 所有连接,key为连接名称
   */
  private static sockets: Map<string, EfSocket> = new Map();
  /**
   * 是否已注册前后台监听
   */
  private static appStateRegistered: boolean = false;
  /**
   * 系统API版本,API21起系统支持pingInterval/pongTimeout
   */
  private static readonly SYSTEM_PING_API: number = 21;

  /**
   * 连接名称
   */
  readonly name: string;
  /**
   * 创建时的配置
   */
  private opts: efSocketConfig.options;
  /**
   * 当前token(可通过setToken更新,下次重连生效)
   */
  private token?: string;
  /**
   * 当前请求头(可通过setHeaders更新,下次重连生效)
   */
  private headers: Record<string, string> = {};

  /**
   * 心跳相关配置(已合并默认值)
   */
  private hbEnable: boolean = true;
  private hbInterval: number = 30000;
  private hbTimeout: number = 10000;
  private hbMode: 'system' | 'app' = 'app';
  private hbMessage: string = 'ping';
  private hbPong: string = 'pong';
  /**
   * 重连相关配置(已合并默认值)
   */
  private rcEnable: boolean = true;
  private rcMaxRetries: number = 10;
  private rcDelay: number = 1000;
  private rcMaxDelay: number = 30000;
  private rcOnNetwork: boolean = true;
  /**
   * 离线队列相关配置(已合并默认值)
   */
  private qEnable: boolean = true;
  private qMax: number = 100;

  /**
   * 系统WebSocket对象,每次连接都会重新创建
   */
  private ws?: webSocket.WebSocket;
  /**
   * 连接代数,每次创建/销毁连接都会+1,用于忽略旧连接的回调
   */
  private gen: number = 0;
  /**
   * 当前状态
   */
  private curState: EfSocketState = 'closed';
  /**
   * 用户是否希望保持连接(调用connect后为true,调用close后为false)
   */
  private wantOpen: boolean = false;
  /**
   * 是否因进入后台被暂停
   */
  private pausedByBackground: boolean = false;
  /**
   * 当前已重连次数
   */
  private retries: number = 0;
  /**
   * 各种定时器
   */
  private reconnectTimer: number = -1;
  private connectTimer: number = -1;
  private hbTimer: number = -1;
  private hbTimeoutTimer: number = -1;
  /**
   * 离线消息队列
   */
  private queue: Array<string | ArrayBuffer> = [];
  /**
   * 是否正在补发离线消息
   */
  private flushing: boolean = false;
  /**
   * 网络状态监听
   */
  private netCon?: connection.NetConnection;
  /**
   * 等待connect结果的回调
   */
  private connectWaiters: ConnectWaiter[] = [];
  /**
   * 各种监听
   */
  private stateListeners: Array<(state: EfSocketState, prev: EfSocketState) => void> = [];
  private messageListeners: Array<(msg: EfSocketMessage) => void> = [];
  private binaryListeners: Array<(data: ArrayBuffer) => void> = [];
  private errorListeners: Array<(err: EfSocketError) => void> = [];
  private typeListeners: Map<string, Array<(data: Object) => void>> = new Map();
  private logListeners: Array<(content: string) => void> = [];

  private constructor(options: efSocketConfig.options) {
    this.opts = options;
    this.name = options.name ?? 'default';
    this.token = options.token;
    if (options.headers) {
      this.headers = options.headers;
    }
    //合并心跳默认值
    let hb = options.heartbeat;
    if (hb) {
      this.hbEnable = hb.enable ?? true;
      this.hbInterval = hb.interval && hb.interval > 0 ? hb.interval : 30000;
      this.hbTimeout = hb.timeout && hb.timeout > 0 ? hb.timeout : 10000;
      if (hb.message !== undefined && hb.message !== null) {
        this.hbMessage = typeof hb.message === 'string' ? hb.message as string : JSON.stringify(hb.message);
      }
      this.hbPong = hb.pong ?? 'pong';
    }
    //根据运行时系统版本决定心跳方式:API21及以上可以用系统Ping/Pong帧
    let mode = hb?.mode ?? 'auto';
    if (mode === 'app' || EfSocket.apiVersion() < EfSocket.SYSTEM_PING_API) {
      this.hbMode = 'app';
    } else {
      this.hbMode = 'system';
    }
    //合并重连默认值
    let rc = options.reconnect;
    if (rc) {
      this.rcEnable = rc.enable ?? true;
      this.rcMaxRetries = rc.maxRetries ?? 10;
      this.rcDelay = rc.delay && rc.delay > 0 ? rc.delay : 1000;
      this.rcMaxDelay = rc.maxDelay && rc.maxDelay > 0 ? rc.maxDelay : 30000;
      this.rcOnNetwork = rc.onNetworkRestore ?? true;
    }
    //合并队列默认值
    let q = options.queue;
    if (q) {
      this.qEnable = q.enable ?? true;
      this.qMax = q.max && q.max > 0 ? q.max : 100;
    }
  }

  /**
   * 创建一个长连接(不会立即连接,调用connect()后才开始连接)
   * 默认开启心跳、断线重连、离线队列,只需要传url
   * 同名连接再次create会先关闭旧连接
   * @param options 连接配置,详见efSocketConfig.options,只有url必填
   * @returns EfSocket实例
   */
  static create(options: efSocketConfig.options): EfSocket {
    let name = options.name ?? 'default';
    //同名的旧连接先关闭,避免页面重复进入时连接越来越多
    let old = EfSocket.sockets.get(name);
    if (old) {
      old.log(`同名连接[${name}]已存在,关闭旧连接后重新创建`);
      old.close(1000, 'replaced');
    }
    let socket = new EfSocket(options);
    EfSocket.sockets.set(name, socket);
    //注册前后台监听(全局只注册一次)
    EfSocket.ensureAppStateListener();
    return socket;
  }

  /**
   * 按名称获取已创建的连接
   * @param name 连接名称,默认'default'
   * @returns EfSocket实例,不存在返回undefined
   */
  static get(name: string = 'default'): EfSocket | undefined {
    return EfSocket.sockets.get(name);
  }

  /**
   * 关闭所有连接(如退出登录时调用)
   */
  static closeAll(): void {
    EfSocket.sockets.forEach((socket) => {
      socket.close();
    });
  }

  /**
   * 获取当前系统的API版本
   * @returns API版本号,如18、21
   */
  static apiVersion(): number {
    try {
      return deviceInfo.sdkApiVersion;
    } catch (e) {
      return 0;
    }
  }

  /**
   * 当前连接状态 connecting/open/reconnecting/closed
   */
  get state(): EfSocketState {
    return this.curState;
  }

  /**
   * 是否已连接
   * @returns true已连接
   */
  isOpen(): boolean {
    return this.curState === 'open';
  }

  /**
   * 离线队列中等待补发的消息条数
   * @returns 条数
   */
  queueSize(): number {
    return this.queue.length;
  }

  /**
   * 本轮已重连的次数(连上后归零)
   * @returns 次数
   */
  retryCount(): number {
    return this.retries;
  }

  /**
   * 实际使用的心跳方式
   * @returns system:系统Ping/Pong帧(API21+)  app:库发送应用层心跳  off:未开启心跳
   */
  heartbeatMode(): string {
    return this.hbEnable ? this.hbMode : 'off';
  }

  /**
   * 更新token,下次连接/重连时生效(token过期刷新后调用)
   * @param token 新的token
   * @returns 当前实例,可链式调用
   */
  setToken(token: string): EfSocket {
    this.token = token;
    return this;
  }

  /**
   * 更新请求头,下次连接/重连时生效
   * @param headers 新的请求头
   * @returns 当前实例,可链式调用
   */
  setHeaders(headers: Record<string, string>): EfSocket {
    this.headers = headers;
    return this;
  }

  /**
   * 开始连接,已连接时直接返回成功
   * 首次连接失败时返回error,同时(开启重连时)会按重连策略在后台继续尝试
   * @returns 连接结果,data为true表示已连上,失败看error
   */
  connect(): Promise<EfSocketResponse<boolean>> {
    //已经连上直接返回
    if (this.curState === 'open') {
      return Promise.resolve<EfSocketResponse<boolean>>({ data: true });
    }
    //校验url
    let url = this.opts.url ?? '';
    if (!url.startsWith('ws://') && !url.startsWith('wss://')) {
      let err = new EfSocketError(EfSocketError.INVALID_PARAM, 'efSocket参数异常',
        `url格式错误:'${url}',应以ws://或wss://开头,如EfSocket.create({ url: 'wss://xxx.com/ws' })`);
      this.emitError(err);
      return Promise.resolve<EfSocketResponse<boolean>>({ error: err });
    }
    //标记为希望保持连接
    this.wantOpen = true;
    this.pausedByBackground = false;
    let promise = new Promise<EfSocketResponse<boolean>>((resolve) => {
      this.connectWaiters.push(resolve);
    });
    //正在连接中则等待本次结果即可
    if (this.curState !== 'connecting') {
      this.clearReconnectTimer();
      this.retries = 0;
      this.openSocket('connecting');
    }
    //监听网络恢复
    this.startNetWatch();
    return promise;
  }

  /**
   * 发送消息
   * 字符串原样发送,ArrayBuffer/Uint8Array按二进制发送,其余对象自动转为JSON
   * 连接未就绪时(连接中/重连中/后台暂停)自动放入离线队列,连上后按顺序补发
   * @param data 要发送的数据
   * @returns 发送结果,data为'sent'已发送,'queued'已放入离线队列,失败看error
   */
  async send(data: EfSocketData): Promise<EfSocketResponse<EfSocketSendStatus>> {
    //转换为系统支持的格式
    let payload = EfSocket.toPayload(data);
    if (payload === undefined) {
      let err = new EfSocketError(EfSocketError.INVALID_PARAM, 'efSocket参数异常',
        '发送的数据不能为空,支持字符串、ArrayBuffer、Uint8Array或对象');
      return { error: err };
    }
    //已连接且没有待补发的消息,直接发送
    if (this.curState === 'open' && this.queue.length === 0 && !this.flushing) {
      let err = await this.sendRaw(payload);
      if (!err) {
        return { data: 'sent' };
      }
      //发送失败且开启了队列,放入队列等重连后补发
      if (!this.qEnable) {
        this.emitError(err);
        return { error: err };
      }
    }
    //用户已主动关闭或从未连接
    if (!this.wantOpen) {
      let err = new EfSocketError(EfSocketError.NOT_CONNECTED, 'efSocket发送异常',
        `连接[${this.name}]未打开,消息未发送,请先调用connect()`);
      return { error: err };
    }
    //未开启离线队列
    if (!this.qEnable) {
      let err = new EfSocketError(EfSocketError.NOT_OPEN, 'efSocket发送异常',
        `连接[${this.name}]尚未就绪(当前状态${this.curState}),消息未发送;如需断线期间缓存消息请开启queue`);
      return { error: err };
    }
    //队列已满
    if (this.queue.length >= this.qMax) {
      let err = new EfSocketError(EfSocketError.QUEUE_FULL, 'efSocket发送异常',
        `离线队列已满(${this.qMax}条),消息未发送;可通过queue.max调大队列,或等连接恢复后再发送`);
      this.emitError(err);
      return { error: err };
    }
    //放入离线队列
    this.queue.push(payload);
    this.log(`消息已放入离线队列,当前${this.queue.length}条`);
    //已连接(有积压)则继续补发
    if (this.curState === 'open') {
      this.flushQueue();
    }
    return { data: 'queued' };
  }

  /**
   * 主动关闭连接,关闭后不会自动重连,离线队列会被清空;需要时可再次调用connect()
   * @param code 关闭码,取值1000~1015,默认1000
   * @param reason 关闭原因,默认'CLOSE_NORMAL'
   */
  close(code: number = 1000, reason: string = 'CLOSE_NORMAL'): void {
    //标记为不再需要连接
    this.wantOpen = false;
    this.pausedByBackground = false;
    this.clearReconnectTimer();
    this.queue = [];
    //关闭系统连接
    this.disposeSocket(code, reason);
    this.stopNetWatch();
    //通知还在等待connect结果的调用方
    this.resolveWaiters({
      error: new EfSocketError(EfSocketError.NOT_CONNECTED, 'efSocket连接异常', '连接已被主动关闭(调用了close)')
    });
    this.setState('closed');
  }

  /**
   * 立即重连(重置重连次数),已连接时不处理
   */
  reconnectNow(): void {
    if (!this.wantOpen || this.curState === 'open') {
      return;
    }
    this.clearReconnectTimer();
    this.retries = 0;
    this.openSocket('reconnecting');
  }

  /**
   * 订阅连接状态变化
   * @param callback 回调,state为新状态,prev为旧状态
   * @returns 取消订阅的方法
   */
  onState(callback: (state: EfSocketState, prev: EfSocketState) => void): EfSocketOff {
    this.stateListeners.push(callback);
    return () => {
      this.stateListeners = this.stateListeners.filter((item) => item !== callback);
    };
  }

  /**
   * 订阅所有收到的消息(文本/二进制已区分,JSON已解析)
   * @param callback 回调
   * @returns 取消订阅的方法
   */
  onMessage(callback: (msg: EfSocketMessage) => void): EfSocketOff {
    this.messageListeners.push(callback);
    return () => {
      this.messageListeners = this.messageListeners.filter((item) => item !== callback);
    };
  }

  /**
   * 订阅二进制消息
   * @param callback 回调
   * @returns 取消订阅的方法
   */
  onBinary(callback: (data: ArrayBuffer) => void): EfSocketOff {
    this.binaryListeners.push(callback);
    return () => {
      this.binaryListeners = this.binaryListeners.filter((item) => item !== callback);
    };
  }

  /**
   * 订阅错误(连接失败、断线、心跳超时、重连次数用完、队列已满等),错误信息为中文
   * @param callback 回调
   * @returns 取消订阅的方法
   */
  onError(callback: (err: EfSocketError) => void): EfSocketOff {
    this.errorListeners.push(callback);
    return () => {
      this.errorListeners = this.errorListeners.filter((item) => item !== callback);
    };
  }

  /**
   * 按type订阅JSON消息,如服务端推送{"type":"chat","text":"hi"},on('chat',cb)即可收到整个对象
   * type字段名可通过typeField配置
   * @param type 消息类型
   * @param callback 回调,参数为解析后的整个JSON对象
   * @returns 取消订阅的方法
   */
  on<T>(type: string, callback: (data: T) => void): EfSocketOff {
    let wrapper = (data: Object) => {
      callback(data as T);
    };
    let list = this.typeListeners.get(type) ?? [];
    list.push(wrapper);
    this.typeListeners.set(type, list);
    return () => {
      let current = this.typeListeners.get(type) ?? [];
      this.typeListeners.set(type, current.filter((item) => item !== wrapper));
    };
  }

  /**
   * 订阅运行日志(状态变化、心跳收发、第几次重连及等待时长、离线队列入队/补发等),便于调试和在页面上展示
   * 不受log配置影响,log配置只控制是否打印到hilog
   * @param callback 回调,参数为中文日志内容
   * @returns 取消订阅的方法
   */
  onLog(callback: (content: string) => void): EfSocketOff {
    this.logListeners.push(callback);
    return () => {
      this.logListeners = this.logListeners.filter((item) => item !== callback);
    };
  }

  /**
   * 取消某个type的全部订阅
   * @param type 消息类型
   */
  off(type: string): void {
    this.typeListeners.delete(type);
  }

  /**
   * 创建系统WebSocket并发起连接
   * @param state 本次连接期间的状态,首次为connecting,重连为reconnecting
   */
  private openSocket(state: EfSocketState): void {
    //先销毁旧连接
    this.disposeSocket();
    let gen = ++this.gen;
    this.setState(state);
    let url = this.buildUrl();
    this.log(`开始连接 ${url} (第${this.retries}次重连)`);
    try {
      let ws = webSocket.createWebSocket();
      this.ws = ws;
      //连接成功
      ws.on('open', () => {
        if (gen === this.gen) {
          this.onOpened();
        }
      });
      //收到消息
      ws.on('message', (err: BusinessError, data: string | ArrayBuffer) => {
        if (gen === this.gen && !err) {
          this.handleMessage(data);
        }
      });
      //连接被关闭(服务端关闭、系统心跳超时等)
      ws.on('close', (err: BusinessError, result: webSocket.CloseResult) => {
        if (gen === this.gen) {
          this.handleDrop(new EfSocketError(EfSocketError.CONNECT_FAILED, 'efSocket连接断开',
            `连接已断开(code=${result?.code},reason=${result?.reason}),${this.dropTip()}`));
        }
      });
      //连接异常
      ws.on('error', (err: BusinessError) => {
        if (gen === this.gen) {
          let e = EfSocketError.from(err, '连接');
          e.message = `${e.message},${this.dropTip()}`;
          this.handleDrop(e);
        }
      });
      //连接超时
      let timeout = this.opts.connectTimeout && this.opts.connectTimeout > 0 ? this.opts.connectTimeout : 10000;
      this.connectTimer = setTimeout(() => {
        if (gen === this.gen && this.curState !== 'open') {
          this.handleDrop(new EfSocketError(EfSocketError.CONNECT_FAILED, 'efSocket连接超时',
            `连接超时(${timeout}毫秒),请检查网络和服务端地址,${this.dropTip()}`), 'connect timeout');
        }
      }, timeout);
      //发起连接
      ws.connect(url, this.buildOptions(), (err: BusinessError) => {
        if (err && gen === this.gen) {
          this.handleDrop(EfSocketError.from(err, '连接'));
        }
      });
    } catch (e) {
      this.handleDrop(EfSocketError.from(e as Object, '连接'));
    }
  }

  /**
   * 拼接最终的url(token放在url参数时)
   * @returns url
   */
  private buildUrl(): string {
    let url = this.opts.url;
    if (this.token && this.opts.tokenIn === 'query') {
      let name = this.opts.tokenName ?? 'token';
      url = url + (url.includes('?') ? '&' : '?') + encodeURIComponent(name) + '=' + encodeURIComponent(this.token);
    }
    return url;
  }

  /**
   * 构建系统连接参数:请求头、token、子协议、证书、代理、系统心跳
   * @returns 系统连接参数
   */
  private buildOptions(): webSocket.WebSocketRequestOptions {
    let options: webSocket.WebSocketRequestOptions = {};
    //请求头 + token
    let header: Record<string, string> = {};
    Object.entries(this.headers).forEach((row) => {
      header[row[0]] = row[1];
    });
    if (this.token && this.opts.tokenIn !== 'query') {
      header[this.opts.tokenName ?? 'authorization'] = this.token;
    }
    if (Object.keys(header).length > 0) {
      options.header = header;
    }
    //子协议
    if (this.opts.protocol) {
      options.protocol = this.opts.protocol;
    }
    //证书
    if (this.opts.caPath) {
      options.caPath = this.opts.caPath;
    }
    if (this.opts.clientCert) {
      options.clientCert = this.opts.clientCert;
    }
    //代理
    if (this.opts.proxy) {
      options.proxy = this.opts.proxy;
    }
    //跳过证书校验(API20+)
    if (this.opts.skipServerCertVerification) {
      if (deviceInfo.sdkApiVersion >= 20) {
        options.skipServerCertVerification = true;
      }
    }
    //系统心跳(API21+),单位为秒;API18~20没有这两个参数,由库发送应用层心跳
    if (deviceInfo.sdkApiVersion >= 21) {
      if (!this.hbEnable) {
        //关闭心跳时同时关闭系统默认的30秒心跳
        options.pingInterval = 0;
        options.pongTimeout = 0;
      } else if (this.hbMode === 'system') {
        let interval = Math.max(1, Math.round(this.hbInterval / 1000));
        options.pingInterval = interval;
        options.pongTimeout = Math.min(interval, Math.max(1, Math.round(this.hbTimeout / 1000)));
      }
    }
    return options;
  }

  /**
   * 连接成功
   */
  private onOpened(): void {
    this.clearTimer(this.connectTimer);
    this.connectTimer = -1;
    this.retries = 0;
    this.setState('open');
    if (!this.hbEnable) {
      this.log('连接成功,未开启心跳');
    } else if (this.hbMode === 'system') {
      this.log(`连接成功,使用系统心跳(每${Math.round(this.hbInterval / 1000)}秒Ping一次,由系统收发,应用无感知)`);
    } else {
      this.log(`连接成功,使用应用层心跳(每${this.hbInterval}毫秒发送'${this.hbMessage}')`);
    }
    this.resolveWaiters({ data: true });
    //开始应用层心跳
    this.startHeartbeat();
    //补发离线消息
    this.flushQueue();
  }

  /**
   * 连接断开(异常、被关闭、超时、心跳超时)的统一处理
   * @param err 断开原因
   * @param reason 发给服务端的关闭原因,便于服务端日志区分是心跳超时还是正常关闭
   */
  private handleDrop(err: EfSocketError, reason: string = 'CLOSE_NORMAL'): void {
    this.log(`连接断开:${err.message}`);
    //销毁当前连接,旧连接后续的回调都会被忽略
    //系统关闭码只能是1000~1015(其他值会被改成1000),所以用reason区分断开原因
    this.disposeSocket(1000, reason);
    this.emitError(err);
    //首次connect等待中的直接返回失败
    this.resolveWaiters({ error: err });
    //用户已主动关闭/后台暂停
    if (!this.wantOpen || this.pausedByBackground) {
      this.setState('closed');
      return;
    }
    //未开启重连
    if (!this.rcEnable) {
      this.wantOpen = false;
      this.stopNetWatch();
      this.setState('closed');
      return;
    }
    this.scheduleReconnect();
  }

  /**
   * 按指数退避安排下一次重连
   */
  private scheduleReconnect(): void {
    this.clearReconnectTimer();
    //重连次数用完
    if (this.rcMaxRetries >= 0 && this.retries >= this.rcMaxRetries) {
      this.setState('closed');
      this.emitError(new EfSocketError(EfSocketError.RECONNECT_EXHAUSTED, 'efSocket重连异常',
        `已重连${this.retries}次仍失败,已停止重连;网络恢复或回到前台时会自动再试,也可调用connect()手动重连`));
      return;
    }
    //等待时间:delay * 2^次数,不超过maxDelay
    let wait = Math.min(this.rcDelay * Math.pow(2, this.retries), this.rcMaxDelay);
    this.retries++;
    this.setState('reconnecting');
    this.log(`${wait}毫秒后进行第${this.retries}次重连`);
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      this.openSocket('reconnecting');
    }, wait);
  }

  /**
   * 断线提示语
   * @returns 提示
   */
  private dropTip(): string {
    if (!this.wantOpen) {
      return '连接已关闭';
    }
    return this.rcEnable ? '将自动重连' : '未开启自动重连,请调用connect()重新连接';
  }

  /**
   * 处理收到的消息:区分文本/二进制,解析JSON,过滤心跳回复,按type分发
   * @param data 原始数据
   */
  private handleMessage(data: string | ArrayBuffer): void {
    //收到任何消息都说明连接正常,取消心跳超时判定
    this.clearTimer(this.hbTimeoutTimer);
    this.hbTimeoutTimer = -1;
    //组装消息对象
    let msg = new EfSocketMessage();
    if (data instanceof ArrayBuffer) {
      msg.isBinary = true;
      msg.binary = data;
    } else {
      msg.text = data as string;
      EfSocket.parseJson(msg, this.opts.typeField ?? 'type');
    }
    //过滤应用层心跳回复
    if (this.hbEnable && this.hbMode === 'app' && (msg.text === this.hbPong || msg.type === this.hbPong)) {
      this.log(`收到心跳回复'${this.hbPong}'`);
      return;
    }
    //分发给所有消息监听
    this.messageListeners.forEach((cb) => {
      EfSocket.safeCall(() => cb(msg));
    });
    //二进制监听
    if (msg.isBinary && msg.binary) {
      let buf = msg.binary;
      this.binaryListeners.forEach((cb) => {
        EfSocket.safeCall(() => cb(buf));
      });
    }
    //按type分发
    if (msg.type !== undefined && msg.json !== undefined) {
      let json = msg.json;
      let list = this.typeListeners.get(msg.type) ?? [];
      list.forEach((cb) => {
        EfSocket.safeCall(() => cb(json));
      });
    }
  }

  /**
   * 尝试把文本解析为JSON并取出type
   * @param msg 消息对象
   * @param typeField type字段名
   */
  private static parseJson(msg: EfSocketMessage, typeField: string): void {
    let text = (msg.text ?? '').trim();
    if (!text.startsWith('{') && !text.startsWith('[')) {
      return;
    }
    try {
      let json = JSON.parse(text) as Object;
      if (json === null || json === undefined) {
        return;
      }
      msg.json = json;
      if (!Array.isArray(json)) {
        let value = (json as Record<string, Object>)[typeField];
        if (value !== undefined && value !== null) {
          msg.type = String(value);
        }
      }
    } catch (e) {
      //不是合法JSON,按普通文本处理
    }
  }

  /**
   * 转换为系统支持的发送格式
   * @param data 业务数据
   * @returns 字符串或ArrayBuffer
   */
  private static toPayload(data: EfSocketData): string | ArrayBuffer | undefined {
    if (data === undefined || data === null) {
      return undefined;
    }
    if (typeof data === 'string') {
      return data as string;
    }
    if (data instanceof ArrayBuffer) {
      return data;
    }
    if (data instanceof Uint8Array) {
      let arr = data as Uint8Array;
      return arr.buffer.slice(arr.byteOffset, arr.byteOffset + arr.byteLength);
    }
    return JSON.stringify(data);
  }

  /**
   * 直接通过系统连接发送
   * @param payload 数据
   * @returns 失败时返回错误,成功返回undefined
   */
  private async sendRaw(payload: string | ArrayBuffer): Promise<EfSocketError | undefined> {
    let ws = this.ws;
    if (!ws || this.curState !== 'open') {
      return new EfSocketError(EfSocketError.NOT_OPEN, 'efSocket发送异常', '连接未就绪,消息未发送');
    }
    try {
      let ok = await ws.send(payload);
      if (ok === false) {
        return new EfSocketError(EfSocketError.SEND_FAILED, 'efSocket发送异常', '消息发送失败,连接可能已断开');
      }
      return undefined;
    } catch (e) {
      return EfSocketError.from(e as Object, '发送消息');
    }
  }

  /**
   * 按顺序补发离线队列中的消息
   */
  private async flushQueue(): Promise<void> {
    if (this.flushing || this.queue.length === 0) {
      return;
    }
    this.flushing = true;
    let total = this.queue.length;
    this.log(`开始补发离线消息,共${total}条`);
    try {
      while (this.queue.length > 0 && this.curState === 'open') {
        let err = await this.sendRaw(this.queue[0]);
        if (err) {
          //发送失败,剩余消息等下次连上再补发
          this.log(`补发离线消息失败,剩余${this.queue.length}条:${err.message}`);
          break;
        }
        this.queue.shift();
      }
    } finally {
      this.flushing = false;
    }
    this.log(`离线消息补发结束,共${total}条,剩余${this.queue.length}条`);
  }

  /**
   * 开始应用层心跳(系统心跳由系统负责,不需要处理)
   */
  private startHeartbeat(): void {
    this.stopHeartbeat();
    if (!this.hbEnable || this.hbMode !== 'app') {
      return;
    }
    this.hbTimer = setInterval(() => {
      this.heartbeatOnce();
    }, this.hbInterval);
  }

  /**
   * 发送一次应用层心跳,超时没收到任何消息判定为断线
   */
  private heartbeatOnce(): void {
    if (this.curState !== 'open') {
      return;
    }
    let gen = this.gen;
    this.log(`发送心跳'${this.hbMessage}'`);
    this.sendRaw(this.hbMessage);
    if (this.hbTimeoutTimer === -1) {
      this.hbTimeoutTimer = setTimeout(() => {
        this.hbTimeoutTimer = -1;
        if (gen === this.gen && this.curState === 'open') {
          this.handleDrop(new EfSocketError(EfSocketError.HEARTBEAT_TIMEOUT, 'efSocket心跳超时',
            `心跳超时(${this.hbTimeout}毫秒内服务端没有任何回应),判定连接已断开,${this.dropTip()};` +
              `如服务端不回复心跳,请让服务端收到'${this.hbMessage}'后回复'${this.hbPong}'`), 'heartbeat timeout');
        }
      }, this.hbTimeout);
    }
  }

  /**
   * 停止应用层心跳
   */
  private stopHeartbeat(): void {
    this.clearTimer(this.hbTimer);
    this.hbTimer = -1;
    this.clearTimer(this.hbTimeoutTimer);
    this.hbTimeoutTimer = -1;
  }

  /**
   * 销毁当前系统连接和相关定时器
   * @param code 关闭码
   * @param reason 关闭原因
   */
  private disposeSocket(code: number = 1000, reason: string = 'CLOSE_NORMAL'): void {
    //让旧连接的回调全部失效
    this.gen++;
    this.clearTimer(this.connectTimer);
    this.connectTimer = -1;
    this.stopHeartbeat();
    let ws = this.ws;
    this.ws = undefined;
    if (!ws) {
      return;
    }
    try {
      ws.off('open');
      ws.off('message');
      ws.off('close');
      ws.off('error');
      ws.close({ code: code, reason: reason }).catch(() => {
      });
    } catch (e) {
      //已断开的连接关闭时可能报错,忽略
    }
  }

  /**
   * 开始监听网络状态:网络恢复立即重连,网络断开立即判定断线
   */
  private startNetWatch(): void {
    if (!this.rcEnable || !this.rcOnNetwork || this.netCon) {
      return;
    }
    try {
      let netCon = connection.createNetConnection();
      //网络可用:正在等待重连时立即重连(注册时也会回调一次当前网络,此时状态为connecting会被忽略)
      netCon.on('netAvailable', () => {
        if (this.wantOpen && !this.pausedByBackground &&
          (this.curState === 'reconnecting' || this.curState === 'closed')) {
          this.log('网络已恢复,立即重连');
          //稍等网络就绪
          setTimeout(() => {
            this.reconnectNow();
          }, 300);
        }
      });
      //网络断开:没有默认网络时立即判定断线,不用等心跳超时
      netCon.on('netLost', () => {
        if (this.curState === 'open' && !EfSocket.hasNetwork()) {
          this.handleDrop(new EfSocketError(EfSocketError.CONNECT_FAILED, 'efSocket连接断开',
            `网络已断开,${this.dropTip()}`));
        }
      });
      netCon.register((err: BusinessError) => {
        if (err) {
          this.log(`网络监听注册失败,网络恢复时将按重连间隔重连:${err.code} ${err.message}`);
        }
      });
      this.netCon = netCon;
    } catch (e) {
      this.log(`网络监听不可用,网络恢复时将按重连间隔重连:${JSON.stringify(e)}`);
    }
  }

  /**
   * 停止监听网络状态
   */
  private stopNetWatch(): void {
    let netCon = this.netCon;
    this.netCon = undefined;
    if (!netCon) {
      return;
    }
    try {
      netCon.unregister(() => {
      });
    } catch (e) {
      //忽略
    }
  }

  /**
   * 当前是否有可用网络
   * @returns true有网络,无法判断时也返回true
   */
  private static hasNetwork(): boolean {
    try {
      return connection.hasDefaultNetSync();
    } catch (e) {
      return true;
    }
  }

  /**
   * 注册前后台监听(全局一次),需要先初始化EfContext
   */
  private static ensureAppStateListener(): void {
    if (EfSocket.appStateRegistered) {
      return;
    }
    try {
      if (!EfContext.isReady()) {
        hilog.warn(0x0000, 'EfSocket', '%{public}s',
          '前后台切换策略未生效:请先在UIAbility中调用EfContext.init(this.context)(见ef_core)');
        return;
      }
      let callback: ApplicationStateChangeCallback = {
        onApplicationForeground() {
          EfSocket.sockets.forEach((socket) => {
            socket.onForeground();
          });
        },
        onApplicationBackground() {
          EfSocket.sockets.forEach((socket) => {
            socket.onBackground();
          });
        }
      };
      EfContext.getContext().getApplicationContext().on('applicationStateChange', callback);
      EfSocket.appStateRegistered = true;
    } catch (e) {
      hilog.warn(0x0000, 'EfSocket', '前后台监听注册失败:%{public}s', JSON.stringify(e));
    }
  }

  /**
   * 进入后台
   */
  private onBackground(): void {
    if (!this.wantOpen || this.opts.background !== 'disconnect') {
      return;
    }
    //主动断开,标记为后台暂停,期间send的消息会进入离线队列
    this.log('进入后台,按配置断开连接');
    this.pausedByBackground = true;
    this.clearReconnectTimer();
    this.disposeSocket(1000, 'background');
    this.setState('closed');
  }

  /**
   * 回到前台
   */
  private onForeground(): void {
    if (!this.wantOpen) {
      return;
    }
    //后台断开的,回到前台重新连接
    if (this.pausedByBackground) {
      this.log('回到前台,重新连接');
      this.pausedByBackground = false;
      this.retries = 0;
      this.openSocket('connecting');
      return;
    }
    //保持连接的:没连上就立即重连;连着的用应用层心跳确认一下是否还活着
    if (this.curState !== 'open') {
      this.reconnectNow();
    } else if (this.hbEnable && this.hbMode === 'app') {
      this.heartbeatOnce();
    }
  }

  /**
   * 修改状态并通知订阅者
   * @param state 新状态
   */
  private setState(state: EfSocketState): void {
    if (state === this.curState) {
      return;
    }
    let prev = this.curState;
    this.curState = state;
    this.log(`状态 ${prev} -> ${state}`);
    this.stateListeners.forEach((cb) => {
      EfSocket.safeCall(() => cb(state, prev));
    });
  }

  /**
   * 通知错误订阅者
   * @param err 错误
   */
  private emitError(err: EfSocketError): void {
    this.errorListeners.forEach((cb) => {
      EfSocket.safeCall(() => cb(err));
    });
  }

  /**
   * 返回connect的结果
   * @param res 结果
   */
  private resolveWaiters(res: EfSocketResponse<boolean>): void {
    let waiters = this.connectWaiters;
    this.connectWaiters = [];
    waiters.forEach((resolve) => {
      resolve(res);
    });
  }

  private clearReconnectTimer(): void {
    this.clearTimer(this.reconnectTimer);
    this.reconnectTimer = -1;
  }

  private clearTimer(id: number): void {
    if (id !== -1) {
      clearTimeout(id);
      clearInterval(id);
    }
  }

  /**
   * 调用业务回调,业务代码异常不影响连接
   * @param fn 回调
   */
  private static safeCall(fn: () => void): void {
    try {
      fn();
    } catch (e) {
      hilog.error(0x0000, 'EfSocket', '业务回调执行异常:%{public}s', JSON.stringify(e));
    }
  }

  /**
   * 打印日志(log为true时)
   * @param content 内容
   */
  private log(content: string): void {
    this.logListeners.forEach((cb) => {
      EfSocket.safeCall(() => cb(content));
    });
    if (this.opts.log) {
      hilog.info(0x0000, 'EfSocket', '[%{public}s] %{public}s', this.name, content);
    }
  }
}
