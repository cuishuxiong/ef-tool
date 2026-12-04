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
import { JSON } from '@kit.ArkTS';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO SecureResponse 解密后的响应对象,替换原始rcp.Response交给后续处理(EfRcpClientApi会按明文解析)
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export class SecureResponse implements rcp.Response {
  readonly request: rcp.Request;
  readonly statusCode: number;
  readonly headers: rcp.ResponseHeaders;
  readonly effectiveUrl?: rcp.URL;
  readonly body?: ArrayBuffer;
  readonly debugInfo?: rcp.DebugInfo[];
  readonly timeInfo?: rcp.TimeInfo;
  readonly cookies?: rcp.ResponseCookie[];
  readonly httpVersion?: rcp.HttpVersion;
  readonly reasonPhrase?: string;
  /**
   * 解密后的文本
   */
  private readonly text: string;

  /**
   * @param origin 服务端返回的原始(加密)响应
   * @param headers 还原后的响应头
   * @param body 解密后的响应体
   * @param text 解密后的文本
   */
  constructor(origin: rcp.Response, headers: rcp.ResponseHeaders, body: ArrayBuffer | undefined, text: string) {
    this.request = origin.request;
    this.statusCode = origin.statusCode;
    this.headers = headers;
    this.effectiveUrl = origin.effectiveUrl;
    this.body = body;
    this.debugInfo = origin.debugInfo;
    this.timeInfo = origin.timeInfo;
    this.cookies = origin.cookies;
    this.httpVersion = origin.httpVersion;
    this.reasonPhrase = origin.reasonPhrase;
    this.text = text;
  }

  /**
   * 响应体转字符串
   * @returns 解密后的明文
   */
  toString(): string | null {
    return this.text;
  }

  /**
   * 响应体转JSON对象
   * @returns 非JSON时返回null
   */
  toJSON(): object | null {
    try {
      return JSON.parse(this.text) as object;
    } catch (e) {
      return null;
    }
  }
}
