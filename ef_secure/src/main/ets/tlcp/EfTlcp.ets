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

import { http } from '@kit.NetworkKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { JSON } from '@kit.ArkTS';
import { EfContext } from '@yunkss/ef_core';
import { EfRcpError, EfRcpResponse } from '@yunkss/ef_rcp';
import { efSecureConfig } from '../secure/efSecureConfig';
import { SecureConst } from '../secure/SecureConst';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfTlcp 国密HTTPS(TLCP)请求,封装@ohos.net.http的sslType:'TLCP',需要API20(HarmonyOS 6.0)及以上
 * rcp不支持TLCP,所以这里单独提供请求方法,不走ef_rcp;返回结构与EfRcpResponse一致,不抛异常
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export class EfTlcp {
  /**
   * TLCP需要的最低API版本
   */
  static readonly MIN_API: number = 20;

  /**
   * 当前设备是否支持TLCP
   * @returns true表示支持
   */
  static isSupported(): boolean {
    return deviceInfo.sdkApiVersion >= EfTlcp.MIN_API;
  }

  /**
   * 把rawfile中的证书/私钥复制到应用沙箱,返回沙箱路径(TLCP的证书参数只能传沙箱路径)
   * 例: const caPath = EfTlcp.prepareCert('tlcp/ca.crt')  // 对应 resources/rawfile/tlcp/ca.crt
   * @param rawPath rawfile下的相对路径
   * @returns 沙箱路径,失败返回空字符串
   */
  static prepareCert(rawPath: string): string {
    try {
      //1.读取rawfile内容
      const ctx = EfContext.getContext();
      const data = ctx.resourceManager.getRawFileContentSync(rawPath);
      //2.写入 filesDir/ef_tlcp/ 目录
      const dir = ctx.filesDir + '/ef_tlcp';
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir);
      }
      const target = dir + '/' + rawPath.replace(/\//g, '_');
      const file = fileIo.openSync(target, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength));
      fileIo.closeSync(file);
      return target;
    } catch (e) {
      return '';
    }
  }

  /**
   * 发送国密HTTPS(TLCP)请求
   * @param options 请求参数,详见efSecureConfig.tlcpOptions
   * @returns 响应结果,数据放data、错误放error(中文说明怎么改)
   */
  static async request<E>(options: efSecureConfig.tlcpOptions): Promise<EfRcpResponse<E>> {
    //1.检查系统版本
    if (!EfTlcp.isSupported()) {
      return {
        error: new EfRcpError(SecureConst.CODE_TLCP_API, 'TLCP系统版本过低',
          `国密HTTPS(TLCP)需要API${EfTlcp.MIN_API}(HarmonyOS 6.0)及以上,当前设备API为${deviceInfo.sdkApiVersion};请升级系统,或改用 EfSecure.interceptor 应用层加密通道`)
      };
    }
    //2.检查参数和证书文件
    const paramError = EfTlcp.checkOptions(options);
    if (paramError) {
      return { error: new EfRcpError(SecureConst.CODE_TLCP_PARAM, 'TLCP参数错误', paramError) };
    }
    //3.组装请求参数
    const httpRequest = http.createHttp();
    try {
      const requestOptions: http.HttpRequestOptions = {
        method: options.method ?? http.RequestMethod.GET,
        header: EfTlcp.buildHeaders(options),
        connectTimeout: options.connectTimeout ?? 10000,
        readTimeout: options.readTimeout ?? 20000,
        usingCache: false,
        caPath: options.caPath,
        clientCert: EfTlcp.toClientCert(options.clientCert),
        clientEncCert: EfTlcp.toClientCert(options.clientEncCert),
        sslType: 'TLCP'
      };
      if (options.data !== undefined && options.data !== null) {
        requestOptions.extraData = typeof options.data === 'string' || options.data instanceof ArrayBuffer ?
        options.data : JSON.stringify(options.data);
      }
      //4.发送请求
      const response = await httpRequest.request(options.url, requestOptions);
      const statusCode = Number(response.responseCode);
      //5.非2xx返回error
      if (statusCode < 200 || statusCode >= 300) {
        return {
          error: new EfRcpError(statusCode, 'TLCP请求异常提醒', `TLCP请求失败,HTTP状态码:${statusCode}`),
          statusCode: statusCode
        };
      }
      //6.解析响应体:JSON自动转对象,其他原样返回
      return { data: EfTlcp.parseResult<E>(response.result), statusCode: statusCode };
    } catch (e) {
      const err = e as BusinessError;
      return {
        error: new EfRcpError(err.code ?? SecureConst.CODE_TLCP_REQUEST, 'TLCP请求失败', EfTlcp.explain(err))
      };
    } finally {
      httpRequest.destroy();
    }
  }

  /**
   * 校验参数,返回中文错误说明,没问题返回空字符串
   */
  private static checkOptions(options: efSecureConfig.tlcpOptions): string {
    if (!options || !options.url || !options.url.startsWith('https://')) {
      return 'url必须是https开头的完整地址,如 https://192.168.1.66:24443/api';
    }
    if (!options.caPath) {
      return '请传入caPath(签发服务端证书的CA根证书沙箱路径),可用 EfTlcp.prepareCert(\'tlcp/ca.crt\') 从rawfile复制';
    }
    if (!options.clientCert || !options.clientEncCert) {
      return 'TLCP需要客户端签名证书clientCert和加密证书clientEncCert(各含certPath和keyPath)';
    }
    const files: string[] = [options.caPath, options.clientCert.certPath, options.clientCert.keyPath,
      options.clientEncCert.certPath, options.clientEncCert.keyPath];
    for (const file of files) {
      if (!file || !fileIo.accessSync(file)) {
        return `找不到证书文件:${file},证书必须放在应用沙箱中(如filesDir),可用 EfTlcp.prepareCert 从rawfile复制`;
      }
    }
    return '';
  }

  /**
   * 组装请求头
   */
  private static buildHeaders(options: efSecureConfig.tlcpOptions): Record<string, string> {
    const headers: Record<string, string> = {};
    if (options.data !== undefined && options.data !== null && typeof options.data !== 'string' &&
      !(options.data instanceof ArrayBuffer)) {
      headers['content-type'] = 'application/json';
    }
    if (options.headers) {
      Object.entries(options.headers).forEach((row) => {
        headers[row[0]] = row[1];
      });
    }
    return headers;
  }

  /**
   * 转换为系统的ClientCert
   */
  private static toClientCert(cert: efSecureConfig.tlcpCert): http.ClientCert {
    const clientCert: http.ClientCert = { certPath: cert.certPath, keyPath: cert.keyPath };
    if (cert.keyPassword) {
      clientCert.keyPassword = cert.keyPassword;
    }
    return clientCert;
  }

  /**
   * 解析响应体
   */
  private static parseResult<E>(result: string | Object | ArrayBuffer): E {
    if (typeof result === 'string') {
      const text = (result as string).trim();
      if (text.startsWith('{') || text.startsWith('[')) {
        try {
          return JSON.parse(text) as E;
        } catch (e) {
          return result as Object as E;
        }
      }
    }
    return result as Object as E;
  }

  /**
   * 常见错误码的中文说明
   */
  private static explain(err: BusinessError): string {
    const message = err.message ?? '';
    switch (err.code) {
      case 2300007:
        return `连接服务端失败(${message}),请检查地址端口是否正确、服务端是否启动、手机与服务端网络是否互通`;
      case 2300028:
        return `请求超时(${message}),请检查网络或调大connectTimeout/readTimeout`;
      case 2300035:
        return `TLCP握手失败(${message}),请确认服务端已开启TLCP(国密SSL)并配置了SM2签名+加密双证书`;
      case 2300058:
        return `本地证书错误(${message}),请检查clientCert/clientEncCert的证书与私钥是否匹配、格式是否为PEM`;
      case 2300060:
        return `服务端证书校验失败(${message}),请确认caPath是签发服务端证书的CA根证书,证书的IP/域名与url一致`;
      case 2300077:
        return `CA证书不存在或无法读取(${message}),请检查caPath`;
      case 2300056:
        return `接收数据失败(${message}),握手已完成但服务端异常断开,请确认服务端返回了完整HTTP响应(带Content-Length)`;
      case 2300999:
        return `TLCP握手失败(${message}),常见原因:caPath不是签发服务端证书的CA、服务端不接受客户端证书、证书扩展不在系统支持范围内`;
      default:
        return `TLCP请求失败(${err.code}:${message})`;
    }
  }
}
