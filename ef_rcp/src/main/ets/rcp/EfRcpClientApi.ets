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

/**
 * 自定义的响应处理(用于下载等场景)
 */
type ResponseHandler<E> = (response: rcp.Response) => EfRcpResponse<E>;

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
   * @returns 拼接完公共系列全部完整header
   */
  private buildHeaders(headers?: Record<string, string>, defaultContentType: string = 'application/json'):
    rcp.RequestHeaders {
    //需要添加的header对象
    let addHead: rcp.RequestHeaders = {};
    //是否需要拼接token
    if (efRcpConfig.token.tokenValue) {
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
   */
  private buildRequest(param: efRcpConfig.commonParams, method: string, url: string,
    defaultContentType: string = 'application/json'): rcp.Request {
    if (param.baseURL) {
      url = param.baseURL + url;
    }
    const request = new rcp.Request(url, method as rcp.HttpMethod,
      this.buildHeaders(param.headers, defaultContentType), undefined,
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
