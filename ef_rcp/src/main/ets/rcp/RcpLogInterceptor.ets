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
import { Logger } from '@yunkss/ef_core'
import { RcpResponseUtil } from './RcpResponseUtil';
import { JSONObject } from '@yunkss/ef_json';
import { efRcpConfig } from './efRcpConfig';
import { EfRcpError } from './EfRcpError';


/**
 * @Author csx
 * @DateTime 2024/7/24 00:02
 * @TODO RcpInterceptor  rcp日志拦截器配置
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export class RcpLogInterceptor implements rcp.Interceptor {
  /**
   * 拦截核心
   * @param context
   * @param next
   * @returns
   */
  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    if (!efRcpConfig.logger.enable) {
      return next.handle(context);
    }
    Logger.init('efRcp');
    //3.0: 每条日志带请求ID前缀,并发请求时可以区分(IB4D7L)
    const tag = `[${context.request.id}]`;
    const start = Date.now();
    Logger.debug(tag, "--------请求信息---------");
    Logger.debug(tag, "--------请求URL:", context.request.url.href);
    Logger.debug(tag, "--------请求方式:", context.request.method);
    if (context.request.headers) {
      Logger.debug(tag, "--------请求  头:", JSON.stringify(context.request.headers));
    }
    if (context.request.cookies) {
      Logger.debug(tag, "--------请求cookie:", JSON.stringify(context.request.cookies));
    }
    if (context.request.content) {
      Logger.debug(tag, "--------请求入参:", RcpLogInterceptor.describeContent(context.request.content));
    }
    try {
      const response = await next.handle(context);
      Logger.debug(tag, "--------响应信息---------");
      Logger.debug(tag, "--------响应状态:", `${response.statusCode} 耗时${Date.now() - start}ms`);
      if (RcpResponseUtil.isTextResponse(response)) {
        Logger.debug(tag, "--------响应内容:", RcpResponseUtil.getText(response));
      } else {
        Logger.debug(tag, "--------响应内容:",
          `<${RcpResponseUtil.getHeader(response.headers, 'content-type')} ${response.body?.byteLength ?? 0}B>`);
      }
      return response;
    } catch (error) {
      Logger.error(tag, "--------请求异常:", `耗时${Date.now() - start}ms `, JSON.stringify(error));
      return Promise.reject(error);
    }
  }

  /**
   * 3.0: 请求体按类型打印,表单/对象不再输出 [object Object](IB0OVL)
   */
  private static describeContent(content: rcp.RequestContent): string {
    if (typeof content === 'string') {
      return content;
    }
    if (content instanceof ArrayBuffer) {
      return `<ArrayBuffer ${content.byteLength}B>`;
    }
    if (content instanceof rcp.Form) {
      return 'Form ' + JSON.stringify(content.fields);
    }
    if (content instanceof rcp.MultipartForm) {
      const names = Object.keys(content.fields);
      return 'MultipartForm fields=' + JSON.stringify(names);
    }
    try {
      return JSON.stringify(content) ?? String(content);
    } catch (e) {
      return String(content);
    }
  }
}