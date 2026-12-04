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
import { EfAiResponse } from './EfAiModels';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAiTask 一次流式对话,chatStream()/sendStream() 的返回值,可以取消,也可以 await 等待结果
 * @Use const task = ai.chatStream('你好', { onDelta: (t, full) => this.text = full });
 *      task.cancel();               //停止生成
 *      const res = await task.wait(); //等待结束,拿到完整结果
 */
export class EfAiTask {
  /**
   * 取消函数
   */
  private cancelFn: () => void = () => {
  };
  /**
   * 结果
   */
  private result: Promise<EfAiResponse>;
  /**
   * 是否还在进行中
   */
  private running: boolean = true;

  /**
   * @param result 结果
   */
  constructor(result: Promise<EfAiResponse>) {
    this.result = result.then((res: EfAiResponse) => {
      this.running = false;
      return res;
    });
  }

  /**
   * 创建一个直接失败的任务(内部使用)
   * @param error 错误
   * @returns 任务
   */
  static failed(error: EfRcpError): EfAiTask {
    const task = new EfAiTask(Promise.resolve<EfAiResponse>({ error: error }));
    task.running = false;
    return task;
  }

  /**
   * 设置取消函数(内部使用)
   * @param cancelFn 取消函数
   */
  setCancel(cancelFn: () => void): void {
    this.cancelFn = cancelFn;
  }

  /**
   * 取消(停止生成),已经收到的内容会通过 onDone 返回,reply.finishReason 为 cancel
   */
  cancel(): void {
    //1.已结束不处理
    if (!this.running) {
      return;
    }
    //2.取消请求
    this.cancelFn();
  }

  /**
   * 是否还在生成中
   * @returns true表示进行中
   */
  isRunning(): boolean {
    return this.running;
  }

  /**
   * 等待结束
   * @returns 对话结果,成功放 data(取消时 data.finishReason 为 cancel),失败放 error
   */
  wait(): Promise<EfAiResponse> {
    return this.result;
  }
}
