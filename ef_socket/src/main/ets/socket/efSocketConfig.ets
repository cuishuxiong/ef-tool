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

import { webSocket } from '@kit.NetworkKit';
import { EfSocketError } from './EfSocketError';

/**
 * 连接状态
 * connecting:正在连接  open:已连接  reconnecting:断线后等待/正在重连  closed:已关闭(主动关闭、未连接或重连次数用完)
 */
export type EfSocketState = 'connecting' | 'open' | 'reconnecting' | 'closed';

/**
 * 发送结果  sent:已发送  queued:连接未就绪,已放入离线队列,连上后自动补发
 */
export type EfSocketSendStatus = 'sent' | 'queued';

/**
 * @Author csx
 * @DateTime 2026/12/04 10:00
 * @TODO EfSocketResponse efSocket统一结果对象,成功的数据为data,失败为error,不会抛出异常
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_socket
 */
export interface EfSocketResponse<E> {
  /**
   * 成功返回的数据
   */
  data?: E;
  /**
   * 失败时的错误信息(中文,包含处理建议)
   */
  error?: EfSocketError;
}

/**
 * @Author csx
 * @DateTime 2026/12/04 10:00
 * @TODO EfSocketMessage 收到的一条消息,文本/二进制已自动区分,JSON已自动解析
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_socket
 */
export class EfSocketMessage {
  /**
   * 是否为二进制消息
   */
  isBinary: boolean = false;
  /**
   * 文本消息内容(二进制消息时为空)
   */
  text?: string;
  /**
   * 二进制消息内容(文本消息时为空)
   */
  binary?: ArrayBuffer;
  /**
   * 文本是JSON时自动解析后的对象,解析失败为空
   */
  json?: Object;
  /**
   * JSON中type字段(字段名可通过typeField配置)的值,没有则为空
   */
  type?: string;
}

/**
 * @Author csx
 * @DateTime 2026/12/04 10:00
 * @TODO efSocketConfig  efSocket配置对象命名空间,所有配置都有默认值,只有url必填
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_socket
 */
export namespace efSocketConfig {

  /**
   * 心跳配置,默认开启
   */
  export interface heartbeat {
    /**
     * 是否开启心跳,默认true
     */
    enable?: boolean;
    /**
     * 心跳间隔(毫秒),默认30000
     */
    interval?: number;
    /**
     * 发出心跳后多久没有回应判定断线(毫秒),默认10000
     */
    timeout?: number;
    /**
     * 心跳方式,默认auto
     * auto:API21及以上用系统Ping/Pong帧(服务端无需处理),API18~20由库发送应用层心跳消息
     * system:强制使用系统Ping/Pong帧(仅API21及以上有效,低版本自动改用app)
     * app:强制由库发送应用层心跳消息(服务端需要回复)
     */
    mode?: 'auto' | 'system' | 'app';
    /**
     * 应用层心跳发送的内容,默认'ping',可以是字符串或对象(对象会转为JSON)
     */
    message?: string | Object;
    /**
     * 服务端心跳回复的内容,默认'pong';收到后不会再分发给业务监听(JSON消息按type字段匹配)
     * 应用层心跳期间收到任何消息都视为连接正常
     */
    pong?: string;
  }

  /**
   * 断线重连配置,默认开启
   */
  export interface reconnect {
    /**
     * 是否开启自动重连,默认true;调用close()主动关闭后永远不会重连
     */
    enable?: boolean;
    /**
     * 最大重连次数,默认10,-1表示无限重连;次数用完后网络恢复或回到前台仍会再次尝试
     */
    maxRetries?: number;
    /**
     * 第一次重连的等待时间(毫秒),之后每次翻倍,默认1000
     */
    delay?: number;
    /**
     * 两次重连之间最长等待时间(毫秒),默认30000
     */
    maxDelay?: number;
    /**
     * 网络恢复时是否立即重连,默认true(需要ohos.permission.GET_NETWORK_INFO,ef_socket已自动声明)
     */
    onNetworkRestore?: boolean;
  }

  /**
   * 离线消息队列配置,默认开启
   */
  export interface queue {
    /**
     * 是否开启离线队列,默认true;断线期间send的消息先缓存,连上后按顺序补发
     */
    enable?: boolean;
    /**
     * 队列最多缓存的消息条数,默认100,满了以后再send会返回QUEUE_FULL错误
     */
    max?: number;
  }

  /**
   * 创建连接的配置,只有url必填
   */
  export interface options {
    /**
     * 连接地址,ws://或wss://开头
     */
    url: string;
    /**
     * 连接名称,多连接时用于区分,默认'default';同名连接再次create会先关闭旧连接
     */
    name?: string;
    /**
     * 建立连接时携带的请求头
     */
    headers?: Record<string, string>;
    /**
     * token,默认放在请求头authorization中;重连时可通过setToken更新
     */
    token?: string;
    /**
     * token的名称,默认'authorization'
     */
    tokenName?: string;
    /**
     * token放在哪里,header:请求头(默认) query:拼接在url参数上
     */
    tokenIn?: 'header' | 'query';
    /**
     * 子协议,对应请求头Sec-WebSocket-Protocol
     */
    protocol?: string;
    /**
     * 自定义CA证书沙箱路径(pem格式),不传使用系统CA
     */
    caPath?: string;
    /**
     * 客户端证书(双向认证)
     */
    clientCert?: webSocket.ClientCert;
    /**
     * 是否跳过服务端证书校验(仅API20及以上有效,仅限调试使用)
     */
    skipServerCertVerification?: boolean;
    /**
     * 代理配置,默认使用系统代理
     */
    proxy?: webSocket.ProxyConfiguration;
    /**
     * 连接超时(毫秒),超过该时间没连上按断线处理,默认10000
     */
    connectTimeout?: number;
    /**
     * 心跳配置,默认开启,间隔30秒
     */
    heartbeat?: heartbeat;
    /**
     * 断线重连配置,默认开启,指数退避1秒起最长30秒,最多10次
     */
    reconnect?: reconnect;
    /**
     * 离线消息队列配置,默认开启,最多100条
     */
    queue?: queue;
    /**
     * JSON消息中用于分发的字段名,默认'type',on('chat',cb)即接收type为chat的消息
     */
    typeField?: string;
    /**
     * 应用进入后台时的策略,默认keep
     * keep:保持连接(系统冻结后会断开,回到前台立即检查并重连)
     * disconnect:进入后台主动断开,回到前台自动重新连接(离线期间send的消息会排队补发)
     */
    background?: 'keep' | 'disconnect';
    /**
     * 是否打印连接日志(hilog,tag为EfSocket),默认false
     */
    log?: boolean;
  }
}
