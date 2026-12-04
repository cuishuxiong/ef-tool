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

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAiOptions 创建大模型客户端的配置,只有 apiKey 常用,其他都有默认值
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ai
 */
export interface EfAiOptions {
  /**
   * 大模型平台的 Key,会以 Authorization: Bearer xxx 发送;本地 Ollama 等不需要 Key 的服务可以不传
   * 注意:Key 放在 App 里有泄露风险,正式产品建议走自己的后端转发
   */
  apiKey?: string;
  /**
   * 接口地址,默认 https://api.deepseek.com
   * 其他兼容 OpenAI 协议的平台:通义 https://dashscope.aliyuncs.com/compatible-mode/v1、
   * Kimi https://api.moonshot.cn/v1、智谱 https://open.bigmodel.cn/api/paas/v4、Ollama http://电脑IP:11434/v1
   */
  baseURL?: string;
  /**
   * 模型名称,默认 deepseek-chat(DeepSeek 的思考模型为 deepseek-reasoner)
   */
  model?: string;
  /**
   * 对话接口路径,默认 /chat/completions
   */
  path?: string;
  /**
   * 默认的温度(0~2),越大回答越随机,不传使用平台默认值
   */
  temperature?: number;
  /**
   * 默认的最大输出 token 数,不传使用平台默认值
   */
  maxTokens?: number;
  /**
   * 额外的请求头
   */
  headers?: Record<string, string>;
  /**
   * 连接超时(毫秒),默认 10000
   */
  connectTimeout?: number;
  /**
   * 单次对话的最长时间(毫秒),默认 300000(5分钟),思考模型回答较慢可以调大
   */
  timeout?: number;
  /**
   * 流式对话的空闲超时(毫秒),超过这么久没收到任何数据判定为超时,默认 60000
   */
  idleTimeout?: number;
  /**
   * 是否打印调试日志(不会打印 Key),默认 false
   */
  debug?: boolean;
}

/**
 * 函数调用里模型要调用的函数
 */
export interface EfAiFunctionCall {
  /**
   * 函数名
   */
  name: string;
  /**
   * 参数,JSON 字符串,用 JSON.parse 解析
   */
  arguments: string;
}

/**
 * 模型返回的一次函数调用(tool_calls 中的一项)
 */
export interface EfAiToolCall {
  /**
   * 调用ID,回传函数结果时要用到
   */
  id: string;
  /**
   * 类型,固定为 function
   */
  type: string;
  /**
   * 要调用的函数
   */
  function: EfAiFunctionCall;
}

/**
 * 一条对话消息,字段名和 OpenAI 协议一致
 */
export interface EfAiMessage {
  /**
   * 角色:system 系统设定、user 用户、assistant 模型、tool 函数结果
   */
  role: 'system' | 'user' | 'assistant' | 'tool';
  /**
   * 消息内容
   */
  content: string;
  /**
   * 模型要求调用的函数(role 为 assistant 时)
   */
  tool_calls?: EfAiToolCall[];
  /**
   * 对应的调用ID(role 为 tool 时必填)
   */
  tool_call_id?: string;
  /**
   * 名称(可选)
   */
  name?: string;
}

/**
 * 函数定义
 */
export interface EfAiFunction {
  /**
   * 函数名,只能包含字母、数字、下划线
   */
  name: string;
  /**
   * 函数说明,模型根据它判断什么时候调用
   */
  description?: string;
  /**
   * 参数定义(JSON Schema)
   */
  parameters?: Record<string, Object>;
}

/**
 * 提供给模型的工具(函数),建议用 EfAi.tool() 创建
 */
export interface EfAiTool {
  /**
   * 类型,固定为 function
   */
  type: string;
  /**
   * 函数定义
   */
  function: EfAiFunction;
}

/**
 * 单次对话的参数,不传使用 EfAi.create 时的配置
 */
export interface EfAiChatOptions {
  /**
   * 本次使用的模型
   */
  model?: string;
  /**
   * 温度(0~2)
   */
  temperature?: number;
  /**
   * top_p
   */
  topP?: number;
  /**
   * 最大输出 token 数
   */
  maxTokens?: number;
  /**
   * 停止词
   */
  stop?: string[];
  /**
   * 提供给模型的工具(函数),模型决定调用时在结果的 toolCalls 中返回,本库不会自动执行
   */
  tools?: EfAiTool[];
  /**
   * 工具选择:auto(默认)/none/required
   */
  toolChoice?: string;
  /**
   * 设为 true 要求模型只输出 JSON(response_format: json_object),提示词里也要写明输出 JSON
   */
  jsonMode?: boolean;
  /**
   * 流式时是否请求返回用量(stream_options.include_usage),默认 true;个别不支持的平台报 400 时传 false
   */
  streamUsage?: boolean;
  /**
   * 其他平台特有的参数,原样合并到请求体,如 { 'enable_search': true }
   */
  extraBody?: Record<string, Object>;
}

