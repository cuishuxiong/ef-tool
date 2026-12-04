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
import { JSON } from '@kit.ArkTS';
import fs from '@ohos.file.fs';
import { BusinessError } from '@kit.BasicServicesKit';
import { ClassConstructor } from 'class-transformer';
import { efRcp, EfRcp } from './EfRcp';
import { RcpRequestStore } from './RcpRequestStore';
import { EfContext } from '@yunkss/ef_core';
import { efRcpConfig } from './efRcpConfig';
import { RcpLoadingUtil } from '../ui/RcpLoadingUtil';
import { RcpImgLayout, RcpLoadingShape } from '../ui/rcpLoadingTypes';
import { EfRcpError } from './EfRcpError';
import { EfRcpResponse } from './EfRcpResponse';
import { RcpResponseUtil } from './RcpResponseUtil';
import { EfSseMessage, EfSseParser } from './EfSseParser';
import { util } from '@kit.ArkTS';

/**
 * 自定义的响应处理(用于下载等场景)
 */
type ResponseHandler<E> = (response: rcp.Response) => EfRcpResponse<E>;

/**
 * 取消流式请求的函数(2.1.0新增),sse()/stream() 的返回值,调用即取消
 */
export type EfRcpCancel = () => void;

/**
 * 流式请求内部使用的处理器
 */
interface StreamHandler {
  /**
   * 连接成功
   */
  onOpen?: (statusCode: number, headers: rcp.ResponseHeaders) => void;
  /**
   * 收到一段 2xx 的响应数据
   */
  onChunk: (chunk: ArrayBuffer) => void;
  /**
   * 数据正常接收完毕
   */
  onFinish: () => void;
  /**
   * 出错
   */
  onError?: (err: EfRcpError) => void;
  /**
   * 结束
   */
  onClose?: () => void;
  /**
   * 拿不到状态码时(API18/19),根据 content-type 判断是否可以直接按成功处理
   */
  isStreamType: (contentType: string) => boolean;
}

