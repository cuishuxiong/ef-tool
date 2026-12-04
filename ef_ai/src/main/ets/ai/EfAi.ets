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

import { EfRcp, EfRcpClientApi, EfRcpError, EfSseMessage, efRcpConfig } from '@yunkss/ef_rcp';
import { Logger } from '@yunkss/ef_core';
import { JSON } from '@kit.ArkTS';
import {
  EfAiChatOptions,
  EfAiMessage,
  EfAiOptions,
  EfAiReply,
  EfAiResponse,
  EfAiSessionOptions,
  EfAiStreamEvent,
  EfAiTool,
  EfAiToolCall,
  EfAiUsage,
  RawCompletion,
  RawMessage,
  RawToolCall,
  RawUsage
} from './EfAiModels';
import { EfAiErrors } from './EfAiErrors';
import { EfAiTask } from './EfAiTask';
import { EfAiSession } from './EfAiSession';

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAi 大模型对话客户端,兼容 OpenAI Chat Completions 协议(DeepSeek、通义千问、Kimi、智谱、Ollama 等)
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ai
 *      const ai = EfAi.create({ apiKey: '你的Key' });   //默认 DeepSeek 地址和 deepseek-chat 模型
 *      const res = await ai.chat('你好');               //res.data?.content 为回答
 *      const task = ai.chatStream('你好', { onDelta: (t, full) => this.text = full });
 *      其他页面直接 EfAi.get() 拿到最后一次创建的客户端
 */
export class EfAi {
  /**
   * 默认接口地址(DeepSeek)
   */
  static readonly DEFAULT_BASE_URL: string = 'https://api.deepseek.com';
  /**
   * 默认模型
   */
  static readonly DEFAULT_MODEL: string = 'deepseek-chat';
  /**
   * 最后一次创建的客户端
   */
  private static defaultAi?: EfAi;
  /**
   * 配置
   */
  private options: EfAiOptions;
  /**
   * 是否已通过 create 配置
   */
  private configured: boolean;
  /**
   * 独立的 efRcp 实例,不受全局 efRcp 的拦截器、token、公共头影响
   */
  private api?: EfRcpClientApi;

  /**
   * 私有化构造,请使用 EfAi.create
   * @param options 配置
   * @param configured 是否已配置
   */
  private constructor(options: EfAiOptions, configured: boolean) {
    this.options = options;
    this.configured = configured;
  }

  /**
   * 创建大模型客户端,同时记为默认客户端(其他地方用 EfAi.get() 获取)
   * @param options 配置,一般只需要 apiKey,其他默认 DeepSeek 地址和 deepseek-chat 模型
   * @returns 客户端
   */
  static create(options: EfAiOptions = {}): EfAi {
    //1.创建
    const ai = new EfAi(options, true);
    //2.记为默认
    EfAi.defaultAi = ai;
    return ai;
  }

  /**
   * 获取最后一次 EfAi.create 创建的客户端
   * @returns 客户端;还没创建时返回一个未配置的客户端,调用对话会返回"请先调用 EfAi.create"的错误
   */
  static get(): EfAi {
    if (EfAi.defaultAi) {
      return EfAi.defaultAi;
    }
    return new EfAi({}, false);
  }

  /**
   * 快速定义一个工具(函数),用于函数调用
   * @param name 函数名,只能包含字母、数字、下划线
   * @param description 函数说明,模型根据它判断什么时候调用
   * @param parameters 参数定义(JSON Schema),如 { 'type': 'object', 'properties': { 'city': { 'type': 'string' } } }
   * @returns 工具
   */
  static tool(name: string, description: string, parameters?: Record<string, Object>): EfAiTool {
    const params: Record<string, Object> = parameters ?? { 'type': 'object', 'properties': {} as Record<string, Object> };
    return { type: 'function', function: { name: name, description: description, parameters: params } };
  }

  /**
   * 当前使用的模型
   * @returns 模型名称
   */
  getModel(): string {
    return this.options.model ? this.options.model : EfAi.DEFAULT_MODEL;
  }

