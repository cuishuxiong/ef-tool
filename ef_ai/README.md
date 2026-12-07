# <center>ef_ai</center>

# <center>V1.0.1(API18)</center>

--------------------------------------------------------------------------------

## 📚简介

`ef_ai`是`eftool`的大模型对话包,兼容OpenAI Chat Completions协议,DeepSeek、通义千问、Kimi、智谱、Ollama等都可以直接使用。

* 一行代码完成对话:`await EfAi.create({ apiKey }).chat('你好')`,默认DeepSeek地址和模型
* 流式对话(打字机效果),可随时停止;思考模型的思考内容单独回调;返回token用量
* 多轮会话自动保存历史,可限制保留轮数
* 函数调用(tools):把模型返回的tool_calls交给你,不自动执行
* 流式文本组件`EfStreamText`:内容追加时自动滚到底部,生成中显示闪烁光标
* 出错不抛异常,结果放data、错误放error,错误信息为中文并告诉你该怎么改

> 你可以引入使用，也可以**拷贝**和修改使用，如需分享扩展
> ### **希望可以注明原出处即可**
> 也希望能把bug及时反馈回来。

> 我努力健全**中文**注释，为源码学习者提供良好地学习环境，争取做到人人都能看得懂。

## 🛠️包含组件

| 模块             | 介绍                                          |
|----------------|---------------------------------------------|
| EfAi           | 大模型客户端,提供chat一次性对话、chatStream流式对话、session多轮会话 |
| EfAiSession    | 多轮会话,自动保存历史,只带最近maxRounds轮                   |
| EfAiTask       | 一次流式对话任务,可cancel停止,可await wait()等待结果          |
| EfAiResponse   | 对话结果,成功放data(EfAiReply),失败放error(EfRcpError)  |
| EfAiReply      | 模型的回答:content、reasoning、toolCalls、usage等     |
| EfStreamText   | 流式文本组件,自动滚动到底部,生成中显示光标                       |

## 📦安装

### 🍊ohpm

* 执行安装命令

```
ohpm install @yunkss/ef_ai
```

* 特殊说明

> ef_ai依赖ef_rcp(2.1.0)和ef_core,会自动下载,无需自行引入;最低兼容API18
> 需要网络权限ohos.permission.INTERNET(在module.json5的requestPermissions中声明)
> **安全提醒**:Key放在App里有被反编译泄露的风险,示例和个人项目可以直接用,正式产品建议走自己的后端转发,App只请求自己的服务(把baseURL换成自己的地址即可)

## 📦使用

### 1.在项目中引入插件

```
import { EfAi, EfStreamText } from '@yunkss/ef_ai'
```

### 2.最简单的用法

```
import { EfAi } from '@yunkss/ef_ai';

//创建一次即可(建议在EntryAbility中),其他地方用 EfAi.get() 拿到
const ai = EfAi.create({ apiKey: '你的DeepSeek Key' });
const res = await ai.chat('用一句话介绍鸿蒙');
if (res.error) {
  console.error(res.error.message); //如:apiKey 无效或已过期,请检查 EfAi.create 中的 apiKey
} else {
  console.info(res.data?.content);
}
```

### 3.流式对话页面(复制即可运行)

```
import { EfAi, EfAiTask, EfStreamText } from '@yunkss/ef_ai';
import { EfRcpError } from '@yunkss/ef_rcp';

@Entry
@Component
struct AiChatPage {
  @State question: string = '用三句话介绍一下鸿蒙';
  @State answer: string = '';
  @State thinking: string = '';
  @State generating: boolean = false;
  private task?: EfAiTask;
  private ai: EfAi = EfAi.create({ apiKey: '你的DeepSeek Key' });

  build() {
    Column({ space: 12 }) {
      TextInput({ text: this.question }).onChange((v: string) => this.question = v)
      Button(this.generating ? '停止生成' : '发送').onClick(() => {
        if (this.generating) {
          this.task?.cancel();
          return;
        }
        this.answer = '';
        this.thinking = '';
        this.generating = true;
        this.task = this.ai.chatStream(this.question, {
          onReasoning: (text: string, full: string) => this.thinking = full,
          onDelta: (text: string, full: string) => this.answer = full,
          onDone: () => this.generating = false,
          onError: (err: EfRcpError) => {
            this.generating = false;
            this.answer = err.message;
          }
        });
      })
      EfStreamText({ text: this.answer, reasoning: this.thinking, generating: this.generating })
        .layoutWeight(1)
    }
    .padding(16)
    .height('100%')
  }
}
```

### 4.多轮会话

