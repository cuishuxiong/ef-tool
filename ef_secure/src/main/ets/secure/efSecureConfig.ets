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

import { http } from '@kit.NetworkKit';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO efSecureConfig ef_secure配置对象命名空间,风格同efRcpConfig
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export namespace efSecureConfig {

  /**
   * 请求体加密模式:SM4-GCM(默认,自带完整性校验) / SM4-CBC(兼容老服务端)
   */
  export type secureMode = 'SM4-GCM' | 'SM4-CBC';

  /**
   * 加密通道配置 - EfSecure.interceptor(options) 的入参,只有serverPubKey必填
   */
  export interface secureOptions {
    /**
     * 服务端SM2公钥(必填),支持以下任意格式,直接复制服务端打印的即可:
     *  - 04开头的130位16进制(Java/BouncyCastle常用)
     *  - 不带04的128位16进制
     *  - 3059开头的16进制或base64(X509/ASN.1格式)
     *  - PEM格式(-----BEGIN PUBLIC KEY-----)
     */
    serverPubKey: string;
    /**
     * 握手地址,默认 /secure/handshake;相对地址会拼接到当前请求的 协议://域名:端口 后面
     * 服务有上下文路径时请写完整路径,如 /app/secure/handshake
     */
    handshakeUrl?: string;
    /**
     * 加密模式,默认 SM4-GCM
     */
    mode?: secureMode;
    /**
     * 会话密钥有效期(毫秒),默认30分钟,到期自动重新握手;实际有效期取它与服务端有效期中较小的那个
     */
    ttl?: number;
    /**
     * 不加密的路径前缀,如 ['/public/', '/login'];请求路径以其中任意一个开头时原样发送
     * 握手地址会自动排除,无需配置
     */
    excludes?: string[];
    /**
     * 严格模式,默认true:2xx响应必须是加密且签名正确的,否则按错误返回,防止响应被降级为明文
     */
    strict?: boolean;
    /**
     * 是否打印调试日志(会话ID、签名串等,不会打印密钥),默认false
     */
    debug?: boolean;
    /**
     * 调试回调,默认不设置(关闭)。每一步(握手、加密请求、解密响应、服务端拒绝、重新握手)回调一次,
     * 可以拿到实际发出的密文报文、签名等,用于演示页面或联调排查。
     * 注意:回调里包含业务明文,生产环境不要设置或不要把内容上报
     */
    onTrace?: (trace: secureTrace) => void;
  }

  /**
   * 调试回调的阶段:
   *  handshake 握手成功 / request 加密请求已发出 / response 响应已验签解密 / reject 服务端拒绝 / retry 会话失效自动重新握手重试
   */
  export type traceStage = 'handshake' | 'request' | 'response' | 'reject' | 'retry';

  /**
   * 调试回调内容(不包含会话密钥)
   */
  export interface secureTrace {
    /**
     * 阶段
     */
    stage: traceStage;
    /**
     * 中文说明
     */
    title: string;
    /**
     * 请求地址(路径+查询参数)
     */
    url: string;
    /**
     * 明细,不同阶段的字段:
     *  handshake: key(SM2加密后的会话密钥)、nonce、sessionId、expiresIn、serverTime、mode
     *  request: method、plain(业务明文)、body(实际发出的密文)、sessionId、timestamp、nonce、sign、signStr(签名串)
     *  response: status、body(服务端返回的密文)、timestamp、nonce、sign、plain(解密后的明文)
     *  reject/retry: status、error(错误类型)、msg(服务端中文原因)
     */
    fields: Record<string, string>;
  }

  /**
   * 当前会话信息(只读,用于展示和排查问题,不包含密钥)
   */
  export interface sessionInfo {
    /**
     * 会话ID,未握手时为空字符串
     */
    sessionId: string;
    /**
     * 加密模式
     */
    mode: secureMode;
    /**
     * 会话过期时间戳(毫秒),未握手时为0
     */
    expireAt: number;
    /**
     * 累计握手次数
     */
    handshakeCount: number;
    /**
     * 本机与服务端的时间差(毫秒),签名时间戳会自动校正
     */
    timeOffset: number;
  }

  /**
   * TLCP客户端证书(签名证书或加密证书)
   */
  export interface tlcpCert {
    /**
     * 证书文件沙箱路径
     */
    certPath: string;
    /**
     * 证书私钥文件沙箱路径
     */
    keyPath: string;
    /**
     * 私钥密码,没有可不传
     */
    keyPassword?: string;
  }

  /**
   * 国密HTTPS(TLCP)请求参数,需要API20及以上
   */
  export interface tlcpOptions {
    /**
     * 请求地址,必须是https开头
     */
    url: string;
    /**
     * 请求方式,默认GET
     */
    method?: http.RequestMethod;
    /**
     * 请求头
     */
    headers?: Record<string, string>;
    /**
     * 请求体,对象会自动转为JSON
     */
    data?: string | Object | ArrayBuffer;
    /**
     * 信任的CA证书沙箱路径(签发服务端证书的根证书),必填
     */
    caPath: string;
    /**
     * 客户端签名证书,必填
     */
    clientCert: tlcpCert;
    /**
     * 客户端加密证书,必填
     */
    clientEncCert: tlcpCert;
    /**
     * 连接超时(毫秒),默认10000
     */
    connectTimeout?: number;
    /**
     * 读取超时(毫秒),默认20000
     */
    readTimeout?: number;
  }
}