  /**
   * 一次性对话,等模型全部生成完再返回
   * @param messages 一句话,或完整的消息数组(可带 system、历史消息)
   * @param options 本次对话的参数,不传使用 create 时的配置
   * @returns 对话结果,成功放 data(data.content 为回答),失败放 error,不会抛异常
   */
  chat(messages: string | EfAiMessage[], options?: EfAiChatOptions): Promise<EfAiResponse> {
    return new Promise<EfAiResponse>((resolve: (res: EfAiResponse) => void) => {
      //1.检查配置和参数
      const list = EfAi.toMessages(messages);
      const checkErr = this.check(list);
      if (checkErr) {
        resolve({ error: checkErr });
        return;
      }
      //2.发送请求,收集完整响应
      const start = Date.now();
      let text = '';
      let error: EfRcpError | undefined;
      this.getApi().stream(this.buildParams(this.buildBody(list, options, false)), {
        onText: (t: string) => {
          text += t;
        },
        onError: (e: EfRcpError) => {
          error = e;
        },
        onClose: () => {
          //3.解析结果
          let res: EfAiResponse;
          if (error) {
            res = { error: EfAiErrors.convert(error, text) };
          } else {
            res = EfAi.parseReply(text);
          }
          this.log('chat', start, res);
          resolve(res);
        }
      });
    });
  }

  /**
   * 流式对话,边生成边回调(打字机效果)
   * @param messages 一句话,或完整的消息数组(可带 system、历史消息)
   * @param event 回调:onDelta 回答内容、onReasoning 思考内容、onDone 结束、onError 出错,都是可选的
   * @param options 本次对话的参数,不传使用 create 时的配置
   * @returns 任务:task.cancel() 停止生成,await task.wait() 等待完整结果
   */
  chatStream(messages: string | EfAiMessage[], event: EfAiStreamEvent = {},
    options?: EfAiChatOptions): EfAiTask {
    //1.创建任务
    let resolveFn: (res: EfAiResponse) => void = () => {
    };
    const task = new EfAiTask(new Promise<EfAiResponse>((resolve: (res: EfAiResponse) => void) => {
      resolveFn = resolve;
    }));
    //2.检查配置和参数
    const list = EfAi.toMessages(messages);
    const checkErr = this.check(list);
    if (checkErr) {
      Promise.resolve().then((): void => {
        EfAi.safeCall(() => event.onError?.(checkErr));
        resolveFn({ error: checkErr });
      });
      return task;
    }
    //3.发起SSE请求
    const start = Date.now();
    const collector = new EfAiCollector(event);
    let error: EfRcpError | undefined;
    let canceled = false;
    let cancelFn: () => void = () => {
    };
    const finish = (): void => {
      let res: EfAiResponse;
      if (error) {
        //出错
        const err = error;
        EfAi.safeCall(() => event.onError?.(err));
        res = { error: err };
      } else if (canceled) {
        //被取消,返回已收到的内容
        collector.reply.finishReason = 'cancel';
        EfAi.safeCall(() => event.onDone?.(collector.reply));
        res = { data: collector.reply };
      } else if (!collector.reply.finishReason) {
        //没有收到结束标记,说明连接中途断开
        const err = EfAiErrors.of(1007900018, '连接中途断开,回答可能不完整,请重试');
        EfAi.safeCall(() => event.onError?.(err));
        res = { error: err };
      } else {
        //正常结束
        EfAi.safeCall(() => event.onDone?.(collector.reply));
        res = { data: collector.reply };
      }
      this.log('chatStream', start, res);
      resolveFn(res);
    };
    cancelFn = this.getApi().sse(this.buildParams(this.buildBody(list, options, true)), {
      onMessage: (msg: EfSseMessage) => {
        const err = collector.accept(msg);
        //流里返回了错误,停止接收
        if (err && !error) {
          error = err;
          cancelFn();
        }
      },
      onError: (e: EfRcpError) => {
        if (!error) {
          error = EfAiErrors.convert(e);
        }
      },
      onClose: () => finish()
    });
    //4.设置取消
    task.setCancel(() => {
      canceled = true;
      cancelFn();
    });
    return task;
  }

