/**
 * ef_crypto 回归 + 与 Java(BouncyCastle) 互通测试。
 * 1. mock 服务下发 Java 生成的 fixtures(tools/crypto-interop/CryptoInterop.java gen)
 * 2. 设备端解密/验签 Java 数据,并把自己的密文和签名回传
 * 3. 在电脑上执行 CryptoInterop verify 校验设备端数据
 * 结果输出到 hilog(tag: EFVERIFY)
 */
import { efRcp, efRcpClientApi, SM2, SM2Sync, AES, AESSync, RSA, SM2Convert } from '@yunkss/eftool';
import { hilog } from '@kit.PerformanceAnalysisKit';

class Fixtures {
  plain: string = '';
  sm2Pub: string = '';
  sm2Pri: string = '';
  sm2Cipher: string = '';
  sm2Sign: string = '';
  aesKey: string = '';
  aesIv: string = '';
  aesCbc: string = '';
  aesGcm: string = '';
}

class DeviceResult {
  sm2Cipher: string = '';
  sm2Sign: string = '';
  sm2DevicePub: string = '';
  rsaSign: string = '';
  rsaPub: string = '';
  aesGcm: string = '';
  aesCbc: string = '';
}

export class CryptoRegression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${detail.slice(0, 120)}`;
    if (!ok) {
      CryptoRegression.failed++;
    }
    CryptoRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static async attempt(name: string, fn: () => Promise<boolean>, detail: () => string = () => ''): Promise<void> {
    try {
      const ok = await fn();
      CryptoRegression.check(name, ok, ok ? '' : detail());
    } catch (e) {
      CryptoRegression.check(name, false, `异常 ${(e as Error).message ?? JSON.stringify(e)}`);
    }
  }

  static async run(baseURL: string): Promise<string> {
    CryptoRegression.lines = [];
    CryptoRegression.failed = 0;
    efRcp.setBaseURL(baseURL).disableLoading().create();
    const res = await efRcpClientApi.get<Fixtures>({ url: '/api/test/crypto/fixtures' });
    const f = res.data;
    if (!f) {
      return '获取fixtures失败 ' + JSON.stringify(res.error);
    }
    const out = new DeviceResult();
    const priKey = await SM2.convertSM2PriKey(f.sm2Pri);
    const pubKey = await SM2.convertSM2PubKey(f.sm2Pub);

    // ---- Java -> 设备 ----
    let dec = '';
    await CryptoRegression.attempt('SM2解密Java的C1C3C2', async () => {
      dec = await SM2.decode(f.sm2Cipher, priKey, true);
      return dec === f.plain;
    }, () => dec);
    await CryptoRegression.attempt('SM2Sync解密Java的C1C3C2', async () => {
      dec = SM2Sync.decode(f.sm2Cipher, priKey, 'hex', 'hex', true);
      return dec === f.plain;
    }, () => dec);
    await CryptoRegression.attempt('SM2解密不带04前缀', async () => {
      dec = await SM2.decode(f.sm2Cipher.slice(2), priKey, true);
      return dec === f.plain;
    }, () => dec);
    await CryptoRegression.attempt('SM2验证Java签名', async () => await SM2.verify(f.sm2Sign, f.plain, pubKey) === true);
    await CryptoRegression.attempt('SM2验证篡改数据返回false',
      async () => await SM2.verify(f.sm2Sign, f.plain + 'x', pubKey) === false);
    await CryptoRegression.attempt('AES-CBC解密Java', async () => {
      dec = await AES.decodeCBC(f.aesCbc, f.aesKey, f.aesIv);
      return dec === f.plain;
    }, () => dec);
    await CryptoRegression.attempt('AESSync-CBC解密Java', async () => {
      dec = AESSync.decodeCBC(f.aesCbc, f.aesKey, f.aesIv, 'utf8', 'hex');
      return dec === f.plain;
    }, () => dec);
    await CryptoRegression.attempt('AES-GCM解密Java', async () => {
      dec = await AES.decodeGCM(f.aesGcm, f.aesKey);
      return dec === f.plain;
    }, () => dec);

    // ---- 设备 -> Java(结果回传后由 CryptoInterop verify 校验) ----
    await CryptoRegression.attempt('AES-CBC与Java结果一致', async () => {
      out.aesCbc = await AES.encodeCBC(f.plain, f.aesKey, f.aesIv);
      return out.aesCbc === f.aesCbc;
    }, () => out.aesCbc);
    await CryptoRegression.attempt('AESSync-CBC与Java结果一致', async () => {
      return AESSync.encodeCBC(f.plain, f.aesKey, f.aesIv, 'utf8', 'hex') === f.aesCbc;
    });
    await CryptoRegression.attempt('AES-GCM本机往返', async () => {
      out.aesGcm = await AES.encodeGCM(f.plain, f.aesKey);
      return await AES.decodeGCM(out.aesGcm, f.aesKey) === f.plain;
    });
    await CryptoRegression.attempt('AESSync-GCM往返', async () => {
      const g = AESSync.encodeGCM(f.plain, f.aesKey, 'utf8', 'base64');
      return AESSync.decodeGCM(g, f.aesKey, 'utf8', 'base64') === f.plain;
    });
    // AES-192 的 IV 必须是 16 字节(只有 3DES 是 8 字节)
    await CryptoRegression.attempt('AESSync-CBC192往返', async () => {
      const k192 = AESSync.generateAESKey192('base64');
      const iv16 = '1234567890abcdef';
      const c = AESSync.encodeCBC192(f.plain, k192, iv16, 'base64', 'hex');
      return AESSync.decodeCBC192(c, k192, iv16, 'base64', 'hex') === f.plain;
    });
    await CryptoRegression.attempt('SM2加密C1C3C2(04开头)', async () => {
      out.sm2Cipher = await SM2.encode(f.plain, pubKey, true);
      return out.sm2Cipher.startsWith('04') && await SM2.decode(out.sm2Cipher, priKey, true) === f.plain;
    }, () => out.sm2Cipher.slice(0, 20));
    // 2.x 偶现 undefined: 坐标或长度特殊时手写ASN.1解析出错,这里循环验证
    let badRound = '';
    await CryptoRegression.attempt('SM2 C1C3C2往返x100', async () => {
      for (let i = 0; i < 100; i++) {
        const text = f.plain.repeat(i % 7 + 1).slice(0, i + 1);
        const c = await SM2.encode(text, pubKey, true);
        if (c.includes('undefined') || await SM2.decode(c, priKey, true) !== text) {
          badRound = `${i}: ${c.slice(0, 40)}`;
          return false;
        }
      }
      return true;
    }, () => badRound);
    await CryptoRegression.attempt('SM2Convert DER<->C1C3C2', async () => {
      const der = await SM2.encode(f.plain, pubKey);
      const raw = SM2Convert.derHex2C1C3C2Hex(der);
      return SM2Convert.c1c3c2Hex2DerHex(raw) === der && new SM2Convert().i2dSM2(new SM2Convert().d2i(der)) === der;
    });
    await CryptoRegression.attempt('SM2设备签名', async () => {
      const key = await SM2.generateSM2Key();
      out.sm2DevicePub = key.publicKey;
      out.sm2Sign = await SM2.sign(f.plain, key.privateKey);
      return await SM2.verify(out.sm2Sign, f.plain, key.publicKey);
    });
    await CryptoRegression.attempt('RSA2048设备签名', async () => {
      const key = await RSA.generate2048RSAKey();
      out.rsaPub = key.publicKey;
      out.rsaSign = await RSA.sign2048PKCS1(f.plain, key.privateKey);
      return await RSA.verify2048PKCS1(out.rsaSign, f.plain, key.publicKey);
    });
    let post = await efRcpClientApi.post<Object>({ url: '/api/test/crypto/result', query: out });
    CryptoRegression.check('回传结果', !post.error, JSON.stringify(post.error ?? ''));

    const summary = `crypto回归 ${CryptoRegression.lines.length - CryptoRegression.failed}/${CryptoRegression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + CryptoRegression.lines.join('\n');
  }
}
