/**
 Copyright 2024 csx - @yunkss/ef_axios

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

import { BusinessError } from '@kit.BasicServicesKit';
import { AxiosError } from '@ohos/axios';
import { JSONObject } from '@yunkss/ef_json';


/**
 * @Author csx
 * @DateTime 2024/8/12 22:45
 * @TODO EfAxiosError  efAxios统一自定义异常
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_axios
 */
export class EfAxiosError implements BusinessError<Object> {
  /**
   * 错误码: 有响应时为HTTP状态码(如404/500);无响应时为系统网络错误码(如2300007 无法连接服务器),都取不到时为-1
   */
  code: number;
  /**
   * 服务端返回的响应体(3.0起有值),无响应时为空
   */
  data?: Object;
  /**
   * axios 的错误码字符串(3.0新增),如 ERR_BAD_RESPONSE、ECONNABORTED
   */
  axiosCode?: string;
  /**
   * 名称
   */
  name: string;
  /**
   * 消息
   */
  message: string;
  /**
   * 堆栈信息
   */
  stack?: string | undefined;

  constructor(code: number, name: string, message: string, stack?: string) {
    this.code = code;
    this.name = name;
    this.message = message;
    if (stack) {
      this.stack = stack;
    }
  }

  /**
   * 将 axios 抛出的异常转换为 EfAxiosError(3.0新增)
   * 2.x 直接 Number(error.code),而 axios 的 code 是 ERR_BAD_RESPONSE 这类字符串,结果总是 NaN
   */
  static from(error: Object): EfAxiosError {
    if (error instanceof EfAxiosError) {
      return error;
    }
    const e = error as AxiosError<Object, Object>;
    const status = e.response?.status;
    const numeric = Number(e.code);
    const code = status !== undefined ? status : (e.code !== undefined && !isNaN(numeric) ? numeric : -1);
    const result = new EfAxiosError(code, e.name ?? 'EfAxiosError', e.message ?? String(error), e.stack);
    if (e.code !== undefined && isNaN(numeric)) {
      result.axiosCode = e.code;
    }
    if (e.response?.data !== undefined && e.response?.data !== null) {
      result.data = e.response.data as Object;
    }
    return result;
  }

  toString(): string {
    return JSONObject.toJSONString(this);
  }

  getCode(): number {
    return this.code;
  }

  getName(): string {
    return this.name;
  }

  getMessage(): string {
    return this.message;
  }
}