  /**
   * 创建多轮会话,自动保存历史消息
   * @param options 会话配置:system 系统设定、maxRounds 最多保留几轮历史(默认10)
   * @returns 会话
   */
  session(options: EfAiSessionOptions = {}): EfAiSession {
    return new EfAiSession(this, options);
  }

  /**
   * 获取(必要时创建)请求对象
   * @returns 请求对象
   */
  private getApi(): EfRcpClientApi {
    if (!this.api) {
      this.api = new EfRcpClientApi(EfRcp.newInstance().create());
    }
    return this.api;
  }

  /**
   * 检查配置和消息
   * @param messages 消息
   * @returns 有问题返回错误,没问题返回 undefined
   */
  private check(messages: EfAiMessage[]): EfRcpError | undefined {
    //1.没有调用create
    if (!this.configured) {
      return EfAiErrors.of(-1, '请先调用 EfAi.create({ apiKey: \'你的Key\' }) 创建客户端');
    }
    //2.使用默认的DeepSeek地址却没有Key
    if (!this.options.apiKey && !this.options.baseURL) {
      return EfAiErrors.of(401,
        '请在 EfAi.create 中传入 apiKey,DeepSeek 的 Key 在 https://platform.deepseek.com/api_keys 创建');
    }
    //3.消息为空
    if (messages.length === 0) {
      return EfAiErrors.of(-1, '消息不能为空,请传入要问的内容');
    }
    return undefined;
  }

  /**
   * 统一转换为消息数组
   * @param messages 一句话或消息数组
   * @returns 消息数组
   */
  private static toMessages(messages: string | EfAiMessage[]): EfAiMessage[] {
    if (typeof messages === 'string') {
      const text = messages as string;
      return text.trim() ? [{ role: 'user', content: text }] : [];
    }
    return (messages as EfAiMessage[]) ?? [];
  }

  /**
   * 组装请求体
   * @param messages 消息
   * @param options 本次参数
   * @param stream 是否流式
   * @returns 请求体
   */
  private buildBody(messages: EfAiMessage[], options: EfAiChatOptions | undefined,
    stream: boolean): Record<string, Object> {
    //1.必填参数
    const body: Record<string, Object> = {
      'model': options?.model ?? this.getModel(),
      'messages': messages.map((m: EfAiMessage) => EfAi.toRawMessage(m)),
      'stream': stream
    };
    //2.可选参数,本次参数优先
    const temperature = options?.temperature ?? this.options.temperature;
    if (temperature !== undefined) {
      body['temperature'] = temperature;
    }
    const maxTokens = options?.maxTokens ?? this.options.maxTokens;
    if (maxTokens !== undefined) {
      body['max_tokens'] = maxTokens;
    }
    if (options?.topP !== undefined) {
      body['top_p'] = options.topP;
    }
    if (options?.stop && options.stop.length > 0) {
      body['stop'] = options.stop;
    }
    if (options?.tools && options.tools.length > 0) {
      body['tools'] = options.tools;
      if (options.toolChoice) {
        body['tool_choice'] = options.toolChoice;
      }
    }
    if (options?.jsonMode) {
      const format: Record<string, Object> = { 'type': 'json_object' };
      body['response_format'] = format;
    }
    //3.流式时请求返回用量
    if (stream && options?.streamUsage !== false) {
      const streamOptions: Record<string, Object> = { 'include_usage': true };
      body['stream_options'] = streamOptions;
    }
    //4.平台特有参数
    if (options?.extraBody) {
      Object.entries(options.extraBody).forEach((row: [string, Object]) => {
        body[row[0]] = row[1];
      });
    }
    return body;
  }

