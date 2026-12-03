/**
 Copyright 2024 csx - @yunkss/ef_json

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
 * @DateTime 2026/12/03
 * @TODO JSONCore ef_json 内部公共处理(3.0新增)
 */
export class JSONCore {
  /**
   * 只转义 JSON 字符串字面量内部的换行/回车/制表符,字符串外的格式化换行保持不变
   * (2.x 会把所有换行替换成 \n,导致带缩进格式的 JSON 解析失败)
   */
  static normalize(jsonStr: string): string {
    let result = '';
    let inString = false;
    let escaped = false;
    for (let i = 0; i < jsonStr.length; i++) {
      const ch = jsonStr.charAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
          result += ch;
          continue;
        }
        if (ch === '\\') {
          escaped = true;
          result += ch;
          continue;
        }
        if (ch === '"') {
          inString = false;
          result += ch;
          continue;
        }
        if (ch === '\n') {
          result += '\\n';
        } else if (ch === '\r') {
          result += '\\r';
        } else if (ch === '\t') {
          result += '\\t';
        } else {
          result += ch;
        }
      } else {
        if (ch === '"') {
          inString = true;
        }
        result += ch;
      }
    }
    return result;
  }

  /**
   * 严格的日期字符串判断,只认带分隔符的日期,避免手机号、身份证号、纯数字被当成日期
   * 支持: yyyy-MM-dd、yyyy/MM/dd、yyyy-MM-dd HH:mm(:ss)、ISO8601(yyyy-MM-ddTHH:mm:ss(.SSS)(Z|+08:00))
   */
  static isDateLike(value: string): boolean {
    if (typeof value !== 'string' || value.length < 10 || value.length > 35) {
      return false;
    }
    const regex =
      /^\d{4}([-/])(0[1-9]|1[0-2])\1(0[1-9]|[12]\d|3[01])([ T]([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d{1,3})?)?(Z|[+-]\d{2}:?\d{2})?)?$/;
    if (!regex.test(value)) {
      return false;
    }
    return !isNaN(new Date(value.replace(/\//g, '-').replace(' ', 'T')).getTime());
  }

  /**
   * 输出合法的 JSON 字符串字面量(转义引号、换行等)
   */
  static quote(value: string): string {
    return JSON.stringify(value) ?? '""';
  }
}
