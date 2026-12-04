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

import { efSecureConfig } from './efSecureConfig';
import { EfSecureInterceptor } from './EfSecureInterceptor';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfSecure 国密应用层加密通道入口,一行配置接入ef_rcp,业务代码不用改
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure
 */
export class EfSecure {
  /**
   * 创建加密通道拦截器,在EntryAbility中配置一次即可:
   *   efRcp.setBaseURL('https://api.xx.com')
   *     .addCustomInterceptors([EfSecure.interceptor({ serverPubKey: '04...' })])
   *     .create();
   * 之后 efRcpClientApi.post/get 等请求自动加密、自动解密
   * @param options 加密通道配置,只有serverPubKey必填,详见efSecureConfig.secureOptions
   * @returns 拦截器实例,可调用info()查看会话、reset()清除会话
   */
  static interceptor(options: efSecureConfig.secureOptions): EfSecureInterceptor {
    return new EfSecureInterceptor(options);
  }
}
