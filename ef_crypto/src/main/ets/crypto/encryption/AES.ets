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

import crypto from '@ohos.security.cryptoFramework';
import { util } from '@kit.ArkTS';
import { StrAndUintUtil } from '../util/StrAndUintUtil';
import { RandomUtil } from '@yunkss/ef_core';
import { CryptoUtil } from '../util/CryptoUtil';
import { CryptoSyncUtil } from '../util/CryptoSyncUtil';


/**
 * @Author csx
 * @DateTime 2024/3/18 10:39:03
 * @TODO AES
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_crypto
 */
export class AES {

  /**
   * 生成AES的对称密钥
   * @returns AES密钥
   */
  static async generateAESKey(): Promise<string> {
    return CryptoUtil.generateSymKey('AES256');
  }

  /**
   * 生成AES的对称密钥-128位
   * @returns AES密钥-128位
   */
  static async generateAESKey128(): Promise<string> {
    return CryptoUtil.generateSymKey('AES128');
  }


  /**
   * 加密-GCM模式(3.0起输出 IV(12字节)+密文+authTag(16字节),可跨设备/跨进程解密,与Java AES/GCM/NoPadding兼容)
   * @param str  待加密的字符串
   * @param aesKey   AES密钥
   * @returns
   */
  static async encodeGCM(str: string, aesKey: string): Promise<string> {
    let symKey = await CryptoUtil.convertKeyFromStr(aesKey, 'AES256', 256);
    let encode = new util.TextEncoder();
    let result = CryptoSyncUtil.gcmEncrypt(encode.encodeInto(str), symKey, 'AES256|GCM|NoPadding');
    return StrAndUintUtil.unitArray2String(result);
  }

  /**
   * 加密-CBC模式
   * @param str  待加密的字符串
   * @param aesKey   AES密钥
   * @param iv   iv偏移量字符串
   * @returns
   */
  static async encodeCBC(str: string, aesKey: string, iv: string): Promise<string> {
    return CryptoUtil.encodeCBC(str, aesKey, iv, 'AES256', 'AES256|CBC|PKCS7', 256);
  }

  /**
   * 加密-CBC模式-128位
   * @param str  待加密的字符串
   * @param aesKey   AES密钥
   * @param iv   iv偏移量字符串
   * @returns
   */
  static async encodeCBC128(str: string, aesKey: string, iv: string): Promise<string> {
    return CryptoUtil.encodeCBC(str, aesKey, iv, 'AES128', 'AES128|CBC|PKCS7', 128);
  }

  /**
   * 加密-ECB模式
   * @param str  待加密的字符串
   * @param aesKey   AES密钥
   * @returns
   */
  static async encodeECB(str: string, aesKey: string): Promise<string> {
    return CryptoUtil.encodeECB(str, aesKey, 'AES256', 'AES256|ECB|PKCS7', 256);
  }

  /**
   * 加密-ECB模式-128位
   * @param str  待加密的字符串
   * @param aesKey   AES密钥-128位
   * @returns
   */
  static async encodeECB128(str: string, aesKey: string): Promise<string> {
    return CryptoUtil.encodeECB(str, aesKey, 'AES128', 'AES128|ECB|PKCS7', 128);
  }


  /**
   * 解密-GCM模式(入参格式为 IV(12字节)+密文+authTag(16字节))
   * @param str  加密的字符串
   * @param aesKey  AES密钥
   */
  static async decodeGCM(str: string, aesKey: string): Promise<string> {
    let symKey = await CryptoUtil.convertKeyFromStr(aesKey, 'AES256', 256);
    let plain = CryptoSyncUtil.gcmDecrypt(StrAndUintUtil.hex2Uint8Array(str), symKey, 'AES256|GCM|NoPadding');
    let decode = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    return decode.decodeToString(plain);
  }

  /**
   * 解密-CBC模式
   * @param str  加密的字符串
   * @param aesKey AES密钥
   * @param iv  iv偏移量字符串
   * @returns
   */
  static async decodeCBC(str: string, aesKey: string, iv: string): Promise<string> {
    return CryptoUtil.decodeCBC(str, aesKey, iv, 'AES256', 'AES256|CBC|PKCS7', 256);
  }

  /**
   * 解密-CBC模式-128位
   * @param str  加密的字符串
   * @param aesKey AES密钥
   * @param iv  iv偏移量字符串
   * @returns
   */
  static async decodeCBC128(str: string, aesKey: string, iv: string): Promise<string> {
    return CryptoUtil.decodeCBC(str, aesKey, iv, 'AES128', 'AES128|CBC|PKCS7', 128);
  }

  /**
   * 解密-ECB模式
   * @param str  加密的字符串
   * @param aesKey AES密钥
   * @returns
   */
  static async decodeECB(str: string, aesKey: string): Promise<string> {
    return CryptoUtil.decodeECB(str, aesKey, 'AES256', 'AES256|ECB|PKCS7', 256);
  }

  /**
   * 解密-ECB模式-128位
   * @param str  加密的字符串
   * @param aesKey AES密钥-128位
   * @returns
   */
  static async decodeECB128(str: string, aesKey: string): Promise<string> {
    return CryptoUtil.decodeECB(str, aesKey, 'AES128', 'AES128|ECB|PKCS7', 128);
  }
}