```
import { EfAi } from '@yunkss/ef_ai';

const session = EfAi.get().session({ system: '你是一个翻译助手,只输出译文', maxRounds: 10 });
await session.send('苹果');            //Apple
const res = await session.send('复数呢'); //会自动带上前面的对话:Apples
//流式也一样,问答自动加入历史
const task = session.sendStream('香蕉', { onDelta: (t: string, full: string) => console.info(full) });
session.clear(); //开始新话题
```

### 5.函数调用(只返回不执行)

```
import { EfAi } from '@yunkss/ef_ai';

const weather = EfAi.tool('get_weather', '查询某个城市的天气', {
  'type': 'object',
  'properties': { 'city': { 'type': 'string', 'description': '城市名' } as Record<string, Object> } as Record<string, Object>,
  'required': ['city']
});
const session = EfAi.get().session({ options: { tools: [weather] } });
const res = await session.send('北京今天天气怎么样');
const call = res.data?.toolCalls[0];
if (call) {
  const args = JSON.parse(call.function.arguments) as Record<string, string>; //{ city: '北京' }
  //自己执行函数,把结果回传
  session.addToolResult(call.id, JSON.stringify({ 'temp': 20, 'weather': '晴' } as Record<string, Object>));
  const answer = await session.send(); //模型根据函数结果回答
  console.info(answer.data?.content);
}
```

### 6.切换其他平台

```
import { EfAi } from '@yunkss/ef_ai';

//DeepSeek 思考模型(思考内容在 reasoning / onReasoning 中)
EfAi.create({ apiKey: 'sk-xxx', model: 'deepseek-reasoner' });
//通义千问
EfAi.create({ apiKey: 'sk-xxx', baseURL: 'https://dashscope.aliyuncs.com/compatible-mode/v1', model: 'qwen-plus' });
//Kimi
EfAi.create({ apiKey: 'sk-xxx', baseURL: 'https://api.moonshot.cn/v1', model: 'moonshot-v1-8k' });
//智谱
EfAi.create({ apiKey: 'xxx', baseURL: 'https://open.bigmodel.cn/api/paas/v4', model: 'glm-4-flash' });
//本地 Ollama(不需要Key,设备和电脑在同一局域网)
EfAi.create({ baseURL: 'http://192.168.1.10:11434/v1', model: 'qwen2.5' });
//自己的后端转发(推荐正式产品使用,Key 只放在服务端)
EfAi.create({ baseURL: 'https://你的服务器/ai', headers: { 'token': '用户登录token' } });
```

### 7.API详解

##### 1.EfAi

* create 创建客户端,同时记为默认客户端

```
    static create(options: EfAiOptions = {}): EfAi
```

* EfAiOptions 配置,只有apiKey常用,其他都有默认值

```
    apiKey?: string;          //平台Key,以 Authorization: Bearer xxx 发送;Ollama等不需要Key的可以不传
    baseURL?: string;         //接口地址,默认 https://api.deepseek.com
    model?: string;           //模型,默认 deepseek-chat
    path?: string;            //对话接口路径,默认 /chat/completions
    temperature?: number;     //默认温度
    maxTokens?: number;       //默认最大输出token数
    headers?: Record<string, string>; //额外请求头
    connectTimeout?: number;  //连接超时,默认 10000
    timeout?: number;         //单次对话最长时间,默认 300000(5分钟)
    idleTimeout?: number;     //流式空闲超时,默认 60000
    debug?: boolean;          //打印调试日志(不打印Key),默认 false
```

* get 获取最后一次create创建的客户端;还没创建时调用对话会返回"请先调用 EfAi.create"的错误

```
    static get(): EfAi
```

* tool 快速定义一个工具(函数)

```
    static tool(name: string, description: string, parameters?: Record<string, Object>): EfAiTool
```

* chat 一次性对话,等全部生成完再返回

```
    chat(messages: string | EfAiMessage[], options?: EfAiChatOptions): Promise<EfAiResponse>
    //messages 一句话,或完整消息数组(可带system、历史消息),如 [{ role: 'system', content: '你是助手' }, { role: 'user', content: '你好' }]
    //options 本次参数,不传使用create时的配置
```

* chatStream 流式对话

```
    chatStream(messages: string | EfAiMessage[], event?: EfAiStreamEvent, options?: EfAiChatOptions): EfAiTask
    //event.onDelta(text, full)      收到一段回答,text为新增文字,full为目前完整内容
    //event.onReasoning(text, full)  收到一段思考内容(思考模型才有)
    //event.onDone(reply)            结束,取消时 reply.finishReason 为 cancel,已收到的内容也在 reply 中
    //event.onError(err)             出错,err.message 为中文说明;连接中途断开也会回调
    //返回 EfAiTask:task.cancel() 停止生成,await task.wait() 等待完整结果,task.isRunning() 是否生成中
```

* session 创建多轮会话