/**
 * @Author csx
 * @DateTime 2024/7/24 00:39
 * @TODO EfRcpClientApi rcp请求工具类
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export class EfRcpClientApi {
  /**
   * 当前使用的 efRcp 实例(3.0新增),默认是全局单例 efRcp
   */
  private rcp: EfRcp;

  /**
   * @param instance efRcp 实例,不传使用全局单例;多实例/子线程场景传入 EfRcp.newInstance() 创建的实例
   */
  constructor(instance?: EfRcp) {
    this.rcp = instance ?? efRcp;
  }

  /**
   * 进行中的请求,用于 cancel
   */
  private static pending: Map<string, rcp.Request> = new Map();
  /**
   * request.id -> 构建时的url(相对地址时 request.url 在发送前不可读取)
   */
  private static rawUrls: Map<string, string> = new Map();

  /**
   * 构建请求的header
   * @param headers 传入的自定义header
   * @param defaultContentType 未指定content-type时使用的默认值,传空字符串表示不发送content-type(如下载)
   * @param withToken 是否携带全局token,默认true
   * @returns 拼接完公共系列全部完整header
   */
  private buildHeaders(headers?: Record<string, string>, defaultContentType: string = 'application/json',
    withToken: boolean = true): rcp.RequestHeaders {
    //需要添加的header对象
    let addHead: rcp.RequestHeaders = {};
    //是否需要拼接token
    if (withToken && efRcpConfig.token.tokenValue) {
      if (efRcpConfig.token.tokenName && efRcpConfig.token.tokenName != 'authorization') {
        addHead[efRcpConfig.token.tokenName] = efRcpConfig.token.tokenValue;
      } else {
        addHead.authorization = efRcpConfig.token.tokenValue;
      }
    }
    //获取全局header配置
    let cfg = this.rcp.builder().configuration;
    //如果配置中有headers
    if (cfg && cfg.headers) {
      Object.entries(cfg.headers).forEach((row) => {
        addHead[row[0]] = row[1];
      });
    }
    //是否有传入header
    if (headers) {
      Object.entries(headers).forEach((row) => {
        addHead[row[0]] = row[1];
      });
    }
    //表单类请求使用调用方指定的content-type,未指定则由rcp根据请求体自动生成(multipart需要boundary)
    if (headers && EfRcpClientApi.hasHeader(headers, 'content-type')) {
      return addHead;
    }
    if (defaultContentType) {
      addHead['content-type'] = defaultContentType;
      return addHead;
    }
    //去掉全局的content-type,由rcp根据请求体生成
    let result: rcp.RequestHeaders = {};
    Object.entries(addHead).forEach((row) => {
      if (row[0].toLowerCase() !== 'content-type') {
        result[row[0]] = row[1];
      }
    });
    return result;
  }

  private static hasHeader(headers: Record<string, string>, name: string): boolean {
    return Object.keys(headers).some((key) => key.toLowerCase() === name);
  }

  /**
   * 构建请求的cookies
   * @param cookies 传入的自定义cookies
   * @returns 拼接完公共系列全部完整cookies
   */
  private buildCookies(cookies?: Record<string, string>): rcp.RequestCookies {
    let addCookie: rcp.RequestCookies = {};
    let cfg = this.rcp.builder().configuration;
    if (cfg && cfg.cookies) {
      Object.entries(cfg.cookies).forEach((row) => {
        addCookie[row[0]] = row[1];
      });
    }
    if (cookies) {
      Object.entries(cookies).forEach((row) => {
        addCookie[row[0]] = row[1];
      });
    }
    return addCookie;
  }

  /**
   * 构建当前请求的证书配置
   * @param security 当前请求证书配置
   */
  private static buildSecurity(security: efRcpConfig.securityCfg): rcp.SecurityConfiguration {
    let securityCfg: rcp.SecurityConfiguration = {
      remoteValidation: security.remoteValidation,
      serverAuthentication: security.serverAuthentication,
      certificate: security.certificate
    }
    return securityCfg;
  }

  /**
   * 将参数转换为URL查询字符串并拼接到url上
   * @param url 原始url
   * @param query 参数
   */
  private static appendParams(url: string, query?: Record<string, Object>): string {
    if (!query) {
      return url;
    }
    const parts: string[] = [];
    Object.entries(query).forEach((row) => {
      if (row[1] === undefined || row[1] === null) {
        return;
      }
      parts.push(encodeURIComponent(row[0]) + '=' + encodeURIComponent(String(row[1])));
    });
    if (parts.length === 0) {
      return url;
    }
    return url + (url.includes('?') ? '&' : '?') + parts.join('&');
  }

  /**
   * 构建请求对象
   * @param param 请求公共入参
   * @param method 请求方式
   * @param url 最终请求地址(未拼接baseURL)
   * @param defaultContentType 默认content-type
   * @param withToken 是否携带全局token,默认true
   */
  private buildRequest(param: efRcpConfig.commonParams, method: string, url: string,
    defaultContentType: string = 'application/json', withToken: boolean = true): rcp.Request {
    if (param.baseURL) {
      url = param.baseURL + url;
    }
    const request = new rcp.Request(url, method as rcp.HttpMethod,
      this.buildHeaders(param.headers, defaultContentType, withToken), undefined,
      this.buildCookies(param.cookies));
    EfRcpClientApi.rawUrls.set(request.id, url);
    //自定义参数,供拦截器读取
    RcpRequestStore.set(request.id, param.extra);
    //单次请求的超时
    if (param.timeout && (param.timeout.connectMs || param.timeout.transferMs)) {
      const timeout: rcp.Timeout = {};
      if (param.timeout.connectMs) {
        timeout.connectMs = param.timeout.connectMs;
      }
      if (param.timeout.transferMs) {
        timeout.transferMs = param.timeout.transferMs;
      }
      EfRcpClientApi.ensureConfiguration(request).transfer = { timeout: timeout };
    }
    //单次请求的代理
    if (param.proxy) {
      EfRcpClientApi.ensureConfiguration(request).proxy = param.proxy;
    }
    return request;
  }

  /**
   * 是否需要显示loading,单次请求的设置优先于全局设置
   */
  private static needLoading(loading?: boolean): boolean {
    //子线程(如 @Concurrent)中没有UI上下文,不显示 loading
    if (!EfContext.isReady()) {
      return false;
    }
    return loading === undefined || loading === null ? efRcpConfig.loading.enable : loading;
  }

  /**
   * 开启 ignoreNullParams 后,去掉值为 null/undefined 的字段(只处理第一层)
   */
  private static stripNull<T>(query: T): T {
    if (!efRcpConfig.ignoreNull || query === null || query === undefined || typeof query !== 'object' ||
      Array.isArray(query) || query instanceof ArrayBuffer) {
      return query;
    }
    const result: Record<string, Object> = {};
    Object.entries(query as Record<string, Object>).forEach((row) => {
      if (row[1] !== null && row[1] !== undefined) {
        result[row[0]] = row[1];
      }
    });
    return result as Object as T;
  }

  /**
   * 将请求级配置合并到request上
   */
  private static ensureConfiguration(request: rcp.Request): rcp.Configuration {
    if (!request.configuration) {
      request.configuration = {};
    }
    return request.configuration;
  }

  private static toPercent(totalSize: number, transferredSize: number): number {
    if (!totalSize || totalSize <= 0) {
      return 0;
    }
    return Math.min(100, Math.floor(transferredSize / totalSize * 100));
  }

  /**
   * 将异常转换为EfRcpError
   */
  private static toEfRcpError(e: Object): EfRcpError {
    if (e instanceof EfRcpError) {
      return e;
    }
    let b = e as BusinessError<Object>;
    let message = b.message;
    if (b.data && typeof b.data === 'string') {
      message = b.data as string;
    }
    return new EfRcpError(b.code ?? -1, b.name ?? 'efRcp请求异常', message ?? JSON.stringify(e), b.stack);
  }

  /**
   * 发送请求并构建响应对象,异常不会抛出,统一通过返回值的 error 字段返回
   * @param request 请求
   * @param param 请求公共入参(loading相关)
   * @param cls 需要转换的类
   * @param securityCfg 本次请求的证书配置
   * @param handler 自定义响应处理
   */
  private async execute<E>(request: rcp.Request, param: efRcpConfig.commonParams,
    cls?: ClassConstructor<E>, securityCfg?: efRcpConfig.securityCfg,
    handler?: ResponseHandler<E>): Promise<EfRcpResponse<E>> {
    const showLoading = EfRcpClientApi.needLoading(param.loading);
    const key = EfRcpClientApi.rawUrls.get(request.id) ?? request.id;
    EfRcpClientApi.rawUrls.delete(request.id);
    try {
      if (showLoading) {
        await RcpLoadingUtil.showLoading({
          content: param.loadingTxt ? param.loadingTxt : efRcpConfig.loading.content,
          imgLayout: RcpImgLayout.TOP,
          layoutShape: RcpLoadingShape.SQUARE,
          winBgColor: param.loadingColor ? param.loadingColor : '#aa000000'
        });
      }
      //是否针对当前请求开启证书加密
      if (securityCfg) {
        EfRcpClientApi.ensureConfiguration(request).security = EfRcpClientApi.buildSecurity(securityCfg);
      }
      EfRcpClientApi.pending.set(key, request);
      //发送请求
      const response = await this.rcp.builder().fetch(request);
      if (handler) {
        return handler(response);
      }
      return RcpResponseUtil.toEfResponse<E>(response, request.method, cls);
    } catch (e) {
      return { error: EfRcpClientApi.toEfRcpError(e as Object) };
    } finally {
      EfRcpClientApi.pending.delete(key);
      RcpRequestStore.delete(request.id);
      if (showLoading) {
        await RcpLoadingUtil.closeLoading();
      }
    }
  }

  /**
   * 设置JSON请求体:字符串/ArrayBuffer/表单对象原样传递,其余对象序列化为JSON
   */
  private static setJsonContent(request: rcp.Request, query?: Object): void {
    if (query === undefined || query === null) {
      return;
    }
    if (typeof query === 'string' || query instanceof ArrayBuffer || query instanceof rcp.Form ||
      query instanceof rcp.MultipartForm) {
      request.content = query as rcp.RequestContent;
      return;
    }
    request.content = JSON.stringify(EfRcpClientApi.stripNull(query));
  }

  /**
   * 处理 isParams / params 后的最终url
   */
  private static resolveUrl(param: efRcpConfig.requestBaseParams): string {
    let url = EfRcpClientApi.appendParams(param.url, param.params);
    if (param.isParams === true) {
      url = EfRcpClientApi.appendParams(url, param.query as Record<string, Object>);
    }
    return url;
  }

  /**
   * post请求 - json格式
   * @param postParam post请求入参,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async post<E>(postParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(postParam, 'POST', EfRcpClientApi.resolveUrl(postParam));
    if (postParam.isParams !== true) {
      EfRcpClientApi.setJsonContent(request, postParam.query);
    }
    return this.execute<E>(request, postParam, cls, securityCfg);
  }

  /**
   * post请求 - 普通表单
   * @param postParam post请求入参,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async postForm<E>(postParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(postParam, 'POST', EfRcpClientApi.resolveUrl(postParam),
      'application/x-www-form-urlencoded');
    if (postParam.isParams !== true && postParam.query) {
      request.content = new rcp.Form(EfRcpClientApi.stripNull(postParam.query) as rcp.FormFields);
    }
    return this.execute<E>(request, postParam, cls, securityCfg);
  }

  /**
   * post请求 - multipart表单,可附带附件
   * @param postParam post请求入参,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async postMultipartForm<E>(postParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    //rcp会在content-type后自动追加boundary
    const request = this.buildRequest(postParam, 'POST', EfRcpClientApi.resolveUrl(postParam),
      'multipart/form-data');
    if (postParam.isParams !== true && postParam.query) {
      request.content = new rcp.MultipartForm(postParam.query as rcp.MultipartFormFields);
    }
    return this.execute<E>(request, postParam, cls, securityCfg);
  }

  /**
   * get请求
   * @param getParam get请求入参,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async get<E>(getParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(getParam, 'GET', EfRcpClientApi.resolveUrl(getParam));
    return this.execute<E>(request, getParam, cls, securityCfg);
  }

  /**
   * put请求
   * @param putParam put请求入参,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async put<E>(putParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(putParam, 'PUT', EfRcpClientApi.resolveUrl(putParam));
    if (putParam.isParams !== true) {
      EfRcpClientApi.setJsonContent(request, putParam.query);
    }
    return this.execute<E>(request, putParam, cls, securityCfg);
  }

  /**
   * putForm请求
   * @param putParam put请求入参,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async putForm<E>(putParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(putParam, 'PUT', EfRcpClientApi.resolveUrl(putParam),
      'application/x-www-form-urlencoded');
    if (putParam.isParams !== true && putParam.query) {
      request.content = new rcp.Form(EfRcpClientApi.stripNull(putParam.query) as rcp.FormFields);
    }
    return this.execute<E>(request, putParam, cls, securityCfg);
  }

  /**
   * delete请求
   * @param deleteParam delete请求入参,详见efRcpConfig.deleteParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async delete<E>(deleteParam: efRcpConfig.deleteParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(deleteParam, 'DELETE', deleteParam.url);
    //判断是否body传参,空对象不发送请求体
    if (deleteParam.query && Object.keys(deleteParam.query as object).length > 0) {
      EfRcpClientApi.setJsonContent(request, deleteParam.query);
    }
    return this.execute<E>(request, deleteParam, cls, securityCfg);
  }
  /**
   * delete请求 - 表单参数(3.0新增,IBZMWF)
   * @param deleteParam delete请求入参,详见efRcpConfig.requestBaseParams,isParams为true时参数拼接到URL
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async deleteForm<E>(deleteParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(deleteParam, 'DELETE', EfRcpClientApi.resolveUrl(deleteParam),
      'application/x-www-form-urlencoded');
    if (deleteParam.isParams !== true && deleteParam.query) {
      request.content = new rcp.Form(EfRcpClientApi.stripNull(deleteParam.query) as rcp.FormFields);
    }
    return this.execute<E>(request, deleteParam, cls, securityCfg);
  }


  /**
   * patch请求
   * @param patchParam  patch请求所需参数,详见efRcpConfig.requestBaseParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg  本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async patch<E>(patchParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    const request = this.buildRequest(patchParam, 'PATCH', EfRcpClientApi.resolveUrl(patchParam));
    if (patchParam.isParams !== true) {
      EfRcpClientApi.setJsonContent(request, patchParam.query);
    }
    return this.execute<E>(request, patchParam, cls, securityCfg);
  }

  /**
   * SSE 流式请求(2.1.0新增),用于大模型对话、服务端推送等 text/event-stream 接口
   * 沿用全局 baseURL、公共头、token、日志、拦截器;按 SSE 规范解析 data/event/id/retry、多行 data,自动忽略心跳和 [DONE]
   * @param sseParam 请求入参,详见efRcpConfig.streamParams;传了 query 默认用 POST + JSON 请求体
   * @param sseEvent 回调,详见efRcpConfig.sseEvent,onMessage 必填
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 取消函数,调用即取消请求(取消后只回调 onClose,不回调 onError)
   */
  sse(sseParam: efRcpConfig.streamParams, sseEvent: efRcpConfig.sseEvent,
    securityCfg?: efRcpConfig.securityCfg): EfRcpCancel {
    //1.文本解码器,stream模式下被拆开的汉字会留到下一块再解码
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: false });
    //2.SSE解析器,每解析出一条消息就回调 onMessage
    const parser = new EfSseParser((msg: EfSseMessage) => {
      EfRcpClientApi.safeCall(() => sseEvent.onMessage(msg));
    });
    //3.发起流式请求
    return this.openStream(sseParam, 'text/event-stream', {
      onOpen: sseEvent.onOpen,
      onChunk: (chunk: ArrayBuffer) => {
        parser.feed(decoder.decodeToString(new Uint8Array(chunk), { stream: true }));
      },
      onFinish: () => {
        parser.feed(decoder.decodeToString(new Uint8Array(0), { stream: false }));
        parser.end();
      },
      onError: sseEvent.onError,
      onClose: sseEvent.onClose,
      isStreamType: (contentType: string) => contentType.includes('event-stream')
    }, securityCfg);
  }

  /**
   * 原始流式请求(2.1.0新增),用于不是 SSE 格式的流式接口(如 NDJSON、纯文本流),边收边回调
   * @param streamParam 请求入参,详见efRcpConfig.streamParams;传了 query 默认用 POST + JSON 请求体
   * @param streamEvent 回调,详见efRcpConfig.streamEvent,onData 为原始字节,onText 为解码后的文本
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 取消函数,调用即取消请求(取消后只回调 onClose,不回调 onError)
   */
  stream(streamParam: efRcpConfig.streamParams, streamEvent: efRcpConfig.streamEvent,
    securityCfg?: efRcpConfig.securityCfg): EfRcpCancel {
    //1.需要文本时才创建解码器
    const decoder = streamEvent.onText ? util.TextDecoder.create('utf-8', { ignoreBOM: false }) : undefined;
    //2.发起流式请求
    return this.openStream(streamParam, '*/*', {
      onOpen: streamEvent.onOpen,
      onChunk: (chunk: ArrayBuffer) => {
        if (streamEvent.onData) {
          const onData = streamEvent.onData;
          EfRcpClientApi.safeCall(() => onData(chunk));
        }
        if (decoder && streamEvent.onText) {
          const text = decoder.decodeToString(new Uint8Array(chunk), { stream: true });
          const onText = streamEvent.onText;
          if (text) {
            EfRcpClientApi.safeCall(() => onText(text));
          }
        }
      },
      onFinish: () => {
        if (decoder && streamEvent.onText) {
          const text = decoder.decodeToString(new Uint8Array(0), { stream: false });
          const onText = streamEvent.onText;
          if (text) {
            EfRcpClientApi.safeCall(() => onText(text));
          }
        }
      },
      onError: streamEvent.onError,
      onClose: streamEvent.onClose,
      isStreamType: (contentType: string) => true
    }, securityCfg);
  }

  /**
   * 执行用户回调,回调里的异常不影响后续数据接收
   * @param fn 回调
   */
  private static safeCall(fn: () => void): void {
    try {
      fn();
    } catch (e) {
      console.error('efRcp流式回调执行异常:' + JSON.stringify(e) + ' ' + (e as Error).message);
    }
  }

  /**
   * 构建流式请求对象
   * @param param 流式请求入参
   * @param accept 默认的accept请求头
   * @param securityCfg 本次请求的证书配置
   * @param handler 数据回调
   * @returns 请求对象
   */
  private buildStreamRequest(param: efRcpConfig.streamParams, accept: string,
    securityCfg: efRcpConfig.securityCfg | undefined, handler: rcp.HttpEventsHandler): rcp.Request {
    //1.请求方式:没指定时有参数用POST,没参数用GET
    const hasQuery = param.query !== undefined && param.query !== null;
    const method: string = param.method ?? (hasQuery ? 'POST' : 'GET');
    //2.请求地址,GET请求的query拼到URL上
    let url = EfRcpClientApi.resolveUrl(param);
    if (method === 'GET' && hasQuery && param.isParams !== true) {
      url = EfRcpClientApi.appendParams(url, EfRcpClientApi.stripNull(param.query as Record<string, Object>));
    }
    const request = this.buildRequest(param, method, url, 'application/json', param.withToken !== false);
    EfRcpClientApi.rawUrls.delete(request.id);
    //3.请求体
    if (method !== 'GET' && param.isParams !== true) {
      EfRcpClientApi.setJsonContent(request, param.query);
    }
    //4.默认accept
    const headers: rcp.RequestHeaders = request.headers ?? {};
    if (!Object.keys(headers).some((key) => key.toLowerCase() === 'accept')) {
      headers['accept'] = accept;
    }
    request.headers = headers;
    //5.超时:连接超时沿用全局,总时长默认10分钟,空闲超时默认60秒
    const globalTimeout = this.rcp.builder().configuration?.requestConfiguration?.transfer?.timeout;
    const timeout: rcp.Timeout = {
      connectMs: param.timeout?.connectMs ?? globalTimeout?.connectMs ?? 5000,
      transferMs: param.timeout?.transferMs ?? 600000,
      inactivityMs: param.idleTimeout ?? 60000
    };
    const cfg = EfRcpClientApi.ensureConfiguration(request);
    cfg.transfer = { autoRedirect: true, timeout: timeout };
    //6.证书
    if (securityCfg) {
      cfg.security = EfRcpClientApi.buildSecurity(securityCfg);
    }
    //7.分段接收响应体
    cfg.tracing = { httpEventsHandler: handler };
    return request;
  }

  /**
   * 流式请求核心:边收边回调,非 2xx 收完后统一走 onError
   * @param param 流式请求入参
   * @param accept 默认的accept请求头
   * @param handler 处理器
   * @param securityCfg 本次请求的证书配置
   * @returns 取消函数
   */
  private openStream(param: efRcpConfig.streamParams, accept: string, handler: StreamHandler,
    securityCfg?: efRcpConfig.securityCfg): EfRcpCancel {
    //状态码,0表示还不知道(API18/19 没有 onStatusCodeReceive)
    let statusCode = 0;
    //响应头
    let respHeaders: rcp.ResponseHeaders = {};
    //0:还没决定 1:边收边回调 2:先缓存(非2xx或还不确定)
    let mode = 0;
    //缓存的数据
    let cached: ArrayBuffer[] = [];
    let opened = false;
    let closed = false;
    let canceled = false;
    //连接成功
    const open = (): void => {
      if (!opened) {
        opened = true;
        if (handler.onOpen) {
          const onOpen = handler.onOpen;
          EfRcpClientApi.safeCall(() => onOpen(statusCode, respHeaders));
        }
      }
    };
    //结束,只回调一次
    const close = (): void => {
      if (!closed) {
        closed = true;
        cached = [];
        if (handler.onClose) {
          const onClose = handler.onClose;
          EfRcpClientApi.safeCall(() => onClose());
        }
      }
    };
    //出错
    const fail = (err: EfRcpError): void => {
      if (!closed && handler.onError) {
        const onError = handler.onError;
        EfRcpClientApi.safeCall(() => onError(err));
      }
      close();
    };
    //1.回调处理器
    const eventsHandler: rcp.HttpEventsHandler = {
      onStatusCodeReceive: (code: number) => {
        statusCode = code;
      },
      onHeaderReceive: (headers: rcp.ResponseHeaders) => {
        respHeaders = headers;
      },
      onDataReceive: (incomingData: ArrayBuffer) => {
        if (closed || canceled) {
          return incomingData.byteLength;
        }
        //第一次收到数据时决定是边收边回调还是先缓存
        if (mode === 0) {
          if (statusCode > 0) {
            mode = RcpResponseUtil.isSuccess(statusCode) ? 1 : 2;
          } else {
            const contentType = RcpResponseUtil.getHeader(respHeaders, 'content-type').toLowerCase();
            mode = handler.isStreamType(contentType) ? 1 : 2;
          }
          if (mode === 1) {
            open();
          }
        }
        if (mode === 1) {
          handler.onChunk(incomingData);
        } else {
          cached.push(incomingData);
        }
        return incomingData.byteLength;
      }
    };
    //2.构建请求
    let session: rcp.Session;
    let request: rcp.Request;
    try {
      session = this.rcp.builder();
      request = this.buildStreamRequest(param, accept, securityCfg, eventsHandler);
    } catch (e) {
      const err = EfRcpClientApi.toEfRcpError(e as Object);
      Promise.resolve().then((): void => fail(err));
      return (): void => {
      };
    }
    //3.发送请求
    session.fetch(request).then((response: rcp.Response) => {
      if (closed || canceled) {
        close();
        return;
      }
      statusCode = response.statusCode;
      if (response.headers) {
        respHeaders = response.headers;
      }
      if (RcpResponseUtil.isSuccess(statusCode)) {
        //2xx:还没回调过的数据补发
        if (mode !== 1) {
          mode = 1;
          open();
          cached.forEach((chunk) => handler.onChunk(chunk));
          cached = [];
        }
        //没有走分段回调时(兜底)从body取
        if (response.body && response.body.byteLength > 0) {
          handler.onChunk(response.body);
        }
        handler.onFinish();
        close();
      } else {
        //非2xx:错误码为HTTP状态码,错误信息为服务端返回的内容
        fail(EfRcpClientApi.buildStreamError(statusCode, request.method, cached, response.body));
      }
    }).catch((e: Object) => {
      if (canceled) {
        close();
      } else {
        fail(EfRcpClientApi.toEfRcpError(e));
      }
    }).finally(() => {
      RcpRequestStore.delete(request.id);
    });
    //4.返回取消函数
    return (): void => {
      if (closed || canceled) {
        return;
      }
      canceled = true;
      try {
        session.cancel(request);
      } catch (e) {
        //请求可能已结束
      }
      close();
    };
  }

  /**
   * 构建流式请求的HTTP错误
   * @param statusCode HTTP状态码
   * @param method 请求方式
   * @param cached 缓存的响应数据
   * @param body 响应体
   * @returns 错误对象
   */
  private static buildStreamError(statusCode: number, method: string, cached: ArrayBuffer[],
    body?: ArrayBuffer): EfRcpError {
    //1.拼接响应内容
    let text = '';
    try {
      const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      cached.forEach((chunk) => {
        text += decoder.decodeToString(new Uint8Array(chunk), { stream: true });
      });
      if (body && body.byteLength > 0) {
        text += decoder.decodeToString(new Uint8Array(body), { stream: true });
      }
      text += decoder.decodeToString(new Uint8Array(0), { stream: false });
    } catch (e) {
      text = '';
    }
    //2.有内容返回内容,没有返回默认提示
    const message = text.trim() ? text.trim() : `efRcp【${method}】流式请求失败,HTTP状态码:${statusCode}`;
    return new EfRcpError(statusCode, method + '流式请求异常提醒', message);
  }

  /**
   * 取消请求
   * @param url 待取消的完整URL(包含baseURL和参数)
   */
  async cancel(url: string) {
    let request = EfRcpClientApi.pending.get(url);
    if (!request) {
      //兼容传入不带baseURL的地址
      for (const entry of EfRcpClientApi.pending.entries()) {
        if (entry[0].endsWith(url) || url.endsWith(entry[0])) {
          request = entry[1];
          break;
        }
      }
    }
    if (request) {
      this.rcp.builder().cancel(request);
    }
  }

  /**
   * 上传文件 - MultipartFormFields形式
   * @param uploadParam uploadFile请求入参,详见efRcpConfig.uploadParams
   * @param cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async uploadFile<E>(uploadParam: efRcpConfig.uploadParams, cls?: ClassConstructor<E>,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>> {
    //rcp会在content-type后自动追加boundary
    const request = this.buildRequest(uploadParam, 'POST', uploadParam.url, 'multipart/form-data');
    request.content = new rcp.MultipartForm(uploadParam.fileInfo);
    //是否需要断点续传
    if (uploadParam.transferRange && (uploadParam.transferRange.from || uploadParam.transferRange.to)) {
      request.transferRange = { from: uploadParam.transferRange.from, to: uploadParam.transferRange.to };
    }
    //单次请求的进度回调
    const onProgress = uploadParam.onProgress;
    if (onProgress) {
      EfRcpClientApi.ensureConfiguration(request).tracing = {
        httpEventsHandler: {
          onUploadProgress: (totalSize: number, transferredSize: number) => {
            onProgress(EfRcpClientApi.toPercent(totalSize, transferredSize), totalSize, transferredSize);
          }
        }
      };
    }
    return this.execute<E>(request, uploadParam, cls, securityCfg);
  }

  /**
   * 获取下载文件的保存路径,并准备好目录(已存在的同名文件会被删除)
   */
  private static prepareDownloadPath(downloadParam: efRcpConfig.downloadParams): string {
    let filePath = downloadParam.filePath;
    if (!filePath) {
      if (!downloadParam.fileName) {
        throw new EfRcpError(12307, '下载参数异常', 'downloadParams的fileName和filePath不能同时为空~');
      }
      filePath = EfContext.getAbilityContext().filesDir + '/' + downloadParam.fileName;
    }
    const dir = filePath.substring(0, filePath.lastIndexOf('/'));
    if (dir && !fs.accessSync(dir)) {
      fs.mkdirSync(dir, true);
    }
    if (fs.accessSync(filePath)) {
      fs.unlinkSync(filePath);
    }
    return filePath;
  }

  /**
   * 构建下载请求(携带token、公共header、证书、进度回调)
   */
  private buildDownloadRequest(downloadParam: efRcpConfig.downloadParams,
    destination: rcp.ResponseBodyDestination): rcp.Request {
    //下载请求不强制content-type
    const request = this.buildRequest(downloadParam, 'GET', downloadParam.url, '');
    request.destination = destination;
    const onProgress = downloadParam.onProgress;
    const onStart = downloadParam.onStart;
    if (onProgress || onStart) {
      const handler: rcp.HttpEventsHandler = {};
      if (onProgress) {
        handler.onDownloadProgress = (totalSize: number, transferredSize: number) => {
          onProgress(EfRcpClientApi.toPercent(totalSize, transferredSize), totalSize, transferredSize);
        };
      }
      if (onStart) {
        //收到响应头时就回调文件大小(ICYKZC)
        handler.onHeaderReceive = (headers: rcp.ResponseHeaders) => {
          const length = Number(RcpResponseUtil.getHeader(headers, 'content-length'));
          onStart(isNaN(length) || length <= 0 ? -1 : length, headers);
        };
      }
      EfRcpClientApi.ensureConfiguration(request).tracing = { httpEventsHandler: handler };
    }
    return request;
  }

  /**
   * 下载结果处理:2xx返回保存路径,否则删除残留文件并返回错误
   */
  private static downloadHandler(filePath: string): ResponseHandler<string> {
    return (response: rcp.Response): EfRcpResponse<string> => {
      if (RcpResponseUtil.isSuccess(response.statusCode)) {
        return { data: filePath, statusCode: response.statusCode, headers: response.headers };
      }
      try {
        if (fs.accessSync(filePath)) {
          fs.unlinkSync(filePath);
        }
      } catch (e) {
        //忽略删除失败
      }
      return {
        error: RcpResponseUtil.buildHttpError(response, 'GET'),
        statusCode: response.statusCode,
        headers: response.headers
      };
    }
  }

  /**
   * 下载文件 - 保存路径方式
   * 3.0 起成功时 data 为文件保存的完整路径;非 2xx 返回 error 并删除残留文件
   * @param downloadParam 下载请求入参,详见efRcpConfig.downloadParams
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async downloadFile(downloadParam: efRcpConfig.downloadParams,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<string>> {
    let filePath: string;
    try {
      filePath = EfRcpClientApi.prepareDownloadPath(downloadParam);
    } catch (e) {
      return { error: EfRcpClientApi.toEfRcpError(e as Object) };
    }
    const request = this.buildDownloadRequest(downloadParam, { kind: 'file', file: filePath });
    return this.execute<string>(request, downloadParam, undefined, securityCfg,
      EfRcpClientApi.downloadHandler(filePath));
  }

  /**
   * 下载文件 - 保存流形式,调用方式与downloadFile一致
   * 3.0 起成功时 data 为文件保存的完整路径;非 2xx 返回 error 并删除残留文件
   * @param downloadParam 下载请求入参,详见efRcpConfig.downloadParams
   * @param securityCfg 本次请求需要更换的证书入参信息,详见efRcpConfig.securityCfg,不需要则不传
   * @returns 响应结果
   */
  async downloadStream(downloadParam: efRcpConfig.downloadParams,
    securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<string>> {
    let filePath: string;
    let stream: fs.Stream;
    try {
      filePath = EfRcpClientApi.prepareDownloadPath(downloadParam);
      stream = fs.createStreamSync(filePath, 'w+');
    } catch (e) {
      return { error: EfRcpClientApi.toEfRcpError(e as Object) };
    }
    try {
      const request = this.buildDownloadRequest(downloadParam, { kind: 'stream', stream: stream });
      return await this.execute<string>(request, downloadParam, undefined, securityCfg,
        EfRcpClientApi.downloadHandler(filePath));
    } finally {
      try {
        stream.closeSync();
      } catch (e) {
        //流可能已被关闭
      }
    }
  }
}

//抛出
export const efRcpClientApi = new EfRcpClientApi();
