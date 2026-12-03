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


import { EfContext } from '@yunkss/ef_core';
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
    Logger.init('efRcp', EfContext.getContext(), 0xFF00);
    try {
      if (efRcpConfig.logger.enable) {
        Logger.debug("--------请求信息---------", "");
        Logger.debug("--------请求URL:", (context.request.url.href));
        Logger.debug("--------请求方式:", context.request.method);
        if (context.request.headers) {
          Logger.debug("--------请求  头:", JSONObject.toJSONString(context.request.headers as object));
        }
        if (context.request.cookies) {
          Logger.debug("--------请求cookie:", JSONObject.toJSONString(context.request.cookies as object));
        }
        if (context.request.content) {
          Logger.debug("--------请求入参:", context.request.content.toString() as string);
        }
      }
      //获取响应结果
      const response = await next.handle(context);
      if (efRcpConfig.logger.enable) {
        //是否开启打印日志
        Logger.debug("--------响应信息---------", "");
        Logger.debug("--------响应状态:", response.statusCode + "");
        if (RcpResponseUtil.isTextResponse(response)) {
          Logger.debug("--------响应内容:", RcpResponseUtil.getText(response));
        } else {
          Logger.debug("--------响应内容:", `<${RcpResponseUtil.getHeader(response.headers, 'content-type')} ${response.body?.byteLength ?? 0}B>`);
        }
      }
      return response;
    } catch (error) {
      //抛出
      return Promise.reject(error);
    }
  }
}