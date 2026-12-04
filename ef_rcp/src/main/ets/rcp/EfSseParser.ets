/**
 Copyright 2026 csx - @yunkss/ef_rcp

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

import { JSON } from '@kit.ArkTS';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfSseMessage SSE(Server-Sent Events)的一条消息(2.1.0+)
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export class EfSseMessage {
  /**
   * 事件名,服务端没有写 event: 时默认为 message
   */
  event: string = 'message';
  /**
   * 消息内容,多行 data: 会用 \n 拼接成一条
   */
  data: string = '';
  /**
   * 最后一次收到的消息ID(id:),没有则为空字符串
   */
  id: string = '';
  /**
   * 服务端建议的重连间隔(retry:),单位毫秒,没有则为 undefined
   */
  retry?: number;

  /**
   * 把 data 当作 JSON 解析
   * @returns 解析后的对象,data 不是合法 JSON 时返回 undefined
   */
  json<T>(): T | undefined {
    //1.空内容直接返回
    if (!this.data) {
      return undefined;
    }
    //2.解析失败不抛异常
    try {
      return JSON.parse(this.data) as T;
    } catch (e) {
      return undefined;
    }
  }
}

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfSseParser 按 SSE 规范(WHATWG)把文本流解析成一条条消息(2.1.0+)
 *  - 支持 data/event/id/retry 字段,多行 data,\n、\r\n、\r 三种换行(换行被拆在两次分块里也能正确处理)
 *  - 以冒号开头的注释行(常用作心跳)直接忽略
 *  - 收到 data 为 [DONE] 的消息后视为结束,之后的内容不再回调(兼容 OpenAI 风格接口)
 * @Use 一般不需要直接使用,efRcpClientApi.sse() 内部会自动解析;
 * 自己拿到文本流时也可以单独用: const parser = new EfSseParser((msg) => {}); parser.feed(text); parser.end();
 */
export class EfSseParser {
  /**
   * 解析出一条消息时的回调
   */
  private onMessage: (msg: EfSseMessage) => void;
  /**
   * 结束标记,收到 data 等于它的消息后停止解析,传空字符串表示不处理
   */
  private doneFlag: string;
  /**
   * 还没有遇到换行的残留文本
   */
  private buffer: string = '';
  /**
   * 上一个分块是否以 \r 结尾(用来判断下一个分块开头的 \n 是否属于同一个 \r\n)
   */
  private lastIsCR: boolean = false;
  /**
   * 当前消息的 data 行
   */
  private dataLines: string[] = [];
  /**
   * 当前消息是否出现过 data 字段
   */
  private hasData: boolean = false;
  /**
   * 当前消息的事件名
   */
  private eventName: string = '';
  /**
   * 最后的消息ID,按规范会延续到后面的消息
   */
  private lastId: string = '';
  /**
   * 当前消息的 retry
   */
  private retry?: number;
  /**
   * 是否已经是流的开头(用于去掉 BOM)
   */
  private first: boolean = true;
  /**
   * 是否已经收到结束标记
   */
  private done: boolean = false;

  /**
   * @param onMessage 解析出一条消息时的回调
   * @param doneFlag 结束标记,默认 [DONE],传空字符串表示不处理结束标记
   */
  constructor(onMessage: (msg: EfSseMessage) => void, doneFlag: string = '[DONE]') {
    this.onMessage = onMessage;
    this.doneFlag = doneFlag;
  }

  /**
   * 是否已经收到结束标记([DONE])
   * @returns true表示已结束
   */
  isDone(): boolean {
    return this.done;
  }

  /**
   * 送入一段文本(可以是任意位置切开的分块)
   * @param text 文本分块
   */
  feed(text: string): void {
    //1.已结束或空内容不处理
    if (this.done || !text) {
      return;
    }
    //2.流开头的 BOM 去掉
    if (this.first) {
      this.first = false;
      if (text.charCodeAt(0) === 0xFEFF) {
        text = text.substring(1);
      }
    }
    //3.上一块以 \r 结尾、这一块以 \n 开头,说明是被拆开的 \r\n,跳过这个 \n
    if (this.lastIsCR && text.startsWith('\n')) {
      text = text.substring(1);
    }
    this.lastIsCR = false;
    //4.逐个字符找换行,切出完整的行
    let data = this.buffer + text;
    let start = 0;
    for (let i = 0; i < data.length; i++) {
      const ch = data.charAt(i);
      if (ch === '\r' || ch === '\n') {
        this.parseLine(data.substring(start, i));
        if (this.done) {
          this.buffer = '';
          return;
        }
        if (ch === '\r') {
          if (i + 1 < data.length) {
            //\r\n 算一个换行
            if (data.charAt(i + 1) === '\n') {
              i++;
            }
          } else {
            //\r 在末尾,下一块开头的 \n 要跳过
            this.lastIsCR = true;
          }
        }
        start = i + 1;
      }
    }
    //5.剩下不完整的行留到下次
    this.buffer = data.substring(start);
  }

  /**
   * 流结束时调用,把最后一条没有空行结尾的消息也派发出去
   */
  end(): void {
    //1.残留的半行按一行处理
    if (!this.done && this.buffer.length > 0) {
      this.parseLine(this.buffer);
    }
    this.buffer = '';
    //2.派发最后一条
    if (!this.done) {
      this.dispatch();
    }
  }

  /**
   * 解析一行
   * @param line 不含换行符的一行
   */
  private parseLine(line: string): void {
    //1.空行表示一条消息结束
    if (line.length === 0) {
      this.dispatch();
      return;
    }
    //2.冒号开头是注释(心跳),忽略
    if (line.startsWith(':')) {
      return;
    }
    //3.拆分字段名和值,值前面的一个空格要去掉
    let field = line;
    let value = '';
    const index = line.indexOf(':');
    if (index >= 0) {
      field = line.substring(0, index);
      value = line.substring(index + 1);
      if (value.startsWith(' ')) {
        value = value.substring(1);
      }
    }
    //4.按字段处理,不认识的字段忽略
    switch (field) {
      case 'data':
        this.dataLines.push(value);
        this.hasData = true;
        break;
      case 'event':
        this.eventName = value;
        break;
      case 'id':
        //规范要求包含 NULL 字符的 id 忽略
        if (!value.includes('\u0000')) {
          this.lastId = value;
        }
        break;
      case 'retry':
        if (/^\d+$/.test(value)) {
          this.retry = Number(value);
        }
        break;
      default:
        break;
    }
  }

  /**
   * 派发当前消息并重置
   */
  private dispatch(): void {
    //1.没有 data 的消息不派发(规范要求)
    if (!this.hasData) {
      this.eventName = '';
      this.retry = undefined;
      return;
    }
    //2.组装消息
    const msg = new EfSseMessage();
    msg.data = this.dataLines.join('\n');
    msg.event = this.eventName ? this.eventName : 'message';
    msg.id = this.lastId;
    msg.retry = this.retry;
    //3.重置当前消息
    this.dataLines = [];
    this.hasData = false;
    this.eventName = '';
    this.retry = undefined;
    //4.结束标记不回调
    if (this.doneFlag && msg.data.trim() === this.doneFlag) {
      this.done = true;
      return;
    }
    this.onMessage(msg);
  }
}
