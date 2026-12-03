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

/**
 * @Author csx
 * @DateTime 2026/12/03
 * @TODO RcpRequestStore 保存每个请求的自定义参数(3.0新增),供拦截器读取(ICO78J)
 * rcp.Request 不能挂自定义字段,这里按 request.id 记录,请求结束后自动清除
 */
export class RcpRequestStore {
  private static extras: Map<string, Record<string, Object>> = new Map();

  static set(requestId: string, extra?: Record<string, Object>): void {
    if (extra) {
      RcpRequestStore.extras.set(requestId, extra);
    }
  }

  static get(requestId: string): Record<string, Object> | undefined {
    return RcpRequestStore.extras.get(requestId);
  }

  static delete(requestId: string): void {
    RcpRequestStore.extras.delete(requestId);
  }
}
