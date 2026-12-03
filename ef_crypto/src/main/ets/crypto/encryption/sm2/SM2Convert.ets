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
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { buffer } from '@kit.ArkTS';

/**
 * @Author csx
 * @DateTime 2024/3/18 10:14:04
 * @TODO SM2Convert SM2密文 ASN.1(DER) 与 C1C3C2 / C1C2C3 裸格式互转
 * 3.0 起基于系统 cryptoFramework.SM2CryptoUtil 实现,修复坐标或C2长度特殊时转换出错、结果中出现 undefined 的问题。
 * 裸格式说明: C1 = 04 || x(32字节) || y(32字节), C3 = SM3摘要(32字节), C2 = 密文
 *  - Java(BouncyCastle) 默认输出带 04 前缀的裸格式,转换为裸格式时默认带 04
 *  - 裸格式转 DER 时,带不带 04 前缀都可以
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_crypto
 */
export class SM2Convert {
  /**
   * ASN.1(DER) 密文转 C1C3C2 裸格式
   * @param der DER格式密文
   * @param with04 结果是否带 04 前缀,默认 true(与 Java 一致)
   */
  static der2C1C3C2(der: Uint8Array, with04: boolean = true): Uint8Array {
    return SM2Convert.der2Raw(der, true, with04);
  }

  /**
   * ASN.1(DER) 密文转 C1C2C3 裸格式
   * @param der DER格式密文
   * @param with04 结果是否带 04 前缀,默认 true
   */
  static der2C1C2C3(der: Uint8Array, with04: boolean = true): Uint8Array {
    return SM2Convert.der2Raw(der, false, with04);
  }

  /**
   * C1C3C2 裸格式密文转 ASN.1(DER),带不带 04 前缀均可
   */
  static c1c3c22Der(raw: Uint8Array): Uint8Array {
    return SM2Convert.raw2Der(raw, true);
  }

  /**
   * C1C2C3 裸格式密文转 ASN.1(DER),带不带 04 前缀均可
   */
  static c1c2c32Der(raw: Uint8Array): Uint8Array {
    return SM2Convert.raw2Der(raw, false);
  }

  /**
   * 16进制 DER 密文转 16进制 C1C3C2(带04前缀)
   */
  static derHex2C1C3C2Hex(derHex: string, with04: boolean = true): string {
    return SM2Convert.toHex(SM2Convert.der2C1C3C2(SM2Convert.fromHex(derHex), with04));
  }

  /**
   * 16进制 C1C3C2 密文转 16进制 DER
   */
  static c1c3c2Hex2DerHex(rawHex: string): string {
    return SM2Convert.toHex(SM2Convert.c1c3c22Der(SM2Convert.fromHex(rawHex)));
  }

  /**
   * 兼容 2.x: C1C3C2(16进制) 转 ASN.1(16进制)
   */
  i2dSM2(primal_data: string): string {
    return SM2Convert.c1c3c2Hex2DerHex(primal_data);
  }

  /**
   * 兼容 2.x: C1C2C3(16进制) 转 ASN.1(16进制)
   */
  i2cSM2(primal_data: string): string {
    return SM2Convert.toHex(SM2Convert.c1c2c32Der(SM2Convert.fromHex(primal_data)));
  }

  /**
   * 兼容 2.x: ASN.1(16进制) 转 C1C3C2(16进制,不带04前缀,与2.x保持一致)
   */
  d2i(standard_data: string): string {
    return SM2Convert.derHex2C1C3C2Hex(standard_data, false);
  }

  /**
   * 兼容 2.x: ASN.1(16进制) 转 C1C2C3(16进制,不带04前缀,与2.x保持一致)
   */
  d2c(standard_data: string): string {
    return SM2Convert.toHex(SM2Convert.der2C1C2C3(SM2Convert.fromHex(standard_data), false));
  }

  private static der2Raw(der: Uint8Array, c1c3c2: boolean, with04: boolean): Uint8Array {
    const spec = cryptoFramework.SM2CryptoUtil.getCipherTextSpec({ data: der }, 'C1C3C2');
    const x = SM2Convert.bigint2Bytes(spec.xCoordinate, 32);
    const y = SM2Convert.bigint2Bytes(spec.yCoordinate, 32);
    const parts: Uint8Array[] = with04 ? [new Uint8Array([0x04]), x, y] : [x, y];
    if (c1c3c2) {
      parts.push(spec.hashData, spec.cipherTextData);
    } else {
      parts.push(spec.cipherTextData, spec.hashData);
    }
    return SM2Convert.concat(parts);
  }

  private static raw2Der(raw: Uint8Array, c1c3c2: boolean): Uint8Array {
    let data = raw;
    //C1(64) + C3(32) + C2(至少1字节),带04前缀时去掉前缀
    if (data.length >= 98 && data[0] === 0x04) {
      data = data.subarray(1);
    }
    if (data.length < 97) {
      throw new Error('[ef_crypto] SM2密文长度不正确,至少需要97字节(不含04前缀)');
    }
    const x = data.subarray(0, 32);
    const y = data.subarray(32, 64);
    let hash: Uint8Array;
    let cipher: Uint8Array;
    if (c1c3c2) {
      hash = data.subarray(64, 96);
      cipher = data.subarray(96);
    } else {
      cipher = data.subarray(64, data.length - 32);
      hash = data.subarray(data.length - 32);
    }
    const spec: cryptoFramework.SM2CipherTextSpec = {
      xCoordinate: SM2Convert.bytes2Bigint(x),
      yCoordinate: SM2Convert.bytes2Bigint(y),
      cipherTextData: new Uint8Array(cipher),
      hashData: new Uint8Array(hash)
    };
    return cryptoFramework.SM2CryptoUtil.genCipherTextBySpec(spec, 'C1C3C2').data;
  }

  private static bigint2Bytes(value: bigint, len: number): Uint8Array {
    let hex = value.toString(16);
    if (hex.length > len * 2) {
      hex = hex.slice(hex.length - len * 2);
    }
    return SM2Convert.fromHex(hex.padStart(len * 2, '0'));
  }

  private static bytes2Bigint(bytes: Uint8Array): bigint {
    return BigInt('0x' + (SM2Convert.toHex(bytes) || '0'));
  }

  private static concat(parts: Uint8Array[]): Uint8Array {
    let total = 0;
    parts.forEach((p) => total += p.length);
    const result = new Uint8Array(total);
    let offset = 0;
    parts.forEach((p) => {
      result.set(p, offset);
      offset += p.length;
    });
    return result;
  }

  static toHex(bytes: Uint8Array): string {
    return buffer.from(bytes).toString('hex');
  }

  static fromHex(hex: string): Uint8Array {
    return new Uint8Array(buffer.from(hex.trim(), 'hex').buffer);
  }
}