  /**
   * 转换为协议中的消息格式
   * @param m 消息
   * @returns 协议消息
   */
  private static toRawMessage(m: EfAiMessage): Record<string, Object | null> {
    const raw: Record<string, Object | null> = { 'role': m.role, 'content': m.content ?? '' };
    if (m.tool_calls && m.tool_calls.length > 0) {
      raw['tool_calls'] = m.tool_calls;
      if (!m.content) {
        raw['content'] = null;
      }
    }
    if (m.tool_call_id) {
      raw['tool_call_id'] = m.tool_call_id;
    }
    if (m.name) {
      raw['name'] = m.name;
    }
    return raw;
  }

  /**
   * 组装 ef_rcp 的请求参数
   * @param body 请求体
   * @returns 请求参数
   */
  private buildParams(body: Record<string, Object>): efRcpConfig.streamParams {
    //1.地址
    let baseURL = this.options.baseURL ? this.options.baseURL : EfAi.DEFAULT_BASE_URL;
    while (baseURL.endsWith('/')) {
      baseURL = baseURL.substring(0, baseURL.length - 1);
    }
    let path = this.options.path ? this.options.path : '/chat/completions';
    if (!path.startsWith('/')) {
      path = '/' + path;
    }
    //2.请求头,Key 放在 Authorization
    const headers: Record<string, string> = { 'content-type': 'application/json' };
    if (this.options.apiKey) {
      headers['authorization'] = 'Bearer ' + this.options.apiKey;
    }
    if (this.options.headers) {
      Object.entries(this.options.headers).forEach((row: [string, string]) => {
        headers[row[0]] = row[1];
      });
    }
    //3.超时
    const timeout = new efRcpConfig.timeout();
    timeout.connectMs = this.options.connectTimeout ?? 10000;
    timeout.transferMs = this.options.timeout ?? 300000;
    //4.组装,不携带全局 token,不显示 Loading
    const params = new efRcpConfig.streamParams();
    params.url = baseURL + path;
    params.method = 'POST';
    params.query = body;
    params.headers = headers;
    params.timeout = timeout;
    params.idleTimeout = this.options.idleTimeout ?? 60000;
    params.withToken = false;
    params.loading = false;
    return params;
  }

  /**
   * 解析一次性对话的响应
   * @param text 响应内容
   * @returns 对话结果
   */
  private static parseReply(text: string): EfAiResponse {
    //1.解析JSON
    let raw: RawCompletion;
    try {
      raw = JSON.parse(text) as RawCompletion;
    } catch (e) {
      return {
        error: EfAiErrors.of(-1, '返回内容不是 JSON,请检查 baseURL 和 path 是否正确:' + text.substring(0, 200))
      };
    }
    //2.返回了错误
    if (!raw || raw.error) {
      return { error: EfAiErrors.fromBody(raw?.error ?? '返回内容为空') };
    }
    //3.组装回答
    const reply = new EfAiReply();
    reply.id = raw.id ?? '';
    reply.model = raw.model ?? '';
    const choice = raw.choices && raw.choices.length > 0 ? raw.choices[0] : undefined;
    if (choice && choice.message) {
      const msg: RawMessage = choice.message;
      reply.content = msg.content ?? '';
      reply.reasoning = msg.reasoning_content ?? msg.reasoning ?? '';
      if (msg.tool_calls) {
        msg.tool_calls.forEach((call: RawToolCall) => {
          reply.toolCalls.push({
            id: call.id ?? '',
            type: call.type ?? 'function',
            function: { name: call.function?.name ?? '', arguments: call.function?.arguments ?? '' }
          });
        });
      }
    }
    reply.finishReason = choice?.finish_reason ?? '';
    if (raw.usage) {
      reply.usage = EfAi.toUsage(raw.usage);
    }
    return { data: reply };
  }

  /**
   * 转换用量
   * @param raw 协议中的用量
   * @returns 用量
   */
  static toUsage(raw: RawUsage): EfAiUsage {
    const usage = new EfAiUsage();
    usage.promptTokens = raw.prompt_tokens ?? 0;
    usage.completionTokens = raw.completion_tokens ?? 0;
    usage.totalTokens = raw.total_tokens ?? (usage.promptTokens + usage.completionTokens);
    usage.reasoningTokens = raw.completion_tokens_details?.reasoning_tokens ?? 0;
    usage.cacheHitTokens = raw.prompt_cache_hit_tokens ?? 0;
    return usage;
  }

