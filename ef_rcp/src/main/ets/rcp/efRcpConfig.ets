/**
 Copyright 2024 csx - @yunkss/ef_rcp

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

import { rcp } from '@kit.RemoteCommunicationKit';
import { RcpRequestStore } from './RcpRequestStore';
import { fileIo } from '@kit.CoreFileKit';

/**
 * @Author csx
 * @DateTime 2024/8/14 23:40
 * @TODO efRcpConfig  efRcp配置对象命名空间   本类灵感来源于官方rcp.xxxxxxx
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export namespace efRcpConfig {

  /**
   * 超时对象
   */
  export class timeout {
    /**
     * 允许建立连接的最长时间
     */
    connectMs?: number;
    /**
     * 允许传输数据的最长时间
     */
    transferMs?: number;
  }

  /**
   * 系统框架级别请求响应码对象
   */
  export class sysCodeEvent {
    /**
     * 请求响应码监听-业务自行处理数据
     */
    listener: (code: number) => void = () => {
    };
  }

  /**
   * 业务自定义级别请求响应码对象
   */
  export class businessCodeEvent {
    /**
     * 业务级别自定义错误编码/异常code字段名称
     */
    businessCodeName: string = '';
    /**
     * 请求响应码监听-业务自行处理数据
     */
    listener: (code: Object | null) => void = () => {
    };
  }

  /**
   * 系统级别和业务自定义级别请求响应码对象(1.0.8+)
   */
  export class codeEvent {
    /**
     * 业务级别自定义错误编码/异常code字段名称
     */
    businessCodeName: string = '';
    /**
     * 请求响应码监听-业务自行处理数据sysCode系统级别编码,busCode业务自定义编码
     */
    listener: (sysCode: Object | null, busCode: Object | null) => void = () => {
    };
  }


  /**
   * 请求拦截加解密操作
   */
  export class cryptoEvent {
    /**
     * 请求加密操作-业务自行处理数据
     */
    requestEncoder: (request: rcp.RequestContext) => rcp.RequestContext =
      (request: rcp.RequestContext): rcp.RequestContext => {
        return request;
      };
    /**
     * 请求解密操作-业务自行处理数据
     */
    responseDecoder: (response: rcp.Response) => rcp.Response =
      (response: rcp.Response): rcp.Response => {
        return response;
      };
  }

  /**
   * 会话监听器
   */
  export class sessionListener {
    /**
     * 会话关闭事件回调。会话关闭时调用
     */
    onClosed: () => void = () => {
    };
    /**
     * 会话取消事件的回调。会话取消时调用
     */
    onCanceled: () => void = () => {
    };
  }

  /**
   * 上传相关事件
   */
  export class uploadEvent {
    /**
     * 监听上传进度
     */
    onUploadProgress: (progress: number) => void = (progress: number) => {
    };
  }

  /**
   * 下载相关事件
   */
  export class downloadEvent {
    /**
     * 监听下载进度
     */
    onDownloadProgress: (progress: number) => void = (progress: number) => {
    };
  }

  /**
   * 证书相关配置
   */
  export class securityCfg {
    /**
     * 证书颁发机构
     */
    remoteValidation?: 'system' | 'skip' | rcp.CertificateAuthority | rcp.ValidationCallback = 'system';
    /**
     * 客户端证书,身份认证
     */
    certificate?: rcp.ClientCertificate;
    /**
     * 安全连接期间的服务器身份验证配置
     */
    serverAuthentication?: rcp.ServerAuthentication
  }

  /**
   * 证书工具类
   */
  export class securityUtil {
    /**
     * 读取证书内容
     * @param certPath 证书地址需要为沙箱环境地址
     * @returns 证书字符串
     */
    static readClientCerts(certPath: string): string {
      //读取文件内容
      let file = fileIo.openSync(certPath, fileIo.OpenMode.READ_ONLY);
      //读取文件大小
      let info = fileIo.statSync(file.fd);
      //创建buffer对象
      let buffer = new ArrayBuffer(info.size);
      //读取证书内容
      let readLen = fileIo.readSync(file.fd, buffer);
      //转换为字符串
      let content = String.fromCharCode(...new Uint8Array(buffer.slice(0, readLen)));
      //关闭io流
      fileIo.closeSync(file);
      //返回证书内容
      return content;
    }
  }

  /**
   * 全局加载对象设置
   */
  export class loading {
    /**
     * 是否启用 - 默认true
     */
    static enable: boolean = true;
    /**
     * loading提示内容 - 默认为【努力获取数据中,请稍后...】
     */
    static content: ResourceStr = '努力获取数据中,请稍后...';
    /**
     * 动画builder属性-图片类
     */
    static imgBuilder?: WrappedBuilder<[]>;
    /**
     * 是否为lottie动画
     */
    static enableLottie: boolean = false
    /**
     * lottie动画所需画板
     */
    private static renderingCtx?: CanvasRenderingContext2D;

    /**
     * 3.0: 用到时才创建,子线程中加载 ef_rcp 不会因为没有 UI 运行时而报错
     */
    static get lottieRenderingCtx(): CanvasRenderingContext2D {
      if (!loading.renderingCtx) {
        loading.renderingCtx = new CanvasRenderingContext2D(new RenderingContextSettings(true));
      }
      return loading.renderingCtx;
    }
    /**
     * 自定义Loading弹框 1.0.8+
     */
    static loadingBuilder?: WrappedBuilder<[]>;
  }

  /**
   * token相关配置
   */
  export class token {
    /**
     * 登录成功后的token的key
     */
    static tokenName: string = 'authorization';
    /**
     * 登录成功后的token值
     */
    static tokenValue: string = '';
  }

  /**
   * 请求公共传参
   */
  export class commonParams {
    /**
     * 基础请求前缀地址
     */
    baseURL?: string;
    /**
     * 请求路径 必填
     */
    url: string = '';
    /**
     * 当次请求需要设置的请求头
     */
    headers?: Record<string, string>;
    /**
     * 当次请求需要设置的cookies
     */
    cookies?: Record<string, string>;
    /**
     * 当次请求需要设置的loading文本
     */
    loadingTxt?: ResourceStr;
    /**
     * 当次请求的临时开启或关闭Loading控制(1.0.6+)
     */
    loading?: boolean;
    /**
     * Loading窗口的背景颜色(1.0.7+)
     */
    loadingColor?: string;
    /**
     * 本次请求的自定义参数(3.0新增),在拦截器中通过 efRcpConfig.getExtra(context.request) 获取(ICO78J)
     */
    extra?: Record<string, Object>;
    /**
     * 本次请求的超时设置(3.0新增),不传使用全局设置(ICYHCL)
     */
    timeout?: efRcpConfig.timeout;
    /**
     * 本次请求的代理设置(3.0新增): 'system' | 'no-proxy' | rcp.WebProxy(IBNDI0)
     */
    proxy?: rcp.ProxyConfiguration;
  }

  /**
   * post/put请求所需参数对象
   */
  export class requestBaseParams extends commonParams {
    /**
     * 请求参数 post/put
     */
    query?: Record<string, Object> | rcp.FormFields | rcp.MultipartFormFields | ESObject;
    /**
     * 解决post传参但是需要将参数拼接URL情况
     */
    isParams?: boolean;
    /**
     * 需要拼接到URL上的参数(3.0新增),与 query 互不影响,可同时传URL参数和请求体
     */
    params?: Record<string, Object>;
  }


  /**
   * delete请求所需参数对象
   */
  export class deleteParams extends commonParams {
    /**
     * 请求参数 delete
     */
    query?: Record<string, Object> | ESObject = {};
  }


  /**
   * 上传入参对象
   */
  export class uploadParams extends commonParams {
    /**
     * 上传文件字段
     */
    fileInfo: rcp.MultipartFormFields = {};
    /**
     * 断点续传参数(1.0.6+)
     */
    transferRange?: rcp.TransferRange = {};
    /**
     * 本次上传的进度回调(3.0新增),优先于全局 setUploadEvent
     * @param progress 进度百分比 0-100
     * @param totalSize 总字节数
     * @param transferredSize 已传输字节数
     */
    onProgress?: (progress: number, totalSize: number, transferredSize: number) => void;
  }

  /**
   * 下载入参对象
   */
  export class downloadParams extends commonParams {
    /**
     * 下载文件名
     */
    fileName: string = '';
    /**
     * 自定义保存的完整路径(3.0新增),传入后忽略 fileName,目录不存在会自动创建
     */
    filePath?: string;
    /**
     * 本次下载的进度回调(3.0新增),优先于全局 setDownLoadEvent
     * @param progress 进度百分比 0-100
     * @param totalSize 文件总字节数(服务端未返回 content-length 时为 0)
     * @param transferredSize 已下载字节数
     */
    onProgress?: (progress: number, totalSize: number, transferredSize: number) => void;
    /**
     * 收到响应头时回调(3.0新增),开始下载时就能拿到文件大小(ICYKZC)
     * @param totalSize 文件大小(content-length),服务端未返回时为 -1
     * @param headers 响应头
     */
    onStart?: (totalSize: number, headers: rcp.ResponseHeaders) => void;
  }

  /**
   * DNS相关配置
   */
  export class dnsCfg {
    /**
     * 优先使用指定的DNS服务器解析主机名
     */
    dnsServers?: rcp.DnsServers;
    /**
     * hostname匹配，则优先使用指定的地址
     */
    staticDnsRules?: rcp.StaticDnsRules;
    /**
     * 优先使用函数中返回的地址
     */
    dynamicDnsRule?: rcp.DynamicDnsRule;
    /**
     * 设置，则优先使用DNS服务器解析的地址
     */
    dnsOHCfg?: rcp.DnsOverHttpsConfiguration
  }

  /**
   * 日志是否启用开关
   */
  export class logger {
    static enable?: boolean;
  }

  /**
   * 请求转换JSON失败时是否返回结果字符串
   */
  export let isConvertError: boolean = false;

  /**
   * 是否自动忽略请求参数中值为 null/undefined 的字段(3.0新增,ID4AVC),通过 efRcp.ignoreNullParams() 开启
   */
  export let ignoreNull: boolean = false;

  /**
   * 获取请求的自定义参数(3.0新增),在自定义拦截器中使用:
   * const extra = efRcpConfig.getExtra(context.request);
   * @param request 请求对象
   */
  export function getExtra(request: rcp.Request): Record<string, Object> | undefined {
    return RcpRequestStore.get(request.id);
  }

}