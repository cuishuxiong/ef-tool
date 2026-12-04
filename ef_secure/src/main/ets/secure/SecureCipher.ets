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

import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { CryptoSyncUtil, SM2Sync } from '@yunkss/ef_crypto';
import { efSecureConfig } from './efSecureConfig';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO SecureCipher 加密通道用到的国密运算(SM2加密、SM4-GCM/CBC、HMAC-SM3、随机数、编码转换)
 * SM2/SM4-GCM 复用 ef_crypto 2.0.0 已与Java互通测试过的实现;HMAC-SM3 需要指定密钥,直接调用系统密码框架
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export class SecureCipher {
  /**
   * 16进制字符表
   */
  private static readonly HEX: string = '0123456789abcdef';

  /**
   * 生成安全随机字节
   * @param len 字节长度
   * @returns 随机字节
   */
  static randomBytes(len: number): Uint8Array {
    return cryptoFramework.createRandom().generateRandomSync(len).data;
  }

  /**
   * 生成16进制随机串(nonce使用)
   * @param len 字节长度,输出长度为2倍
   * @returns 小写16进制字符串
   */
  static randomHex(len: number): string {
    return SecureCipher.toHex(SecureCipher.randomBytes(len));
  }

  /**
   * 字节转小写16进制
   * @param bytes 字节
   * @returns 16进制字符串
   */
  static toHex(bytes: Uint8Array): string {
    let out = '';
    for (let i = 0; i < bytes.length; i++) {
      out += SecureCipher.HEX.charAt((bytes[i] >> 4) & 0x0f) + SecureCipher.HEX.charAt(bytes[i] & 0x0f);
    }
    return out;
  }

  /**
   * 16进制转字节
   * @param hex 16进制字符串
   * @returns 字节
   */
  static fromHex(hex: string): Uint8Array {
    const clean = hex.length % 2 === 0 ? hex : '0' + hex;
    const out = new Uint8Array(clean.length / 2);
    for (let i = 0; i < out.length; i++) {
      out[i] = parseInt(clean.substring(i * 2, i * 2 + 2), 16);
    }
    return out;
  }

  /**
   * 字符串按UTF-8转字节
   */
  static utf8(text: string): Uint8Array {
    return new util.TextEncoder().encodeInto(text);
  }

  /**
   * 字节按UTF-8转字符串
   */
  static fromUtf8(bytes: Uint8Array): string {
    return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
  }

  /**
   * 字节转base64
   */
  static toBase64(bytes: Uint8Array): string {
    return new util.Base64Helper().encodeToStringSync(bytes);
  }

  /**
   * base64转字节
   */
  static fromBase64(text: string): Uint8Array {
    return new util.Base64Helper().decodeSync(text);
  }

  /**
   * 拼接两段字节
   */
  static concat(a: Uint8Array, b: Uint8Array): Uint8Array {
    const out = new Uint8Array(a.length + b.length);
    out.set(a, 0);
    out.set(b, a.length);
    return out;
  }

  /**
   * 把用户传入的各种格式的SM2公钥统一转换为 ef_crypto 使用的16进制ASN.1(X509)格式
   * @param pubKey 04开头130位hex / 128位hex / 3059开头的hex / base64 / PEM
   * @returns 转换后的公钥,无法识别时返回空字符串
   */
  static normalizeSM2PubKey(pubKey: string): string {
    //1.去掉PEM头尾和空白
    let key = pubKey.replace(/-----(BEGIN|END)[A-Z ]*-----/g, '').replace(/\s+/g, '');
    if (key.length === 0) {
      return '';
    }
    //2.纯16进制
    if (/^[0-9a-fA-F]+$/.test(key)) {
      key = key.toLowerCase();
      if (key.length === 128) {
        key = '04' + key;
      }
      if (key.length === 130 && key.startsWith('04')) {
        return SM2Sync.convertSM2PubKey(key);
      }
      if (key.startsWith('30')) {
        return key;
      }
      return '';
    }
    //3.base64格式的X509公钥
    try {
      const der = SecureCipher.toHex(SecureCipher.fromBase64(key));
      return der.startsWith('30') ? der : '';
    } catch (e) {
      return '';
    }
  }

  /**
   * SM2公钥加密,输出与Java/BouncyCastle一致的 C1C3C2(04开头) 16进制密文
   * @param plain 明文
   * @param pubKeyDerHex normalizeSM2PubKey 转换后的公钥
   * @returns 16进制密文
   */
  static sm2Encrypt(plain: string, pubKeyDerHex: string): string {
    return SM2Sync.encode(plain, pubKeyDerHex, 'hex', 'hex', true);
  }

  /**
   * 将会话密钥字节转换为SM4密钥对象
   */
  private static sm4Key(key: Uint8Array): cryptoFramework.SymKey {
    return cryptoFramework.createSymKeyGenerator('SM4_128').convertKeySync({ data: key });
  }

  /**
   * SM4加密
   * GCM: IV(12字节) || 密文 || authTag(16字节),与Java SM4/GCM/NoPadding一致
   * CBC: IV(16字节) || 密文(PKCS7填充),与Java SM4/CBC/PKCS7Padding一致
   * @param mode 加密模式
   * @param key 16字节SM4密钥
   * @param plain 明文字节
   * @returns 密文字节
   */
  static sm4Encrypt(mode: efSecureConfig.secureMode, key: Uint8Array, plain: Uint8Array): Uint8Array {
    const symKey = SecureCipher.sm4Key(key);
    if (mode === 'SM4-CBC') {
      //CBC每次使用随机IV,放在密文最前面
      const iv = SecureCipher.randomBytes(16);
      const cipher = cryptoFramework.createCipher('SM4_128|CBC|PKCS7');
      const ivSpec: cryptoFramework.IvParamsSpec = { algName: 'IvParamsSpec', iv: { data: iv } };
      cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, ivSpec);
      const out = cipher.doFinalSync({ data: plain });
      return SecureCipher.concat(iv, out.data);
    }
    //GCM复用ef_crypto的实现
    return CryptoSyncUtil.gcmEncrypt(plain, symKey, 'SM4_128|GCM|NoPadding');
  }

  /**
   * SM4解密,格式同 sm4Encrypt
   * @param mode 加密模式
   * @param key 16字节SM4密钥
   * @param data 密文字节
   * @returns 明文字节
   */
  static sm4Decrypt(mode: efSecureConfig.secureMode, key: Uint8Array, data: Uint8Array): Uint8Array {
    const symKey = SecureCipher.sm4Key(key);
    if (mode === 'SM4-CBC') {
      if (data.length < 32) {
        throw new Error('SM4-CBC密文长度不正确');
      }
      const iv = data.slice(0, 16);
      const cipher = cryptoFramework.createCipher('SM4_128|CBC|PKCS7');
      const ivSpec: cryptoFramework.IvParamsSpec = { algName: 'IvParamsSpec', iv: { data: iv } };
      cipher.initSync(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, ivSpec);
      return cipher.doFinalSync({ data: data.slice(16) }).data;
    }
    return CryptoSyncUtil.gcmDecrypt(data, symKey, 'SM4_128|GCM|NoPadding');
  }

  /**
   * HMAC-SM3 签名
   * 注:ef_crypto 2.0.0 的 SM3Sync.hmac 每次使用随机密钥,不能用于双方校验,这里单独实现
   * @param key 签名密钥
   * @param text 签名串(UTF-8)
   * @returns 小写16进制签名
   */
  static hmacSM3(key: Uint8Array, text: string): string {
    const macKey = cryptoFramework.createSymKeyGenerator('HMAC').convertKeySync({ data: key });
    const mac = cryptoFramework.createMac('SM3');
    mac.initSync(macKey);
    mac.updateSync({ data: SecureCipher.utf8(text) });
    return SecureCipher.toHex(mac.doFinalSync().data);
  }

  /**
   * SM3摘要
   * @param text 字符串(UTF-8)
   * @returns 小写16进制摘要
   */
  static sm3(text: string): string {
    const md = cryptoFramework.createMd('SM3');
    md.updateSync({ data: SecureCipher.utf8(text) });
    return SecureCipher.toHex(md.digestSync().data);
  }

  /**
   * 固定耗时比较两个字符串,防止时序攻击
   */
  static safeEquals(a: string, b: string): boolean {
    if (a.length !== b.length) {
      return false;
    }
    let diff = 0;
    for (let i = 0; i < a.length; i++) {
      diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
    }
    return diff === 0;
  }
}
