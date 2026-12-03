/**
 Copyright 2024 csx - @yunkss/ef_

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
import { rcp } from "@kit.RemoteCommunicationKit";
import { efRcpConfig } from "./efRcpConfig";
import { BusinessError } from "@kit.BasicServicesKit";
import { RcpResponseUtil } from './RcpResponseUtil';
import { EfRcpError } from "./EfRcpError";

/**
 * @Author csx
 * @DateTime 2024/11/7 08:01:04
 * @TODO EfCodeInterceptor  系统级别和业务级别编码拦截器
 */
export class EfCodeInterceptor implements rcp.Interceptor {
  /**
   * 编码监听
   */
  private codeEventListener: efRcpConfig.codeEvent;

  constructor(codeEventListener: efRcpConfig.codeEvent) {
    this.codeEventListener = codeEventListener;
  }

  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    try {
      //响应对象
      const response = await next.handle(context);
      //无监听则抛出异常
      if (this.codeEventListener) {
        //设置监听
        //1.将响应数据转换成json
        if (response) {
          let code = this.codeEventListener.businessCodeName;
          //如果有业务异常编码code
          if (code) {
            //仅解析文本类响应,支持字符串/数字/布尔类型的业务编码以及 a.b 形式的路径
            let codeValue: Object | null | undefined = undefined;
            if (RcpResponseUtil.isTextResponse(response)) {
              codeValue = RcpResponseUtil.extractValue(RcpResponseUtil.getText(response), code);
            }
            //找到业务编码,或者HTTP状态码非2xx时回调(未找到业务编码时传null)
            if (codeValue !== undefined || !RcpResponseUtil.isSuccess(response.statusCode)) {
              this.codeEventListener.listener(response.statusCode, codeValue === undefined ? null : codeValue);
            }
          } else {
            let efRcpError = new EfRcpError(11010, '响应码监听异常',
              '未设置业务编码监听对应的code属性efRcpConfig.codeEvent.businessCodeName~');
            return Promise.reject(efRcpError);
          }
        }
      } else {
        let efRcpError = new EfRcpError(11010, '响应码监听异常',
          '启用响应码监听请设置efRcpConfig.codeEvent属性~');
        return Promise.reject(efRcpError);
      }
      return response;
    } catch (error) {
      let b = error as BusinessError;
      //抛出
      return Promise.reject(b);
    }
  }
}
