/**
 Copyright 2024 csx - @yunkss/ef_crypto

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


import { StringBuilder } from '@yunkss/ef_core';
import { buffer } from '@kit.ArkTS';
import { SM2Convert } from '../encryption/sm2/SM2Convert';
import { Base64Util } from '@yunkss/ef_core';

/**
 * @Author csx
 * @DateTime 2024/3/18 21:29
 * @TODO StrAndUintUtil 字符串和Uint8Array工具类
 */
export class StrAndUintUtil {
  /**
   * 字符串转uint8Array
   * @param str  待转换字符串
   * @param coding  转换结果编码
   * @returns
   */
  static str2Uint8Array(str: string, coding: buffer.BufferEncoding) {
    return new Uint8Array(buffer.from(str, coding).buffer);
  }


  /**
   * 将字节流以16进制字符串输出
   * @param arr  Uint8Array数组
   * @param isC1C3C2  是否需要输出为C1C3C2格式的字符串，true需要
   * @returns 字符串
   */
  static unitArray2String(arr: Uint8Array, isC1C3C2?: boolean): string {
    //转换成可以读懂的字符串
    if (isC1C3C2) {
      return SM2Convert.toHex(SM2Convert.der2C1C3C2(arr, true));
    }
    return buffer.from(arr).toString('hex');
  }

  /**
   * 将字节流以16进制字符串输出-入参编码格式
   * @param arr  Uint8Array数组
   * @param coding
   * @returns 字符串
   */
  static unitArray2StrCoding(arr: Uint8Array, coding: buffer.BufferEncoding): string {
    return buffer.from(arr).toString(coding);
  }

  /**
   * 字节流转成可理解的字符串
   * @param array Uint8Array数组
   * @param isC1C3C2  是否需要输出为C1C3C2格式的字符串，true需要
   * @returns 字符串
   */
  static unit8ArrayToString(array: Uint8Array, isC1C3C2?: boolean): string {
    if (isC1C3C2) {
      array = SM2Convert.der2C1C3C2(array, true);
    }
    let sb = new StringBuilder();
    for (let i = 0; i < array.length; i++) {
      sb.append(String.fromCharCode(array[i]));
    }
    return sb.toString();
  }

  /**
   * 将字符串转换成uint8Array-加解密key
   * @param str  字符串
   * @param keyLen  编码长度
   * @param keyCoding key的编码格式
   * @returns
   */
  static strKey2Uint8Array(str: string, keyLen: number, keyCoding: buffer.BufferEncoding): Uint8Array {
    //判断编码类型
    if (keyCoding === 'base64') {
      //base64
      return Base64Util.decodeSync(str);
    }
    if (keyCoding === 'hex') {
      let arr = StrAndUintUtil.str2Uint8Array(str, 'hex');
      return StrAndUintUtil.arrNeedSplit(arr, str, keyLen);
    }
    if (keyCoding === 'utf8') {
      let arr = StrAndUintUtil.str2Uint8Array(str, 'utf8');
      return StrAndUintUtil.arrNeedSplit(arr, str, keyLen);
    }
    return new Uint8Array(buffer.from(str).buffer);
  }


  /**
   * 将字符串转换成uint8Array-加解密内容
   * @param str  字符串
   * @param keyLen  编码长度
   * @returns
   */
  static strContent2Uint8Array(str: string, coding: buffer.BufferEncoding): Uint8Array {
    //判断编码类型
    if (coding === 'base64') {
      //base64
      return Base64Util.decodeSync(str);
    }
    if (coding === 'hex') {
      return StrAndUintUtil.str2Uint8Array(str, 'hex');
    }
    if (coding === 'utf8') {
      return StrAndUintUtil.str2Uint8Array(str, 'utf8');
    }
    return new Uint8Array(buffer.from(str).buffer);
  }


