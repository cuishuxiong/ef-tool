/**
 Copyright 2026 csx - @yunkss/ef_ai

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

import { EfRcpError } from '@yunkss/ef_rcp';
import { JSON } from '@kit.ArkTS';
import { RawCompletion, RawError } from './EfAiModels';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAiErrors 把 HTTP 状态码和网络错误码翻译成中文提示,告诉用户该怎么改
 * @Use 内部使用,对话出错时 error.message 即为翻译后的提示
 */
export class EfAiErrors {
  /**
   * 错误名称
   */
  static readonly NAME: string = 'EfAi请求异常';

  /**
   * 创建一个错误
   * @param code 错误码
   * @param message 中文说明
   * @returns 错误对象
   */
  static of(code: number, message: string): EfRcpError {
    return new EfRcpError(code, EfAiErrors.NAME, message);
  }

  /**
   * 把 ef_rcp 返回的错误翻译成中文提示
   * @param e ef_rcp 的错误(非2xx时 code 为状态码,message 为服务端返回内容)
   * @param body 已收到的响应内容(拿不到状态码的低版本系统上作为兜底)
   * @returns 翻译后的错误
   */
  static convert(e: EfRcpError, body?: string): EfRcpError {
    //1.已经翻译过的直接返回
    if (e.name === EfAiErrors.NAME) {
      return e;
    }
    const code = e.code;
    //2.HTTP错误:取服务端返回的错误信息
    if (code >= 400 && code < 600) {
      const serverMsg = EfAiErrors.extractServerMessage(body && body.trim() ? body : e.message);
      return EfAiErrors.of(code, EfAiErrors.httpHint(code) + (serverMsg ? `(服务端返回:${serverMsg})` : ''));
    }
    //3.网络错误
    return EfAiErrors.of(code, EfAiErrors.netHint(code) + (e.message ? `(${e.message})` : ''));
  }

  /**
   * 把流中或响应体里的 error 字段转换为错误
   * @param error 协议中的 error 字段
   * @returns 错误对象
   */
  static fromBody(error: RawError | string): EfRcpError {
    const message = typeof error === 'string' ? error : ((error as RawError).message ?? JSON.stringify(error));
    return EfAiErrors.of(-1, `大模型返回错误:${message}`);
  }

  /**
   * HTTP状态码对应的提示
   * @param code 状态码
   * @returns 中文提示
   */
  private static httpHint(code: number): string {
    switch (code) {
      case 400:
        return '请求参数有误,请检查 messages、model 等参数是否正确';
      case 401:
        return 'apiKey 无效或已过期,请检查 EfAi.create 中的 apiKey';
      case 402:
        return '账户余额不足,请到大模型平台充值';
      case 403:
        return '没有访问权限,请检查 apiKey 是否有该模型的权限';
      case 404:
        return '接口地址或模型不存在,请检查 baseURL、path、model 是否正确';
      case 413:
        return '请求内容太长,请减少消息或调小会话的 maxRounds';
      case 422:
        return '请求参数格式错误,请检查 messages 和其他参数';
      case 429:
        return '请求太频繁或额度已用完,请稍后再试';
      case 500:
      case 502:
      case 503:
      case 504:
        return '大模型服务暂时不可用,请稍后再试';
      default:
        return `请求失败,HTTP状态码:${code}`;
    }
  }

  /**
   * 网络错误码对应的提示
   * @param code rcp错误码
   * @returns 中文提示
   */
  private static netHint(code: number): string {
    switch (code) {
      case 1007900028:
        return '请求超时,请检查网络;思考模型回答较慢,可在 EfAi.create 中调大 timeout';
      case 1007900005:
      case 1007900006:
        return '域名解析失败,请检查网络和 baseURL';
      case 1007900007:
        return '无法连接到服务器,请检查网络和 baseURL(本地服务请确认设备和电脑在同一局域网)';
      case 1007900018:
      case 1007900056:
        return '连接中途断开,回答可能不完整,请重试';
      case 1007900035:
      case 1007900060:
        return 'SSL 证书校验失败,请检查 baseURL 是否为 https 以及证书配置';
      case 1007900003:
        return 'baseURL 格式错误,请写成 https://api.deepseek.com 这样的完整地址';
      case 12306:
        return '内部请求对象未创建,请重新调用 EfAi.create';
      default:
        return '网络请求失败,请检查网络和 baseURL';
    }
  }

  /**
   * 从服务端返回的内容里取出错误信息
   * @param text 服务端返回内容
   * @returns 错误信息,取不到返回原文(最多300字)
   */
  static extractServerMessage(text?: string): string {
    //1.空内容
    if (!text || !text.trim()) {
      return '';
    }
    //2.OpenAI 风格:{"error":{"message":"..."}} 或 {"error":"..."} 或 {"message":"..."}
    try {
      const raw = JSON.parse(text) as RawCompletion;
      if (raw && raw.error) {
        if (typeof raw.error === 'string') {
          return raw.error as string;
        }
        const msg = (raw.error as RawError).message;
        if (msg) {
          return msg;
        }
      }
      const plain = (raw as Object as Record<string, Object>)['message'];
      if (plain && typeof plain === 'string') {
        return plain as string;
      }
    } catch (e) {
      //不是JSON返回原文
    }
    //3.原文
    const trimmed = text.trim();
    return trimmed.length > 300 ? trimmed.substring(0, 300) + '...' : trimmed;
  }
}
