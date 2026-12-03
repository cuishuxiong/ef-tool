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
import { RcpResponseUtil } from './RcpResponseUtil';
import { EfRcpError } from './EfRcpError';
import { efRcpConfig } from './efRcpConfig';
import { BusinessError } from '@kit.BasicServicesKit';

/**
 * @Author csx
 * @DateTime 2024/8/15 19:07
 * @TODO EfBusinessCodeInterceptor  内置针对于业务系统内部请求自定义code拦截器
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export class EfBusinessCodeInterceptor implements rcp.Interceptor {
  /**
   * 编码监听
   */
  private businessCodeEventListener: efRcpConfig.businessCodeEvent;

  constructor(businessCodeEventListener: efRcpConfig.businessCodeEvent) {
    this.businessCodeEventListener = businessCodeEventListener;
  }

  /**
   * 拦截器
   * @param context
   * @param next
   * @returns
   */
  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    try {
      //响应对象
      const response = await next.handle(context);
      //无监听则抛出异常
      if (this.businessCodeEventListener) {
        //设置监听
        //1.将响应数据转换成json
        if (response) {
          let code = this.businessCodeEventListener.businessCodeName;
          //如果有业务异常编码code
          if (code) {
            //仅解析文本类响应,支持字符串/数字/布尔类型的业务编码以及 a.b 形式的路径
            if (RcpResponseUtil.isTextResponse(response)) {
              let codeValue = RcpResponseUtil.extractValue(RcpResponseUtil.getText(response), code);
              if (codeValue !== undefined) {
                this.businessCodeEventListener.listener(codeValue);
              }
            }
          } else {
            let efRcpError = new EfRcpError(10010, '业务级别响应码监听异常',
              '未设置业务编码监听对应的code属性efRcpConfig.businessCodeEvent.businessCodeName~');
            return Promise.reject(efRcpError);
          }
        }
      } else {
        let efRcpError = new EfRcpError(10010, '业务级别响应码监听异常',
          '启用业务级别响应码监听请设置efRcpConfig.businessCodeEvent属性~');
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
