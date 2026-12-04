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

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO SecureConst ef_secure加密通道协议常量(请求头名称、错误码等),Java服务端与之一一对应
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export class SecureConst {
  /**
   * 协议版本
   */
  static readonly VERSION: string = '1';
  /**
   * 默认握手地址
   */
  static readonly DEFAULT_HANDSHAKE_URL: string = '/secure/handshake';
  /**
   * 默认会话有效期 30分钟(毫秒)
   */
  static readonly DEFAULT_TTL: number = 30 * 60 * 1000;
  /**
   * 会话提前过期的余量(毫秒),避免请求发出时刚好过期
   */
  static readonly EXPIRE_MARGIN: number = 10 * 1000;
  /**
   * 会话ID请求头
   */
  static readonly H_SESSION: string = 'x-ef-session';
  /**
   * 时间戳请求头/响应头(毫秒)
   */
  static readonly H_TIMESTAMP: string = 'x-ef-timestamp';
  /**
   * 随机数请求头/响应头(32位16进制)
   */
  static readonly H_NONCE: string = 'x-ef-nonce';
  /**
   * 签名请求头/响应头(HMAC-SM3,16进制)
   */
  static readonly H_SIGN: string = 'x-ef-sign';
  /**
   * 原始content-type(加密后content-type统一为text/plain)
   */
  static readonly H_CONTENT_TYPE: string = 'x-ef-content-type';
  /**
   * 响应已加密标识
   */
  static readonly H_ENCRYPTED: string = 'x-ef-encrypted';
  /**
   * 服务端拒绝时的错误类型
   */
  static readonly H_ERROR: string = 'x-ef-error';
  /**
   * 加密后的请求体content-type
   */
  static readonly CIPHER_CONTENT_TYPE: string = 'text/plain;charset=utf-8';
  /**
   * 服务端错误类型:会话不存在或已过期,客户端会自动重新握手并重试一次
   */
  static readonly ERR_SESSION_INVALID: string = 'EF_SESSION_INVALID';

  /**
   * 客户端错误码:配置错误
   */
  static readonly CODE_CONFIG: number = 13001;
  /**
   * 客户端错误码:请求体类型不支持加密
   */
  static readonly CODE_CONTENT: number = 13002;
  /**
   * 客户端错误码:握手失败
   */
  static readonly CODE_HANDSHAKE: number = 13003;
  /**
   * 客户端错误码:响应验签失败
   */
  static readonly CODE_RESPONSE_SIGN: number = 13004;
  /**
   * 客户端错误码:响应未加密
   */
  static readonly CODE_RESPONSE_PLAIN: number = 13005;
  /**
   * 客户端错误码:加解密失败
   */
  static readonly CODE_CRYPTO: number = 13006;
  /**
   * TLCP错误码:系统版本过低
   */
  static readonly CODE_TLCP_API: number = 13010;
  /**
   * TLCP错误码:参数或证书文件错误
   */
  static readonly CODE_TLCP_PARAM: number = 13011;
  /**
   * TLCP错误码:请求失败
   */
  static readonly CODE_TLCP_REQUEST: number = 13012;
}