```
    session(options?: EfAiSessionOptions): EfAiSession
    //options.system 系统设定;options.maxRounds 最多带最近几轮历史(一问一答为一轮,默认10);options.options 会话默认参数
```

* EfAiChatOptions 单次对话参数

```
    model?: string;          //本次模型
    temperature?: number;    //温度
    topP?: number;
    maxTokens?: number;
    stop?: string[];         //停止词
    tools?: EfAiTool[];      //工具(函数),模型决定调用时在 toolCalls 返回,不会自动执行
    toolChoice?: string;     //auto/none/required
    jsonMode?: boolean;      //只输出JSON(提示词中也要写明输出JSON)
    streamUsage?: boolean;   //流式时请求返回用量,默认true;个别平台报400时传false
    extraBody?: Record<string, Object>; //平台特有参数,原样合并到请求体
```

##### 2.EfAiSession

* send 发送一条消息,问答自动加入历史(失败时本条不加入)

```
    async send(text?: string, options?: EfAiChatOptions): Promise<EfAiResponse>
    //text 不传时直接用当前历史继续(用于回传函数结果后)
```

* sendStream 流式发送,问答自动加入历史(取消时已生成的部分也会保留)

```
    sendStream(text: string | undefined, event?: EfAiStreamEvent, options?: EfAiChatOptions): EfAiTask
```

* addToolResult 回传函数执行结果,之后调用 send() 继续

```
    addToolResult(toolCallId: string, content: string): void
```

* getMessages 获取完整消息(含system) / setMessages 恢复历史 / clear 清空 / setSystem 修改系统设定 / isBusy 是否等待回答中

> 上一条还没回复完又发送时,会返回"上一条消息还没回复完"的错误

##### 3.EfAiResponse / EfAiReply

```
    //EfAiResponse
    data?: EfAiReply;     //成功时的回答
    error?: EfRcpError;   //失败时的错误,code为HTTP状态码或系统错误码,message为中文说明和修改建议

    //EfAiReply
    content: string;            //回答内容
    reasoning: string;          //思考内容
    toolCalls: EfAiToolCall[];  //模型要求调用的函数,[{ id, type, function: { name, arguments } }]
    finishReason: string;       //stop 正常结束、length 长度上限、tool_calls 需要调用函数、cancel 被取消
    usage?: EfAiUsage;          //用量:promptTokens、completionTokens、totalTokens、reasoningTokens、cacheHitTokens
    model: string;
    id: string;
```

* 常见错误提示

| code | 提示 |
|------|------|
| 401 | apiKey 无效或已过期,请检查 EfAi.create 中的 apiKey |
| 402 | 账户余额不足,请到大模型平台充值 |
| 404 | 接口地址或模型不存在,请检查 baseURL、path、model 是否正确 |
| 429 | 请求太频繁或额度已用完,请稍后再试 |
| 500/502/503 | 大模型服务暂时不可用,请稍后再试 |
| 1007900028 | 请求超时,请检查网络;思考模型回答较慢,可在 EfAi.create 中调大 timeout |
| 1007900018 | 连接中途断开,回答可能不完整,请重试 |

##### 4.EfStreamText 流式文本组件

```
    EfStreamText({ text: this.answer, generating: this.generating })
    //text 回答内容
    //reasoning 思考内容,有内容时以灰色小字显示在回答上方
    //generating 是否生成中,生成中在末尾显示闪烁光标
    //fontSize 字体大小,默认16;fontColor 字体颜色;reasoningColor 思考内容颜色
    //cursor 光标字符,默认▍;cursorColor 光标颜色
    //placeholder 生成中且还没有内容时的提示,默认"思考中..."
    //autoScroll 是否自动滚到底部,默认true;用户手动往上翻时不会被拉回,翻回底部后恢复
    //contentPadding 内边距,默认12
    //scrollable 是否自带滚动,默认true(填满父容器);放进聊天气泡/列表时传false,高度跟随内容,由外层列表滚动
```

聊天气泡用法(完整聊天页面见示例工程 entry/src/main/ets/pages/AiPage.ets):

```
    List() {
      ForEach(this.items, (item: ChatItem) => {
        ListItem() {
          EfStreamText({ text: item.text, reasoning: item.reasoning, generating: item.generating, scrollable: false })
        }
      }, (item: ChatItem) => item.id.toString())
    }
```

> 组件不做Markdown渲染,需要Markdown时推荐搭配中心仓的[lv-markdown-in](https://ohpm.openharmony.cn/#/cn/detail/@luvi%2Flv-markdown-in)使用,把answer传给它即可

## [eftool](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Feftool)工具类ohpm地址

## star `ef_ai` 希望您可以动一动小手点点小⭐⭐

## 👴希望大家如有好的需求踊跃提交,如有问题请前往gitee提交issue，我闲暇时间会扩充与修复优化