/**
 * token 用量
 */
export class EfAiUsage {
  /**
   * 输入 token 数
   */
  promptTokens: number = 0;
  /**
   * 输出 token 数(包含思考内容)
   */
  completionTokens: number = 0;
  /**
   * 总 token 数
   */
  totalTokens: number = 0;
  /**
   * 其中思考内容的 token 数(平台返回时才有)
   */
  reasoningTokens: number = 0;
  /**
   * 命中缓存的输入 token 数(DeepSeek 返回,其他平台可能为 0)
   */
  cacheHitTokens: number = 0;
}

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAiReply 模型的一次回答
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ai
 */
export class EfAiReply {
  /**
   * 回答内容
   */
  content: string = '';
  /**
   * 思考内容(reasoning_content,思考模型才有)
   */
  reasoning: string = '';
  /**
   * 模型要求调用的函数,没有则为空数组;本库不会自动执行,执行后用 session.addToolResult 回传结果
   */
  toolCalls: EfAiToolCall[] = [];
  /**
   * 结束原因:stop 正常结束、length 达到长度上限、tool_calls 需要调用函数、cancel 被取消
   */
  finishReason: string = '';
  /**
   * token 用量,平台没有返回时为 undefined
   */
  usage?: EfAiUsage;
  /**
   * 实际使用的模型
   */
  model: string = '';
  /**
   * 本次回答的ID
   */
  id: string = '';
}

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfAiResponse 对话结果,和 EfRcpResponse 一样:成功放 data,失败放 error,不会抛异常
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ai
 */
export interface EfAiResponse {
  /**
   * 成功时的回答
   */
  data?: EfAiReply;
  /**
   * 失败时的错误:code 为 HTTP 状态码或系统错误码,message 为中文说明和修改建议
   */
  error?: EfRcpError;
}

/**
 * 流式对话的回调,都是可选的
 */
export interface EfAiStreamEvent {
  /**
   * 收到一段回答内容
   * @param text 本次新增的文字
   * @param full 到目前为止的完整内容
   */
  onDelta?: (text: string, full: string) => void;
  /**
   * 收到一段思考内容(思考模型才有)
   * @param text 本次新增的思考内容
   * @param full 到目前为止的完整思考内容
   */
  onReasoning?: (text: string, full: string) => void;
  /**
   * 结束(正常结束或被取消,取消时 reply.finishReason 为 cancel)
   * @param reply 完整回答,包含 usage、toolCalls
   */
  onDone?: (reply: EfAiReply) => void;
  /**
   * 出错
   * @param err 错误,message 为中文说明和修改建议
   */
  onError?: (err: EfRcpError) => void;
}

/**
 * 多轮会话的配置
 */
export interface EfAiSessionOptions {
  /**
   * 系统设定,如 '你是一个翻译助手'
   */
  system?: string;
  /**
   * 最多带上最近几轮历史(一问一答为一轮),默认 10,太多会消耗大量 token
   */
  maxRounds?: number;
  /**
   * 这个会话每次对话的默认参数
   */
  options?: EfAiChatOptions;
}

/**
 * 以下为协议原始结构,内部解析使用
 */
export interface RawFunction {
  name?: string;
  arguments?: string;
}

export interface RawToolCall {
  index?: number;
  id?: string;
  type?: string;
  function?: RawFunction;
}

export interface RawMessage {
  role?: string;
  content?: string | null;
  reasoning_content?: string | null;
  reasoning?: string | null;
  tool_calls?: RawToolCall[] | null;
}

export interface RawChoice {
  index?: number;
  message?: RawMessage;
  delta?: RawMessage;
  finish_reason?: string | null;
}

export interface RawUsageDetail {
  reasoning_tokens?: number;
}

export interface RawUsage {
  prompt_tokens?: number;
  completion_tokens?: number;
  total_tokens?: number;
  prompt_cache_hit_tokens?: number;
  completion_tokens_details?: RawUsageDetail | null;
}

export interface RawError {
  message?: string;
  code?: string | number;
  type?: string;
}

export interface RawCompletion {
  id?: string;
  model?: string;
  choices?: RawChoice[];
  usage?: RawUsage | null;
  error?: RawError | string;
}
