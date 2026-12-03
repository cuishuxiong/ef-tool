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

import { DateConst, DateUtil } from '@yunkss/ef_core';
import { plainToInstance, ClassConstructor } from 'class-transformer';
import { JSONCore } from './JSONCore';

/**
 * @Author csx
 * @DateTime 2023/12/29 20:10
 * @TODO JSONUtil   各种json转换工具类
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_json
 */
export class JSONUtil {
  /**
   * 将传入的json对象格式化成json字符串
   * @param object 待转换的对象
   * @param formatStr 字符串格式化模版
   * @returns
   * @deprecated 使用JSONObject或者JSONArray/JSONArrayList 方法代替
   */
  static toJSONString(object: Object, formatStr?: string): string {
    //3.0: 先转换成普通对象再统一序列化一次(2.x 会对嵌套对象重复序列化,数字也会变成字符串)
    return JSON.stringify(JSONUtil.toPlain(object, formatStr ?? DateConst.YMD_HLINE));
  }

  private static toPlain(value: Object | null | undefined, formatStr: string): Object | null {
    if (value === null || value === undefined) {
      return null;
    }
    if (value instanceof Date) {
      return DateUtil.format(value, formatStr);
    }
    if (value instanceof Map) {
      let obj: Record<string, Object | null> = {};
      (value as Map<Object, Object>).forEach((val: Object, key: Object) => {
        obj[String(key)] = JSONUtil.toPlain(val, formatStr);
      });
      return obj;
    }
    if (Array.isArray(value)) {
      return (value as Object[]).map((item: Object) => JSONUtil.toPlain(item, formatStr));
    }
    if (typeof value === 'object') {
      let obj: Record<string, Object | null> = {};
      Object.entries(value as Record<string, Object>).forEach((entry) => {
        obj[entry[0]] = JSONUtil.toPlain(entry[1], formatStr);
      });
      return obj;
    }
    return value;
  }



  /**
   *将传入的json字符串格式化为Object对象
   * @param jsonStr
   * @returns
   * @deprecated 使用JSONObject或者JSONArray/JSONArrayList 方法代替
   */
  static parse(jsonStr: string): Object {
    return JSON.parse(jsonStr);
  }

  /**
   * 将传入的json字符串格式化为指定的实体对象,如果实体中有日期类型默认为yyyy-MM-dd，并且支持嵌套类
   * @param jsonStr  待转换字符串
   * @param formatStr 字符串格式化模版
   * @deprecated 使用JSONObject或者JSONArray/JSONArrayList 方法代替
   */
  static parseObject<T>(jsonStr: string, formatStr?: string, cls?: ClassConstructor<T>): T {
    let data = JSONUtil.fromPlain(JSON.parse(JSONCore.normalize(jsonStr)) as Object, formatStr ?? DateConst.YMD_HLINE);
    if (cls) {
      return plainToInstance(cls, data as Object) as T;
    }
    return data as T;
  }

  /**
   * 3.0: 只对严格匹配的日期字符串做格式化,数字字符串、布尔字符串、字符串数组保持原样
   */
  private static fromPlain(value: Object | null, formatStr: string): Object | null {
    if (value === null || value === undefined) {
      return null;
    }
    if (Array.isArray(value)) {
      return (value as Object[]).map((item: Object) => JSONUtil.fromPlain(item, formatStr));
    }
    if (typeof value === 'object') {
      let obj: Record<string, Object | null> = {};
      Object.entries(value as Record<string, Object>).forEach((entry) => {
        obj[entry[0]] = JSONUtil.fromPlain(entry[1], formatStr);
      });
      return obj;
    }
    if (typeof value === 'string' && JSONCore.isDateLike(value as string)) {
      return DateUtil.formatDate(value as string, formatStr);
    }
    return value;
  }



  /**
   * 将传入的json字符串格式化为指定的实体对象集合
   * @param jsonStr
   * @param formatStr 字符串格式化模版
   * @returns
   * @deprecated 使用JSONObject或者JSONArray/JSONArrayList 方法代替
   */
  static parseArray<T>(jsonStr: string, formatStr?: string, cls?: ClassConstructor<T>): Array<T> {
    let arr = JSONUtil.fromPlain(JSON.parse(JSONCore.normalize(jsonStr)) as Object, formatStr ?? DateConst.YMD_HLINE);
    if (!Array.isArray(arr)) {
      return new Array<T>();
    }
    if (cls) {
      return (arr as Object[]).map((item: Object) => plainToInstance(cls, item) as T);
    }
    return arr as Array<T>;
  }


  /**
   * 将字符串格式Array转换成Array数组
   * @param str 待验证字符串
   * @returns
   */
  public static parseStringArray(jsonStr: string): Array<Object> {
    const arr: Object = JSON.parse(JSONCore.normalize(jsonStr));
    if (!Array.isArray(arr)) {
      return new Array<Object>();
    }
    //元素是JSON字符串时再解析一次,其他元素(普通字符串/数字/对象)原样返回
    return (arr as Object[]).map((item: Object): Object => {
      if (typeof item === 'string' && JSONUtil.isJSONString(item as string) &&
        ((item as string).trim().startsWith('{') || (item as string).trim().startsWith('['))) {
        return JSON.parse(item as string) as Object;
      }
      return item;
    });
  }


  /**
   * 判断传入的字符串是否是布尔类型
   * @param str
   * @returns
   */
  public static isBoolean(str: string): boolean {
    return typeof str === 'boolean' || str === 'true' || str === 'false';
  }

  /**
   * 判断是否是字符串格式Array
   * @param str 待验证字符串
   * @returns
   */
  public static isJSONStringArray(str: string): boolean {
    try {
      const jsonArray: Record<string, Object> = JSON.parse(str);
      if (!Array.isArray(jsonArray)) {
        return false;
      }
      for (let key of Object.entries(jsonArray as Record<string, Object>)) {
        if (!JSONUtil.isJSONString(key[1] as string)) {
          return false;
        }
      }
      return true;
    } catch (error) {
      return false;
    }
  }

  /**
   * 判断是否是json数组
   * @param str
   * @returns
   */
  public static isJSONArray(str: string): boolean {
    try {
      const jsonArray: Record<string, Object> = JSON.parse(str);
      if (!Array.isArray(jsonArray)) {
        return false;
      }
      return true;
    } catch (error) {
      return false;
    }
  }

  /**
   * 判断是否是字符串格式json
   * @param str 待验证字符串
   * @returns
   */
  public static isJSONString(str: string): boolean {
    try {
      JSON.parse(str);
      return true;
    } catch (error) {
      return false;
    }
  }

  /**
   * 是否是字符串
   * @param str 待验证字符串
   * @returns
   */
  public static isNumber(str: string): boolean {
    return /^-?\d+(\.\d+)?$/.test(str);
  }
}