/**
 Copyright 2026 csx - @yunkss/ef_ai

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

import { EfRcpError } from '@yunkss/ef_rcp';
import {
  EfAiChatOptions, EfAiMessage, EfAiReply, EfAiResponse, EfAiSessionOptions, EfAiStreamEvent
} from './EfAiModels';
import { EfAi } from './EfAi';
import { EfAiErrors } from './EfAiErrors';
import { EfAiTask } from './EfAiTask';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAiSession 多轮会话,自动保存历史消息,只带最近 maxRounds 轮,通过 ai.session() 创建
 * @Use const session = EfAi.get().session({ system: '你是翻译助手', maxRounds: 10 });
 *      const res = await session.send('苹果用英语怎么说');
 *      const task = session.sendStream('那香蕉呢', { onDelta: (t, full) => this.text = full });
 */
export class EfAiSession {
  /**
   * 客户端
   */
  private ai: EfAi;
  /**
   * 系统设定
   */
  private system: string;
  /**
   * 最多保留几轮历史
   */
  private maxRounds: number;
  /**
   * 会话默认参数
   */
  private options?: EfAiChatOptions;
  /**
   * 历史消息(不含 system)
   */
  private history: EfAiMessage[] = [];
  /**
   * 是否正在等待回答
   */
  private busy: boolean = false;

  /**
   * @param ai 客户端
   * @param options 会话配置
   */
  constructor(ai: EfAi, options: EfAiSessionOptions) {
    this.ai = ai;
    this.system = options.system ?? '';
    this.maxRounds = options.maxRounds && options.maxRounds > 0 ? options.maxRounds : 10;
    this.options = options.options;
  }

  /**
   * 发送一条消息,等模型全部生成完再返回,问答会自动加入历史
   * @param text 要问的内容;函数调用场景用 addToolResult 回传结果后,可以不传 text 直接继续
   * @param options 本次参数,不传使用会话配置
   * @returns 对话结果,成功放 data,失败放 error(失败时本条消息不加入历史)
   */
  async send(text?: string, options?: EfAiChatOptions): Promise<EfAiResponse> {
    //1.上一条还没回复完
    if (this.busy) {
      return { error: EfAiSession.busyError() };
    }
    //2.发送
    const pending = this.pending(text);
    this.busy = true;
    const res = await this.ai.chat(this.buildMessages(pending), options ?? this.options);
    this.busy = false;
    //3.成功后加入历史
    if (res.data) {
      this.append(pending, res.data);
    }
    return res;
  }

  /**
   * 流式发送一条消息,边生成边回调,问答会自动加入历史(取消时已生成的部分也会保留)
   * @param text 要问的内容;函数调用场景用 addToolResult 回传结果后,可以传空字符串直接继续
   * @param event 回调:onDelta、onReasoning、onDone、onError
   * @param options 本次参数,不传使用会话配置
   * @returns 任务:task.cancel() 停止生成
   */
  sendStream(text: string | undefined, event: EfAiStreamEvent = {}, options?: EfAiChatOptions): EfAiTask {
    //1.上一条还没回复完
    if (this.busy) {
      const err = EfAiSession.busyError();
      Promise.resolve().then((): void => EfAi.safeCall(() => event.onError?.(err)));
      return EfAiTask.failed(err);
    }
    //2.发送,结束时更新历史
    const pending = this.pending(text);
    this.busy = true;
    return this.ai.chatStream(this.buildMessages(pending), {
      onDelta: event.onDelta,
      onReasoning: event.onReasoning,
      onDone: (reply: EfAiReply) => {
        this.busy = false;
        //取消且没有任何内容时不加入历史
        if (reply.finishReason !== 'cancel' || reply.content) {
          this.append(pending, reply);
        }
        EfAi.safeCall(() => event.onDone?.(reply));
      },
      onError: (err: EfRcpError) => {
        this.busy = false;
        EfAi.safeCall(() => event.onError?.(err));
      }
    }, options ?? this.options);
  }

  /**
   * 回传函数执行结果(模型返回 toolCalls 后,自己执行函数,再把结果传回来,然后调用 send() 继续)
   * @param toolCallId 函数调用ID,即 reply.toolCalls[i].id
   * @param content 函数执行结果,一般为 JSON 字符串
   */
  addToolResult(toolCallId: string, content: string): void {
    this.history.push({ role: 'tool', content: content, tool_call_id: toolCallId });
  }

  /**
   * 获取完整消息(含 system),可用于界面展示或保存
   * @returns 消息数组副本
   */
  getMessages(): EfAiMessage[] {
    return this.buildMessages([]);
  }

  /**
   * 恢复历史消息(如从本地存储读取后继续对话),system 消息会被忽略
   * @param messages 历史消息
   */
  setMessages(messages: EfAiMessage[]): void {
    this.history = messages.filter((m: EfAiMessage) => m.role !== 'system');
    this.trim();
  }

  /**
   * 清空历史,开始新话题
   */
  clear(): void {
    this.history = [];
  }

  /**
   * 修改系统设定
   * @param system 系统设定
   */
  setSystem(system: string): void {
    this.system = system;
  }

  /**
   * 是否正在等待回答
   * @returns true表示等待中
   */
  isBusy(): boolean {
    return this.busy;
  }

  /**
   * 本次要发送的新消息
   * @param text 用户输入
   * @returns 新消息
   */
  private pending(text?: string): EfAiMessage[] {
    return text && text.trim() ? [{ role: 'user', content: text }] : [];
  }

  /**
   * 拼接 system + 历史 + 新消息
   * @param pending 新消息
   * @returns 完整消息
   */
  private buildMessages(pending: EfAiMessage[]): EfAiMessage[] {
    const list: EfAiMessage[] = [];
    if (this.system) {
      list.push({ role: 'system', content: this.system });
    }
    this.history.forEach((m: EfAiMessage) => list.push(m));
    pending.forEach((m: EfAiMessage) => list.push(m));
    return list;
  }

  /**
   * 把问答加入历史并裁剪
   * @param pending 本次发送的消息
   * @param reply 模型回答
   */
  private append(pending: EfAiMessage[], reply: EfAiReply): void {
    pending.forEach((m: EfAiMessage) => this.history.push(m));
    const answer: EfAiMessage = { role: 'assistant', content: reply.content };
    if (reply.toolCalls.length > 0) {
      answer.tool_calls = reply.toolCalls;
    }
    this.history.push(answer);
    this.trim();
  }

  /**
   * 只保留最近 maxRounds 轮(以 user 消息为一轮的开始)
   */
  private trim(): void {
    //1.找到每一轮开始的位置
    const starts: number[] = [];
    this.history.forEach((m: EfAiMessage, i: number) => {
      if (m.role === 'user') {
        starts.push(i);
      }
    });
    //2.超出时从最早的一轮开始删
    if (starts.length > this.maxRounds) {
      this.history = this.history.slice(starts[starts.length - this.maxRounds]);
    }
  }

  /**
   * 正在回答时又发送的错误
   * @returns 错误
   */
  private static busyError(): EfRcpError {
    return EfAiErrors.of(-1, '上一条消息还没回复完,请等待结束或先调用 task.cancel() 取消');
  }
}
