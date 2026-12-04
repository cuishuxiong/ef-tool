/**
 Copyright 2026 csx - @yunkss/ef_socket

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

import { BusinessError } from '@kit.BasicServicesKit';

/**
 * @Author csx
 * @DateTime 2026/12/04 10:00
 * @TODO EfSocketError efSocket统一异常,message为中文并说明如何处理
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_socket
 */
export class EfSocketError implements BusinessError {
  /**
   * 连接未打开(未调用connect或已主动close)
   */
  static readonly NOT_CONNECTED: number = 10001;
  /**
   * 离线消息队列已满
   */
  static readonly QUEUE_FULL: number = 10002;
  /**
   * 心跳超时,判定连接已断开
   */
  static readonly HEARTBEAT_TIMEOUT: number = 10003;
  /**
   * 重连次数已用完
   */
  static readonly RECONNECT_EXHAUSTED: number = 10004;
  /**
   * 参数错误(如url格式不对)
   */
  static readonly INVALID_PARAM: number = 10005;
  /**
   * 消息发送失败
   */
  static readonly SEND_FAILED: number = 10006;
  /**
   * 连接失败/连接超时/连接异常断开
   */
  static readonly CONNECT_FAILED: number = 10007;
  /**
   * 未开启离线队列且连接未打开时发送
   */
  static readonly NOT_OPEN: number = 10008;

  /**
   * 编码,系统错误时为系统错误码,库自身错误为100xx
   */
  code: number;
  /**
   * 名称
   */
  name: string;
  /**
   * 消息(中文,包含处理建议)
   */
  message: string;
  /**
   * 堆栈信息
   */
  stack?: string | undefined;

  constructor(code: number, name: string, message: string, stack?: string) {
    this.code = code;
    this.name = name;
    this.message = message;
    if (stack) {
      this.stack = stack;
    }
  }

  /**
   * 将系统异常转换为EfSocketError,常见错误码翻译为中文并给出处理建议
   * @param e 系统抛出的异常
   * @param action 当前正在执行的动作,如"连接"、"发送消息"
   * @returns EfSocketError
   */
  static from(e: Object, action: string): EfSocketError {
    //已经是EfSocketError直接返回
    if (e instanceof EfSocketError) {
      return e;
    }
    let b = e as BusinessError;
    let code: number = b?.code ?? -1;
    //常见系统错误码翻译
    let tip = '';
    switch (code) {
      case 201:
        tip = '缺少网络权限,请在entry的module.json5中声明ohos.permission.INTERNET';
        break;
      case 401:
        tip = '参数错误,请检查url/请求头,发送的数据不能超过5MB';
        break;
      case 2302001:
        tip = 'url格式错误,应以ws://或wss://开头,且长度不能超过2048个字符';
        break;
      case 2302002:
        tip = '证书文件不存在,请检查caPath/clientCert的沙箱路径是否正确';
        break;
      case 2302003:
        tip = '连接已存在,请勿重复调用connect';
        break;
      case 2302998:
        tip = '不允许访问该域名,元服务请在AGC配置服务器域名白名单';
        break;
      default:
        tip = b?.message ? b.message : JSON.stringify(e);
        break;
    }
    //服务端拒绝升级为WebSocket时,系统返回的data为HTTP状态码(如401/403/404)
    let data = (e as BusinessError<string>)?.data;
    if (data !== undefined && data !== null && /^\d{3}$/.test(String(data))) {
      let status = Number(data);
      code = status;
      tip = `服务端拒绝了握手(HTTP ${status}),请检查url路径、token/请求头、子协议是否正确`;
    } else if (code === 200) {
      //系统用200表示没有完成WebSocket握手,通常是网络不可用或服务端连不上
      tip = '无法连接到服务端,请检查网络是否可用、服务端是否启动、url和端口是否正确';
    }
    return new EfSocketError(code, 'efSocket' + action + '异常', `${action}失败:${tip}`, b?.stack);
  }

  toString(): string {
    return JSON.stringify(this);
  }

  getCode(): number {
    return this.code;
  }

  getName(): string {
    return this.name;
  }

  getMessage(): string {
    return this.message;
  }
}