  /**
   * 执行用户回调,回调里的异常不影响后续处理
   * @param fn 回调
   */
  static safeCall(fn: () => void): void {
    try {
      fn();
    } catch (e) {
      console.error('efAi回调执行异常:' + (e as Error).message);
    }
  }

  /**
   * 打印调试日志(不打印Key)
   * @param tag 方法名
   * @param start 开始时间
   * @param res 结果
   */
  private log(tag: string, start: number, res: EfAiResponse): void {
    if (!this.options.debug) {
      return;
    }
    const cost = `${tag} model=${this.getModel()} 耗时${Date.now() - start}ms`;
    if (res.error) {
      Logger.error('[efAi]', cost, `错误:${res.error.code} ${res.error.message}`);
    } else {
      Logger.debug('[efAi]', cost, `结束原因:${res.data?.finishReason}`,
        `用量:${JSON.stringify(res.data?.usage)}`, `内容长度:${res.data?.content.length}`);
    }
  }
}

/**
 * 流式响应收集器,把一段段 delta 拼成完整回答
 */
class EfAiCollector {
  /**
   * 完整回答
   */
  reply: EfAiReply = new EfAiReply();
  /**
   * 回调
   */
  private event: EfAiStreamEvent;
  /**
   * 按 index 收集的函数调用
   */
  private calls: Map<number, EfAiToolCall> = new Map();

  /**
   * @param event 回调
   */
  constructor(event: EfAiStreamEvent) {
    this.event = event;
  }

  /**
   * 处理一条 SSE 消息
   * @param msg 消息
   * @returns 流里返回错误时返回错误,否则 undefined
   */
  accept(msg: EfSseMessage): EfRcpError | undefined {
    //1.解析JSON,不是JSON的忽略
    const raw = msg.json<RawCompletion>();
    if (!raw) {
      return undefined;
    }
    //2.流里返回了错误
    if (raw.error) {
      return EfAiErrors.fromBody(raw.error);
    }
    //3.基础信息和用量
    if (raw.id) {
      this.reply.id = raw.id;
    }
    if (raw.model) {
      this.reply.model = raw.model;
    }
    if (raw.usage) {
      this.reply.usage = EfAi.toUsage(raw.usage);
    }
    //4.增量内容
    if (raw.choices) {
      raw.choices.forEach((choice) => {
        const delta = choice.delta ?? choice.message;
        if (delta) {
          //思考内容
          const reasoning = delta.reasoning_content ?? delta.reasoning;
          if (reasoning) {
            this.reply.reasoning += reasoning;
            const full = this.reply.reasoning;
            EfAi.safeCall(() => this.event.onReasoning?.(reasoning, full));
          }
          //回答内容
          const content = delta.content;
          if (content) {
            this.reply.content += content;
            const full = this.reply.content;
            EfAi.safeCall(() => this.event.onDelta?.(content, full));
          }
          //函数调用
          if (delta.tool_calls) {
            delta.tool_calls.forEach((call: RawToolCall, i: number) => this.mergeToolCall(call, i));
          }
        }
        if (choice.finish_reason) {
          this.reply.finishReason = choice.finish_reason;
        }
      });
    }
    return undefined;
  }

  /**
   * 合并一段函数调用(name、arguments 会分多次返回)
   * @param call 函数调用片段
   * @param position 在数组中的位置(没有 index 时使用)
   */
  private mergeToolCall(call: RawToolCall, position: number): void {
    const index = call.index ?? position;
    let target = this.calls.get(index);
    if (!target) {
      target = { id: '', type: 'function', function: { name: '', arguments: '' } };
      this.calls.set(index, target);
      this.reply.toolCalls.push(target);
    }
    if (call.id) {
      target.id = call.id;
    }
    if (call.type) {
      target.type = call.type;
    }
    if (call.function?.name) {
      target.function.name += call.function.name;
    }
    if (call.function?.arguments) {
      target.function.arguments += call.function.arguments;
    }
  }
}