  /**
   * 判断数组是否需要截取
   * @param arr  判断的数组
   * @param str  源字符串
   * @param keyLen  编码长度
   * @returns
   */
  static arrNeedSplit(arr: Uint8Array, str: string, keyLen: number): Uint8Array {
    if (arr.length != keyLen / 8) {
      //需要截取
      const hexString = str.match(/.{1,2}/g); // 将字符串按每两个字符分割为数组
      let arr = new Array<string>();
      hexString?.forEach((val) => {
        arr.push(val);
      })
      let byteArray: number[] = arr.map(byte => parseInt(byte, 16)); // 将每个十六进制字节转换为整数
      if (byteArray.length == 0) {
        let emptyArr = new Array<number>();
        for (let i = 0; i < keyLen / 8; i++) {
          emptyArr.push(0);
        }
        byteArray = emptyArr;
      }
      return new Uint8Array(byteArray);
    }
    return arr;
  }


  /**
   * 字符串转换为Uint8Array数组
   * @param str  字符串C1C3C2格式的,true为是
   * @param keyName 密钥长度
   * @param isC1C3C2 传入的字符串是否为
   * @returns Uint8Array数组
   */
  static stringToByteArray(str: string, keyName: number, isC1C3C2?: boolean): Uint8Array {
    if (isC1C3C2) {
      return SM2Convert.c1c3c22Der(StrAndUintUtil.hex2Uint8Array(str));
    }
    //判断是否为HarmonyOS自己生成的字符串,只包含小写a-z和数字
    if (str.length != keyName / 8) {
      const hexString = str.match(/.{1,2}/g); // 将字符串按每两个字符分割为数组
      let arr = new Array<string>();
      hexString?.forEach((val) => {
        arr.push(val);
      })
      let byteArray: number[] = arr.map(byte => parseInt(byte, 16)); // 将每个十六进制字节转换为整数
      if (byteArray.length == 0) {
        let emptyArr = new Array<number>();
        for (let i = 0; i < keyName / 8; i++) {
          emptyArr.push(0);
        }
        byteArray = emptyArr;
      }
      return new Uint8Array(byteArray);
    } else {
      return new Uint8Array(buffer.from(str, 'utf-8').buffer);
    }
  }

  /**
   * 可理解的字符串转成字节流
   * @param str  字符串
   * @param str  字符串C1C3C2格式的,true为是
   * @returns Uint8Array字节流
   */
  static stringToUnit8Array(str: string, isC1C3C2?: boolean): Uint8Array {
    let arr = Array<number>();
    for (let i = 0, j = str.length; i < j; ++i) {
      arr.push(str.charCodeAt(i));
    }
    if (isC1C3C2) {
      return SM2Convert.c1c3c22Der(new Uint8Array(arr));
    }
    return new Uint8Array(arr);
  }

  /**
   * 是否为合法的16进制字符串
   */
  static isHex(str: string): boolean {
    return str.length % 2 === 0 && /^[0-9a-fA-F]+$/.test(str);
  }

  /**
   * 16进制字符串转字节数组(密文、签名、DER格式密钥均为16进制)
   */
  static hex2Uint8Array(str: string): Uint8Array {
    return StrAndUintUtil.str2Uint8Array(str.trim(), 'hex');
  }

  /**
   * 对称密钥/IV 字符串转字节数组,按长度自动识别编码(3.0新增,与 Java 常见写法保持一致):
   *  1. 字符串长度等于所需字节数 -> 按 utf8 处理(如 Java 中 "1234567890abcdef".getBytes())
   *  2. 长度为所需字节数的2倍且为16进制 -> 按 hex 处理
   *  3. base64 解码后长度等于所需字节数 -> 按 base64 处理
   *  4. 其他情况沿用 2.x 的处理方式
   * @param str 密钥或IV
   * @param byteLen 所需字节数,如 AES256 密钥为32,IV为16
   */
  static symKey2Uint8Array(str: string, byteLen: number): Uint8Array {
    const utf8 = StrAndUintUtil.str2Uint8Array(str, 'utf8');
    if (utf8.length === byteLen) {
      return utf8;
    }
    if (str.length === byteLen * 2 && StrAndUintUtil.isHex(str)) {
      return StrAndUintUtil.hex2Uint8Array(str);
    }
    if (/^[A-Za-z0-9+/]+={0,2}$/.test(str)) {
      try {
        const b64 = Base64Util.decodeSync(str);
        if (b64.length === byteLen) {
          return b64;
        }
      } catch (e) {
        //不是base64
      }
    }
    return StrAndUintUtil.stringToByteArray(str, byteLen * 8);
  }
}