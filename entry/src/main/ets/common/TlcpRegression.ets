/**
 * TLCP(国密HTTPS)真机回归,对应 docs/TLCP测试部署方案.md 部署的铜锁 s_server:
 * 24443 双向认证、24444 单向认证。
 * 证书放在 entry/src/main/resources/rawfile/tlcp/(已加入.gitignore,私钥不进Git),缺少证书时整组跳过。
 * 结果同时输出到 hilog(tag: EFVERIFY)。
 */
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { EfRcpResponse } from '@yunkss/ef_rcp';
import { EfTlcp, efSecureConfig } from '@yunkss/ef_secure';
import { AppConfig } from './AppConfig';

/**
 * TLCP测试服务端地址
 */
const TLCP_HOST: string = AppConfig.TLCP_HOST;

interface HelloResult {
  code?: number;
  msg?: string;
  server?: string;
}

export class TlcpRegression {
  private static lines: string[] = [];
  private static passed: number = 0;
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${detail.slice(0, 200)}`;
    if (ok) {
      TlcpRegression.passed++;
    } else {
      TlcpRegression.failed++;
    }
    TlcpRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static brief<E>(res: EfRcpResponse<E>): string {
    return `status=${res.statusCode} data=${JSON.stringify(res.data)} err=${res.error ? res.error.code + ':' + res.error.message : ''}`;
  }

  static async run(): Promise<string> {
    TlcpRegression.lines = [];
    TlcpRegression.passed = 0;
    TlcpRegression.failed = 0;
    try {
      await TlcpRegression.cases();
    } catch (e) {
      TlcpRegression.check('TLCP用例异常', false, `${(e as Error).message} ${(e as Error).stack}`);
    }
    const summary = `tlcp回归: ${TlcpRegression.passed}/${TlcpRegression.passed + TlcpRegression.failed} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + TlcpRegression.lines.join('\n');
  }

  private static async cases(): Promise<void> {
    if (!EfTlcp.isSupported()) {
      TlcpRegression.lines.push(`SKIP 当前API${deviceInfo.sdkApiVersion}低于20,不支持TLCP`);
      return;
    }
    //1.从rawfile复制证书到沙箱
    const ca = EfTlcp.prepareCert('tlcp/ca.crt');
    const wrongCa = EfTlcp.prepareCert('tlcp/wrong_ca.crt');
    const signCert = EfTlcp.prepareCert('tlcp/client_sign.crt');
    const signKey = EfTlcp.prepareCert('tlcp/client_sign.key');
    const encCert = EfTlcp.prepareCert('tlcp/client_enc.crt');
    const encKey = EfTlcp.prepareCert('tlcp/client_enc.key');
    if (!ca || !wrongCa || !signCert || !signKey || !encCert || !encKey) {
      TlcpRegression.lines.push('SKIP 未找到 rawfile/tlcp 下的测试证书,请按 docs/TLCP测试部署方案.md 第三节放置');
      return;
    }
    const clientCert: efSecureConfig.tlcpCert = { certPath: signCert, keyPath: signKey };
    const clientEncCert: efSecureConfig.tlcpCert = { certPath: encCert, keyPath: encKey };

    //2.双向认证
    const mutual = await EfTlcp.request<HelloResult>({
      url: `${TLCP_HOST}:24443/hello.json`, caPath: ca, clientCert: clientCert, clientEncCert: clientEncCert
    });
    TlcpRegression.check('24443双向认证GET', mutual.statusCode === 200 && mutual.data?.server === 'eftool-tlcp',
      TlcpRegression.brief(mutual));

    //3.单向认证
    const oneway = await EfTlcp.request<HelloResult>({
      url: `${TLCP_HOST}:24444/hello.json`, caPath: ca, clientCert: clientCert, clientEncCert: clientEncCert
    });
    TlcpRegression.check('24444单向认证GET', oneway.statusCode === 200 && oneway.data?.server === 'eftool-tlcp',
      TlcpRegression.brief(oneway));

    //4.错误CA:服务端证书校验失败,返回中文提示
    const wrong = await EfTlcp.request<HelloResult>({
      url: `${TLCP_HOST}:24444/hello.json`, caPath: wrongCa, clientCert: clientCert, clientEncCert: clientEncCert
    });
    TlcpRegression.check('错误CA握手失败且中文提示', wrong.error !== undefined && wrong.data === undefined &&
      wrong.error.message.includes('caPath'), TlcpRegression.brief(wrong));

    //5.不带客户端证书访问双向认证端口:直接调系统http(EfTlcp参数校验会先拦住),期望握手失败
    const httpRequest = http.createHttp();
    try {
      const res = await httpRequest.request(`${TLCP_HOST}:24443/hello.json`, {
        method: http.RequestMethod.GET, caPath: ca, sslType: 'TLCP', usingCache: false, connectTimeout: 10000,
        readTimeout: 10000
      });
      TlcpRegression.check('无客户端证书访问双向认证被拒', false, `意外成功 status=${res.responseCode}`);
    } catch (e) {
      const err = e as BusinessError;
      TlcpRegression.check('无客户端证书访问双向认证被拒', true, `${err.code}:${err.message}`);
    } finally {
      httpRequest.destroy();
    }

    //6.EfTlcp不传客户端证书时参数校验直接拦截
    const noCert = await EfTlcp.request<HelloResult>({
      url: `${TLCP_HOST}:24443/hello.json`, caPath: ca, clientCert: { certPath: '', keyPath: '' },
      clientEncCert: { certPath: '', keyPath: '' }
    });
    TlcpRegression.check('EfTlcp缺客户端证书参数校验', noCert.error?.code === 13011, TlcpRegression.brief(noCert));
  }
}
