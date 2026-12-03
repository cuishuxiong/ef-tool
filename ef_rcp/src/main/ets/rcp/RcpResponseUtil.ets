/**
 Copyright 2024 csx - @yunkss/ef_rcp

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
import { plainToInstance, ClassConstructor } from 'class-transformer';
import { EfRcpError } from './EfRcpError';
import { EfRcpResponse } from './EfRcpResponse';
import { efRcpConfig } from './efRcpConfig';

/**
 * @Author csx
 * @DateTime 2026/12/03
 * @TODO RcpResponseUtil 统一的响应解析
 * 3.0 起不再依赖 response.toJSON():
 *  - 非 2xx 一律返回 error(带状态码和响应原文)
 *  - 204 / 空响应体返回 data 为 undefined
 *  - JSON 按原值返回(包括 false、0、null、数组),传入 cls 时转换为类实例
 *  - text/* 返回字符串,其他类型(图片、文件流等)返回 ArrayBuffer
 */
export class RcpResponseUtil {
  /**
   * 判断状态码是否为成功(2xx)
   */
  static isSuccess(statusCode: number): boolean {
    return statusCode >= 200 && statusCode < 300;
  }

  /**
   * 不区分大小写获取响应头
   */
  static getHeader(headers: rcp.ResponseHeaders | undefined, name: string): string {
    if (!headers) {
      return '';
    }
    const lower = name.toLowerCase();
    for (const entry of Object.entries(headers)) {
      if (entry[0].toLowerCase() === lower && entry[1] !== undefined) {
        const value: string | string[] = entry[1] as string | string[];
        return Array.isArray(value) ? value.join(',') : value;
      }
    }
    return '';
  }

  /**
   * 是否为文本类响应(json/text/xml/js 或未声明类型)
   */
  static isTextResponse(response: rcp.Response): boolean {
    const contentType = RcpResponseUtil.getHeader(response.headers, 'content-type').toLowerCase();
    return contentType === '' || contentType.includes('json') || contentType.startsWith('text/') ||
      contentType.includes('xml') || contentType.includes('javascript') || contentType.includes('form-urlencoded');
  }

  /**
   * 安全获取响应文本
   */
  static getText(response: rcp.Response): string {
    try {
      return response.toString() ?? '';
    } catch (e) {
      return '';
    }
  }

  /**
   * 构建 HTTP 层面的错误
   */
  static buildHttpError(response: rcp.Response, method: string): EfRcpError {
    let message = `efRcp【${method}】请求失败,HTTP状态码:${response.statusCode}`;
    if (efRcpConfig.isConvertError) {
      const text = RcpResponseUtil.getText(response);
      if (text) {
        message = text;
      }
    }
    return new EfRcpError(response.statusCode, method + '请求异常提醒', message);
  }

  /**
   * 将 rcp.Response 转换为 EfRcpResponse
   * @param response rcp响应
   * @param method 请求方式
   * @param cls 需要转换的类,不传则返回原始值
   */
  static toEfResponse<E>(response: rcp.Response, method: string, cls?: ClassConstructor<E>): EfRcpResponse<E> {
    const statusCode = response.statusCode;
    const headers = response.headers;
    if (!RcpResponseUtil.isSuccess(statusCode)) {
      return { error: RcpResponseUtil.buildHttpError(response, method), statusCode: statusCode, headers: headers };
    }
    const body = response.body;
    if (statusCode === 204 || !body || body.byteLength === 0) {
      return { data: undefined, statusCode: statusCode, headers: headers };
    }
    if (!RcpResponseUtil.isTextResponse(response)) {
      return { data: body as Object as E, statusCode: statusCode, headers: headers };
    }
    const text = RcpResponseUtil.getText(response);
    const parsed = RcpResponseUtil.tryParseJson(text);
    if (parsed.ok) {
      const value = parsed.value;
      if (cls && value !== null && typeof value === 'object') {
        return { data: plainToInstance(cls, value) as E, statusCode: statusCode, headers: headers };
      }
      return { data: value as E, statusCode: statusCode, headers: headers };
    }
    return { data: text as Object as E, statusCode: statusCode, headers: headers };
  }

  /**
   * 尝试解析 JSON,区分"解析失败"和"解析结果为 null/false"
   */
  static tryParseJson(text: string): ParsedJson {
    const trimmed = text.trim();
    if (trimmed === '') {
      return { ok: false, value: null };
    }
    try {
      return { ok: true, value: JSON.parse(trimmed) };
    } catch (e) {
      return { ok: false, value: null };
    }
  }

  /**
   * 从响应文本中提取业务编码,支持字符串、数字、布尔类型,支持嵌套对象(取第一个匹配)
   * @param text 响应文本
   * @param key 业务编码字段名,支持 a.b.c 形式的路径
   * @returns 找到则返回对应值,找不到返回 undefined
   */
  static extractValue(text: string, key: string): Object | null | undefined {
    if (!text || !key) {
      return undefined;
    }
    const parsed = RcpResponseUtil.tryParseJson(text);
    if (parsed.ok && parsed.value !== null && typeof parsed.value === 'object') {
      if (key.includes('.')) {
        let current: Object | null | undefined = parsed.value;
        for (const part of key.split('.')) {
          if (current === null || current === undefined || typeof current !== 'object') {
            return undefined;
          }
          current = (current as Record<string, Object | null>)[part];
        }
        return current;
      }
      return RcpResponseUtil.findKey(parsed.value, key, 0);
    }
    //非合法JSON时兜底使用正则
    const escaped = key.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const regex = new RegExp(`"${escaped}"\\s*:\\s*("(?:[^"\\\\]|\\\\.)*"|-?\\d+(?:\\.\\d+)?|true|false|null)`);
    const match = text.match(regex);
    if (!match) {
      return undefined;
    }
    const raw = RcpResponseUtil.tryParseJson(match[1]);
    return raw.ok ? raw.value : match[1];
  }

  private static findKey(obj: Object, key: string, depth: number): Object | null | undefined {
    if (depth > 8) {
      return undefined;
    }
    if (Array.isArray(obj)) {
      for (const item of obj as Object[]) {
        if (item !== null && typeof item === 'object') {
          const found = RcpResponseUtil.findKey(item, key, depth + 1);
          if (found !== undefined) {
            return found;
          }
        }
      }
      return undefined;
    }
    const record = obj as Record<string, Object | null>;
    if (Object.keys(record).includes(key)) {
      return record[key];
    }
    for (const value of Object.values(record)) {
      if (value !== null && typeof value === 'object') {
        const found = RcpResponseUtil.findKey(value, key, depth + 1);
        if (found !== undefined) {
          return found;
        }
      }
    }
    return undefined;
  }
}

/**
 * JSON 解析结果
 */
export interface ParsedJson {
  ok: boolean;
  value: Object | null;
}
