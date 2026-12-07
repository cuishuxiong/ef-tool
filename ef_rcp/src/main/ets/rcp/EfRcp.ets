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
import { RcpLogInterceptor } from './RcpLogInterceptor';
import { EfRcpError } from './EfRcpError';
import { efRcpConfig } from './efRcpConfig'
import { EfSysCodeInterceptor } from './EfSysCodeInterceptor';
import { EfBusinessCodeInterceptor } from './EfBusinessCodeInterceptor';
import { EfCryptoInterceptor } from './EfCryptoInterceptor';
import { EfCodeInterceptor } from './EfCodeInterceptor';
import { Logger } from '@yunkss/ef_core';

/**
 * @Author csx
 * @DateTime 2024/7/23 23:56
 * @TODO RcpUtil 远场通信服务工具类
 * @TODO 本类单例思路来源于Java懒汉模式,链式调用思路来源于jdk8 lambda表达式
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export class EfRcp {
  /**
   * 全局session配置-默认设置
   */
  private cfg: rcp.SessionConfiguration = {
    //请求配置
    requestConfiguration: {
      //数据传输行为
      transfer: {
        //指定HTTP客户端是否应自动遵循重定向
        autoRedirect: true,
        timeout: {
          //允许建立连接的最长时间
          connectMs: 5000,
          //允许传输数据的最长时间
          transferMs: 20000,
        },
      },
      tracing: {
        verbose: true
      }
    },
    //请求头
    headers: {
      "content-type": "application/json"
    },
    //cookies
    cookies: {},
    //连接配置
    connectionConfiguration: {
      //单个主机允许的最大并发 TCP 连接数（主机与主机名+端口号对相同）
      maxConnectionsPerHost: 10,
      //此会话中允许的最大同时 TCP 连接总数
      maxTotalConnections: 100
    }
  };
  /**
   * 封装后的全局rcp对象
   */
  private efRcp: rcp.Session | undefined;
  /**
   * create之后又添加拦截器/替换配置的方法名,用于提醒需要重新create(2.1.1新增)
   * 实测拦截器在createSession时固定,之后再添加不会生效;公共头、cookie、baseURL、超时是按请求读取的,不受影响
   */
  private changedAfterCreate: string[] = [];

  /**
   * 私有化构造
   */
  private constructor() {
  }

  /**
   * 私有单例对象
   */
  private static efRcpInstance: EfRcp;

  /**
   * 创建单例
   * @returns
   */
  /**
   * 创建一个新的独立实例(3.0新增,IB0IZJ、ICG58C)
   * 适用于需要连接多个服务、不同配置的场景,以及在 @Concurrent/Worker 等子线程中使用(子线程拿不到主线程的单例):
   *   const myRcp = EfRcp.newInstance().setBaseURL('https://a.com').create();
   *   const api = new EfRcpClientApi(myRcp);
   * 子线程中没有UI上下文,会自动跳过 Loading
   */
  public static newInstance(): EfRcp {
    return new EfRcp();
  }

  public static getInstance(): EfRcp {
    if (!EfRcp.efRcpInstance) {
      EfRcp.efRcpInstance = new EfRcp();
    }
    return EfRcp.efRcpInstance;
  }

  /**
   * 创建session对象
   * @returns
   */
  create(): EfRcp {
    if (this.efRcp) {
      this.efRcp.close();
      this.efRcp = undefined;
    }
    this.efRcp = rcp.createSession(this.cfg);
    this.changedAfterCreate = [];
    return this;
  }

  /**
   * 构建efRcpSession对象
   * @returns
   */
  builder(): rcp.Session {
    if (this.efRcp === undefined) {
      throw new EfRcpError(12306, '构建efRcpSession异常', '请在构建之前调用create方法创建~');
    }
    if (this.changedAfterCreate.length > 0) {
      Logger.warn(`efRcp: create()之后又调用了 ${this.changedAfterCreate.join('、')},拦截器不会作用到已创建的session,` +
        '请把它们写在create()之前,或者添加后重新调用create()~');
      this.changedAfterCreate = [];
    }
    return this.efRcp as rcp.Session;
  }

  /**
   * 添加efRcp默认的日志拦截器
   * @returns
   */
  private addLogInterceptor(): EfRcp {
    this.putInterceptor(new RcpLogInterceptor(), 'enableLogInterceptor');
    return this;
  }

  /**
   * 是否启用日志拦截器-默认启用 true
   * @returns
   */
  enableLogInterceptor(enable: boolean = true): EfRcp {
    if (enable) {
      efRcpConfig.logger.enable = true;
      return this.addLogInterceptor();
    }
    return this;
  }

  /**
   * 设置相应结果JSON异常时是提示错误还是将Response字符串返回
   * @param isConvert  true表示返回Response字符串
   * @returns
   */
  convertError(isConvert: boolean): EfRcp {
    efRcpConfig.isConvertError = isConvert;
    return this;
  }

  /**
   * 添加用户自定义拦截器
   * @param customInterceptors 自定义拦截器数组
   * @returns
   */
  addCustomInterceptors(customInterceptors: rcp.Interceptor[]): EfRcp {
    this.markChanged('addCustomInterceptors');
    customInterceptors.forEach((interceptor) => {
      if (!this.cfg.interceptors) {
        this.cfg.interceptors = [];
      }
      //同一个拦截器实例只添加一次
      if (!this.cfg.interceptors.includes(interceptor)) {
        this.cfg.interceptors.push(interceptor);
      }
    });
    return this;
  }

  /**
   * 添加公共的header
   * @param headers
   * @returns
   */
  addCommonHeaders(headers: Record<string, string>): EfRcp {
    if (headers) {
      Object.entries(headers).forEach((row) => {
        if (this.cfg.headers) {
          this.cfg.headers[row[0]] = row[1];
        } else {
          this.cfg.headers = {};
          this.cfg.headers[row[0]] = row[1];
        }
      });
    }
    return this;
  }

  /**
   * 添加公共的cookie
   * @param cookies
   * @returns
   */
  addCommonCookies(cookies: Record<string, string>): EfRcp {
    if (cookies) {
      Object.entries(cookies).forEach((row) => {
        if (this.cfg.cookies) {
          this.cfg.cookies[row[0]] = row[1];
        } else {
          this.cfg.cookies = {};
          this.cfg.cookies[row[0]] = row[1];
        }
      });
    }
    return this;
  }

  /**
   * 全部自定义session配置 - 特殊场景如efRcp所有默认配置均不满足开发需求，则全部自定义并设置
   * @param config  用户自定义全部配置
   * @returns
   */
  setConfig(config: rcp.SessionConfiguration): EfRcp {
    this.markChanged('setConfig');
    this.cfg = config;
    return this;
  }

  /**
   * 添加统一的系统框架级别编码拦截操作
   * @param codeEvent  系统级别编码操作事件  efRcpConfig.sysCodeEvent
   * @returns
   */
  addSysCodeEvent(codeEvent: efRcpConfig.sysCodeEvent): EfRcp {
    this.putInterceptor(new EfSysCodeInterceptor(codeEvent), 'addSysCodeEvent');
    return this;
  }

  /**
   * 添加统一的业务级别编码拦截操作
   * @param businessCodeEvent 业务级别编码操作事件 efRcpConfig.businessCodeEvent
   * @returns
   */
  addBusinessCodeEvent(businessCodeEvent: efRcpConfig.businessCodeEvent): EfRcp {
    this.putInterceptor(new EfBusinessCodeInterceptor(businessCodeEvent), 'addBusinessCodeEvent');
    return this;
  }

  /**
   * 添加系统和自定义编码拦截器
   * @param codeEvent  系统和业务自定义编码监听事件  efRcpConfig.codeEvent
   * @returns
   */
  addCodeEvent(codeEvent: efRcpConfig.codeEvent): EfRcp {
    this.putInterceptor(new EfCodeInterceptor(codeEvent), 'addCodeEvent');
    return this;
  }

  /**
   * 添加自定义加解密拦截
   * @param cryptoEvent 加解密操作事件 efRcpConfig.cryptoEvent
   * @returns
   */
  addCryptoEvent(cryptoEvent: efRcpConfig.cryptoEvent): EfRcp {
    this.putInterceptor(new EfCryptoInterceptor(cryptoEvent), 'addCryptoEvent');
    return this;
  }

  /**
   * 设置超时时间
   * @param timeout
   */
  setTimeOut(timeout: efRcpConfig.timeout): EfRcp {
    if (timeout && this.cfg.requestConfiguration?.transfer) {
      //允许建立连接的最长时间
      if (timeout.connectMs && this.cfg.requestConfiguration.transfer.timeout) {
        this.cfg.requestConfiguration.transfer.timeout.connectMs = timeout.connectMs;
      }
      //允许传输数据的最长时间
      if (timeout.transferMs && this.cfg.requestConfiguration.transfer.timeout) {
        this.cfg.requestConfiguration.transfer.timeout.transferMs = timeout.transferMs;
      }
    }
    return this;
  }

  /**
   * 设置会话监听
   * @param sessionListener  会话监听事件
   * @returns
   */
  setSessionListener(sessionListener: efRcpConfig.sessionListener): EfRcp {
    this.cfg.sessionListener = sessionListener;
    return this;
  }

  /**
   * 设置上传进度操作
   * @param uploadEvent  上传进度监听 - efRcpConfig.uploadEvent
   * @returns
   */
  setUploadEvent(uploadEvent: efRcpConfig.uploadEvent): EfRcp {
    this.ensureHttpEventsHandler().onUploadProgress = (totalSize: number, transferredSize: number) => {
      uploadEvent.onUploadProgress(totalSize > 0 ? Math.min(100, Math.floor(transferredSize / totalSize * 100)) : 0);
    };
    return this;
  }

  /**
   * 设置下载进度操作
   * @param uploadEvent  下载进度监听 - efRcpConfig.downloadEvent
   * @returns
   */
  setDownLoadEvent(downloadEvent: efRcpConfig.downloadEvent): EfRcp {
    this.ensureHttpEventsHandler().onDownloadProgress = (totalSize: number, transferredSize: number) => {
      downloadEvent.onDownloadProgress(totalSize > 0 ? Math.min(100, Math.floor(transferredSize / totalSize * 100)) : 0);
    };
    return this;
  }

  /**
   * 获取(必要时创建)全局的 httpEventsHandler,不会覆盖已有的超时等配置
   */
  private ensureHttpEventsHandler(): rcp.HttpEventsHandler {
    if (!this.cfg.requestConfiguration) {
      this.cfg.requestConfiguration = {};
    }
    if (!this.cfg.requestConfiguration.tracing) {
      this.cfg.requestConfiguration.tracing = {};
    }
    if (!this.cfg.requestConfiguration.tracing.httpEventsHandler) {
      this.cfg.requestConfiguration.tracing.httpEventsHandler = {};
    }
    return this.cfg.requestConfiguration.tracing.httpEventsHandler;
  }

  /**
   * 添加内置拦截器,同类型的拦截器只保留最后一次添加的(避免重复调用导致拦截器重复执行)
   */
  private putInterceptor(interceptor: rcp.Interceptor, method: string): void {
    this.markChanged(method);
    if (!this.cfg.interceptors) {
      this.cfg.interceptors = [];
    }
    const index = this.cfg.interceptors.findIndex((item) => item.constructor === interceptor.constructor);
    if (index >= 0) {
      this.cfg.interceptors[index] = interceptor;
    } else {
      this.cfg.interceptors.push(interceptor);
    }
  }

  /**
   * 记录create之后添加的拦截器
   */
  private markChanged(method: string): void {
    if (this.efRcp && !this.changedAfterCreate.includes(method)) {
      this.changedAfterCreate.push(method);
    }
  }

  addSecurity(securityCfg: efRcpConfig.securityCfg): EfRcp {
    if (this.cfg.requestConfiguration) {
      if (this.cfg.requestConfiguration.security) {
        this.cfg.requestConfiguration.security.remoteValidation = securityCfg.remoteValidation;
        this.cfg.requestConfiguration.security.certificate = securityCfg.certificate;
        this.cfg.requestConfiguration.security.serverAuthentication = securityCfg.serverAuthentication;
      } else {
        this.cfg.requestConfiguration.security = securityCfg;
      }
    } else {
      this.cfg.requestConfiguration = { security: securityCfg };
    }
    return this;
  }

  /**
   * 全局加载框
   * @returns
   */
  disableLoading(status: boolean = false): EfRcp {
    efRcpConfig.loading.enable = status;
    return this;
  }

  /**
   * 更改全局默认loading的提示内容
   * @param content
   * @returns
   */
  setLoadingContent(content: ResourceStr): EfRcp {
    efRcpConfig.loading.content = content;
    return this;
  }

  /**
   * 更改全局默认loading的图片- 全局builder,内容业务自行传入,只支持gif动图,不支持内部使用状态变量
   * @param builder 全局构造builder
   * @returns
   */
  setLoadingImg(builder: WrappedBuilder<[]>): EfRcp {
    efRcpConfig.loading.imgBuilder = builder;
    return this;
  }

  /**
   * 设置自定义loading布局
   * @param loadingBuilder  布局构造builder 1.0.8+
   * @returns
   */
  setLoadingBuilder(loadingBuilder: WrappedBuilder<[]>): EfRcp {
    efRcpConfig.loading.loadingBuilder = loadingBuilder;
    return this;
  }

  /**
   * 启用loading加载使用lottie动画
   * @returns
   */
  enableLottie(): EfRcp {
    efRcpConfig.loading.enableLottie = true;
    return this;
  }

  /**
   * 设置lottie动画
   * @param lottieFunction  lottie动画函数
   * @returns
   */
  setLottieAnimation(lottieFunction: (arg: CanvasRenderingContext2D) => void): EfRcp {
    lottieFunction(efRcpConfig.loading.lottieRenderingCtx);
    return this;
  }

  /**
   * 设置全局请求路径前缀
   * @param baseURL 请求路径前缀
   * @returns
   */
  /**
   * 设置全局代理(3.0新增,IBNDI0)
   * @param proxy 'system' 跟随系统 | 'no-proxy' 不使用代理 | rcp.WebProxy 自定义代理
   */
  setProxy(proxy: rcp.ProxyConfiguration): EfRcp {
    if (!this.cfg.requestConfiguration) {
      this.cfg.requestConfiguration = {};
    }
    this.cfg.requestConfiguration.proxy = proxy;
    return this;
  }

  /**
   * 自动忽略请求参数中值为 null/undefined 的字段(3.0新增,ID4AVC)
   * 对 URL 参数、JSON 请求体、普通表单生效
   */
  ignoreNullParams(enable: boolean = true): EfRcp {
    efRcpConfig.ignoreNull = enable;
    return this;
  }

  setBaseURL(baseURL: string): EfRcp {
    //【注】在beta5之前版本中，给config设置baseAddress不生效，无法跟url拼接，故采用了efRcpConfig.baseURL设置
    // 在beta5版本中生效了 故优化为正确方式
    this.cfg.baseAddress = baseURL;
    return this;
  }

  /**
   * 设置DNS相关信息
   * @param dnsCfg
   */
  setDNS(dnsCfg: efRcpConfig.dnsCfg) {
    if (dnsCfg.dnsServers) {
      if (this.cfg.requestConfiguration) {
        if (this.cfg.requestConfiguration.dns) {
          this.cfg.requestConfiguration.dns.dnsRules = dnsCfg.dnsServers;
        } else {
          this.cfg.requestConfiguration.dns = {
            dnsRules: dnsCfg.dnsServers
          }
        }
      } else {
        this.cfg.requestConfiguration = {
          dns: {
            dnsRules: dnsCfg.dnsServers
          }
        }
      }
    }
    if (dnsCfg.staticDnsRules) {
      if (this.cfg.requestConfiguration) {
        if (this.cfg.requestConfiguration.dns) {
          this.cfg.requestConfiguration.dns.dnsRules = dnsCfg.staticDnsRules;
        } else {
          this.cfg.requestConfiguration.dns = {
            dnsRules: dnsCfg.staticDnsRules
          }
        }
      } else {
        this.cfg.requestConfiguration = {
          dns: {
            dnsRules: dnsCfg.staticDnsRules
          }
        }
      }
    }
    if (dnsCfg.dynamicDnsRule) {
      if (this.cfg.requestConfiguration) {
        if (this.cfg.requestConfiguration.dns) {
          this.cfg.requestConfiguration.dns.dnsRules = dnsCfg.dynamicDnsRule;
        } else {
          this.cfg.requestConfiguration.dns = {
            dnsRules: dnsCfg.dynamicDnsRule
          }
        }
      } else {
        this.cfg.requestConfiguration = {
          dns: {
            dnsRules: dnsCfg.dynamicDnsRule
          }
        }
      }
    }
    if (dnsCfg.dnsOHCfg) {
      if (this.cfg.requestConfiguration) {
        if (this.cfg.requestConfiguration.dns) {
          this.cfg.requestConfiguration.dns.dnsOverHttps = dnsCfg.dnsOHCfg;
        } else {
          this.cfg.requestConfiguration.dns = {
            dnsOverHttps: dnsCfg.dnsOHCfg
          }
        }
      } else {
        this.cfg.requestConfiguration = {
          dns: {
            dnsOverHttps: dnsCfg.dnsOHCfg
          }
        }
      }
    }
  }
}

/**
 * 抛出单例对象
 */
export const efRcp = EfRcp.getInstance();