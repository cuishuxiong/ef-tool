# <center>ef_socket</center>

# <center>V1.0.0(API18)</center>

--------------------------------------------------------------------------------

## 📚简介

`ef_socket`是`eftool`的WebSocket长连接相关包.基于系统`@ohos.net.webSocket`封装了心跳保活,断线自动重连,网络恢复立即重连,离线消息队列,JSON自动解析与按type分发,多连接管理,前后台切换策略等能力,一行代码即可建立稳定的长连接

> 你可以引入使用，也可以**拷贝**和修改使用，如需分享扩展
> ### **希望可以注明原出处即可**
> 也希望能把bug及时反馈回来。

> 我努力健全**中文**注释，为源码学习者提供良好地学习环境，争取做到人人都能看得懂。

## 🛠️包含组件

| 模块               | 介绍                                                  |
|------------------|-----------------------------------------------------|
| EfSocket         | 长连接工具类,创建/连接/发送/关闭/订阅消息与状态                         |
| efSocketConfig   | EfSocket所有的相关配置命名空间(心跳/重连/离线队列/连接参数)                |
| EfSocketMessage  | 收到的消息对象,文本/二进制已区分,JSON已解析                           |
| EfSocketResponse | 统一结果对象,成功的数据为data,失败为error,不会抛出异常                   |
| EfSocketError    | 统一异常对象,message为中文并说明如何处理,内置toString方法                |
| EfSocketState    | 连接状态 connecting/open/reconnecting/closed              |

## 📦安装

### 🍊ohpm

* 执行安装命令

```
ohpm install @yunkss/ef_socket
```

* 特殊说明

> ef_socket依赖于ef_core,会自动下载对应依赖版本,无需自行引入
> 最低兼容API18,使用API26编译;已自动声明ohos.permission.INTERNET与ohos.permission.GET_NETWORK_INFO权限
> 前后台切换策略需要在UIAbility中初始化EfContext(见ef_core),不初始化不影响其他功能
> ef_socket为单独安装的子包,不包含在eftool总包中

## 📦使用

### 1.在项目中引入插件

```
import { EfSocket, EfSocketMessage, EfSocketError, EfSocketState } from '@yunkss/ef_socket';
```

类按需引入,项目需要使用那个就引入

### 2.最简单的用法(一行连接)

> 只需要url,默认已开启心跳(30秒)、断线自动重连(1秒起指数退避,最长30秒,最多10次)、网络恢复立即重连、离线消息队列(100条)

```
import { EfSocket, EfSocketMessage } from '@yunkss/ef_socket';

interface ChatMsg {
  type: string;
  text: string;
}

const ws = EfSocket.create({ url: 'wss://your.server.com/ws' });

//按type接收JSON消息,服务端推送{"type":"chat","text":"你好"}时触发
ws.on<ChatMsg>('chat', (data: ChatMsg) => {
  console.info('收到聊天消息:' + data.text);
});

//连接,不需要await也可以
ws.connect();

//发送,对象自动转JSON;断线期间发送的消息会进入离线队列,连上后自动按顺序补发
ws.send({ type: 'chat', text: 'hi' } as ChatMsg);

//页面销毁/退出登录时关闭,主动关闭后不会再重连
ws.close();
```

### 3.在页面中完整使用

```
import { EfSocket, EfSocketMessage, EfSocketError, EfSocketState } from '@yunkss/ef_socket';

interface ChatMsg {
  type: string;
  text: string;
}

@Entry
@Component
struct ChatPage {
  @State status: string = '未连接';
  @State lines: string[] = [];
  private ws: EfSocket = EfSocket.create({
    url: 'wss://your.server.com/ws',
    token: 'Bearer xxxxxx',
    heartbeat: { interval: 20000, timeout: 10000 },
    reconnect: { maxRetries: -1, maxDelay: 30000 },
    queue: { max: 200 }
  });

  aboutToAppear(): void {
    //连接状态变化
    this.ws.onState((state: EfSocketState, prev: EfSocketState) => {
      this.status = state;
    });
    //按type分发
    this.ws.on<ChatMsg>('chat', (data: ChatMsg) => {
      this.lines.push(data.text);
    });
    //所有消息(文本/二进制已区分,JSON已解析)
    this.ws.onMessage((msg: EfSocketMessage) => {
      if (msg.isBinary) {
        console.info('二进制长度:' + msg.binary?.byteLength);
      } else if (msg.json === undefined) {
        console.info('普通文本:' + msg.text);
      }
    });
    //错误信息是中文,并说明了怎么处理
    this.ws.onError((err: EfSocketError) => {
      console.error(`${err.code} ${err.message}`);
    });
    //运行日志(心跳收发、第几次重连、等多久、离线补发),调试时可显示在页面上
    this.ws.onLog((content: string) => {
      console.info(content);
    });
    this.ws.connect();
  }

  aboutToDisappear(): void {
    this.ws.close();
  }

  build() {
    Column({ space: 10 }) {
      Text('连接状态:' + this.status)
      ForEach(this.lines, (line: string) => {
        Text(line)
      })
      Button('发送').onClick(async () => {
        const res = await this.ws.send({ type: 'chat', text: '你好' } as ChatMsg);
        if (res.error) {
          console.error(res.error.message);
        } else {
          //sent:已发送  queued:断线中,已放入离线队列,连上后自动补发
          console.info(res.data);
        }
      })
    }
    .padding(20)
  }
}
```

### 4.efSocketConfig配置详解

> 只有url必填,其余都有默认值

* options 创建连接的配置

| 参数                         | 类型                        | 默认值             | 说明                                                         |
|----------------------------|---------------------------|-----------------|------------------------------------------------------------|
| url                        | string                    | 必填              | 连接地址,ws://或wss://开头                                         |
| name                       | string                    | 'default'       | 连接名称,多连接时区分;同名再次create会先关闭旧连接                              |
| headers                    | Record<string, string>    | 无               | 建立连接时携带的请求头,可通过setHeaders更新                                 |
| token                      | string                    | 无               | token,可通过setToken更新(下次重连生效)                                |
| tokenName                  | string                    | 'authorization' | token的名称(tokenIn为query时默认'token')                          |
| tokenIn                    | 'header' \| 'query'       | 'header'        | token放在请求头还是url参数上                                         |
| protocol                   | string                    | 无               | 子协议,对应Sec-WebSocket-Protocol                                 |
| caPath                     | string                    | 系统CA            | 自定义CA证书沙箱路径(pem)                                           |
| clientCert                 | webSocket.ClientCert      | 无               | 客户端证书(双向认证)                                                |
| skipServerCertVerification | boolean                   | false           | 跳过服务端证书校验,仅API20+有效,仅限调试                                    |
| proxy                      | webSocket.ProxyConfiguration | 系统代理         | 代理配置                                                       |
| connectTimeout             | number                    | 10000           | 连接超时(毫秒)                                                   |
| heartbeat                  | efSocketConfig.heartbeat  | 开启              | 心跳配置,见下表                                                   |
| reconnect                  | efSocketConfig.reconnect  | 开启              | 断线重连配置,见下表                                                 |
| queue                      | efSocketConfig.queue      | 开启              | 离线消息队列配置,见下表                                               |
| typeField                  | string                    | 'type'          | JSON消息中用于分发的字段名                                            |
| background                 | 'keep' \| 'disconnect'    | 'keep'          | 进入后台的策略:keep保持连接,回到前台立即检查并重连;disconnect进入后台断开,回到前台自动重连 |
| log                        | boolean                   | false           | 是否打印连接日志(hilog,tag为EfSocket)                               |

* heartbeat 心跳配置

| 参数       | 类型                          | 默认值    | 说明                                                                         |
|----------|-----------------------------|--------|----------------------------------------------------------------------------|
| enable   | boolean                     | true   | 是否开启心跳                                                                     |
| interval | number                      | 30000  | 心跳间隔(毫秒)                                                                   |
| timeout  | number                      | 10000  | 发出心跳后多久没有回应判定断线(毫秒)                                                        |
| mode     | 'auto' \| 'system' \| 'app' | 'auto' | auto:API21及以上用系统Ping/Pong帧(服务端无需处理),API18~20由库发应用层心跳;system:强制系统心跳(低版本自动改用app);app:强制应用层心跳 |
| message  | string \| Object            | 'ping' | 应用层心跳发送的内容,对象会转为JSON                                                       |
| pong     | string                      | 'pong' | 服务端心跳回复的内容,收到后不会分发给业务(JSON按type字段匹配)                                       |

> 应用层心跳(API18~20默认):库每隔interval发送message,timeout内收到**任何消息**都视为连接正常,否则判定断线并重连.服务端收到'ping'回复'pong'即可
> 系统心跳(API21+默认):使用系统WebSocket的pingInterval/pongTimeout(秒级,库自动换算),由系统发送Ping帧,标准WebSocket服务端会自动回Pong,无需任何处理

* reconnect 断线重连配置

| 参数               | 类型      | 默认值   | 说明                                         |
|------------------|---------|-------|--------------------------------------------|
| enable           | boolean | true  | 是否自动重连,调用close()主动关闭后永远不会重连                 |
| maxRetries       | number  | 10    | 最大重连次数,-1为无限;用完后网络恢复或回到前台仍会再试              |
| delay            | number  | 1000  | 第一次重连等待时间(毫秒),之后每次翻倍                       |
| maxDelay         | number  | 30000 | 两次重连之间最长等待时间(毫秒)                           |
| onNetworkRestore | boolean | true  | 网络恢复时立即重连(不用等退避时间)                         |

* queue 离线消息队列配置

| 参数     | 类型      | 默认值  | 说明                               |
|--------|---------|------|----------------------------------|
| enable | boolean | true | 断线期间send的消息先缓存,连上后按顺序补发          |
| max    | number  | 100  | 最多缓存条数,满了再send返回QUEUE_FULL错误     |

### 5.EfSocket方法详解

| 方法                         | 返回值                                       | 说明                                                       |
|----------------------------|-------------------------------------------|----------------------------------------------------------|
| EfSocket.create(options)   | EfSocket                                  | 创建连接(不会立即连接)                                             |
| EfSocket.get(name)         | EfSocket \| undefined                     | 按名称获取已创建的连接,默认'default'                                  |
| EfSocket.closeAll()        | void                                      | 关闭所有连接(如退出登录)                                            |
| EfSocket.apiVersion()      | number                                    | 当前系统API版本                                                |
| connect()                  | Promise<EfSocketResponse<boolean>>        | 连接,data为true已连上;首次失败返回error,同时后台继续按重连策略尝试                |
| send(data)                 | Promise<EfSocketResponse<'sent'\|'queued'>> | 发送,字符串原样发送,ArrayBuffer/Uint8Array按二进制发送,其余对象转JSON          |
| close(code?, reason?)      | void                                      | 主动关闭,不再重连,清空离线队列                                         |
| reconnectNow()             | void                                      | 立即重连(重置重连次数)                                             |
| setToken(token)            | EfSocket                                  | 更新token,下次重连生效                                           |
| setHeaders(headers)        | EfSocket                                  | 更新请求头,下次重连生效                                             |
| state                      | EfSocketState                             | 当前状态 connecting/open/reconnecting/closed                   |
| isOpen()                   | boolean                                   | 是否已连接                                                    |
| queueSize()                | number                                    | 离线队列中等待补发的条数                                             |
| retryCount()               | number                                    | 本轮已重连次数                                                  |
| heartbeatMode()            | string                                    | 实际使用的心跳方式 system/app/off                                  |
| onState(cb)                | () => void                                | 订阅状态变化,返回值调用即可取消订阅                                       |
| onMessage(cb)              | () => void                                | 订阅所有消息(EfSocketMessage)                                   |
| onBinary(cb)               | () => void                                | 订阅二进制消息                                                  |
| onError(cb)                | () => void                                | 订阅错误(连接失败、断线、心跳超时、重连用完、队列已满)                             |
| on<T>(type, cb)            | () => void                                | 按type订阅JSON消息,参数为解析后的整个对象                                 |
| onLog(cb)                  | () => void                                | 订阅运行日志(状态变化、心跳收发、第几次重连及等待时长、离线补发),可直接显示在页面上               |
| off(type)                  | void                                      | 取消某个type的全部订阅                                            |

### 6.多连接

```
import { EfSocket } from '@yunkss/ef_socket';

const im = EfSocket.create({ name: 'im', url: 'wss://im.server.com/ws' });
const push = EfSocket.create({ name: 'push', url: 'wss://push.server.com/ws', heartbeat: { enable: false } });
im.connect();
push.connect();

//其他页面按名字取出来用
EfSocket.get('im')?.send('hello');
//退出登录
EfSocket.closeAll();
```

### 7.前后台切换

> 需要在UIAbility中初始化EfContext:`EfContext.init(this.context)`(见ef_core)

```
import { EfSocket } from '@yunkss/ef_socket';

//进入后台断开省电,回到前台自动重连;后台期间send的消息会排队,回前台后补发
const ws = EfSocket.create({ url: 'wss://your.server.com/ws', background: 'disconnect' });
ws.connect();
```

### 8.EfSocketMessage消息对象

```
  /**
   * 是否为二进制消息
   */
  isBinary: boolean = false;
  /**
   * 文本消息内容(二进制消息时为空)
   */
  text?: string;
  /**
   * 二进制消息内容(文本消息时为空)
   */
  binary?: ArrayBuffer;
  /**
   * 文本是JSON时自动解析后的对象,解析失败为空
   */
  json?: Object;
  /**
   * JSON中type字段(字段名可通过typeField配置)的值,没有则为空
   */
  type?: string;
```

### 9.EfSocketError错误码

| code     | 常量                  | 说明                              |
|----------|---------------------|---------------------------------|
| 10001    | NOT_CONNECTED       | 连接未打开(未调用connect或已主动close)       |
| 10002    | QUEUE_FULL          | 离线队列已满                          |
| 10003    | HEARTBEAT_TIMEOUT   | 心跳超时,判定连接已断开                    |
| 10004    | RECONNECT_EXHAUSTED | 重连次数已用完                         |
| 10005    | INVALID_PARAM       | 参数错误(如url不是ws://或wss://开头)      |
| 10006    | SEND_FAILED         | 消息发送失败                          |
| 10007    | CONNECT_FAILED      | 连接失败/超时/异常断开                    |
| 10008    | NOT_OPEN            | 未开启离线队列且连接未就绪                   |
| 401/403等 | -                   | 服务端拒绝了握手,code为HTTP状态码            |
| 其他       | -                   | 系统错误码,如201缺少网络权限、2302001 url错误等 |

```
  const res = await ws.send('hello');
  if (res.error) {
    //如:离线队列已满(100条),消息未发送;可通过queue.max调大队列,或等连接恢复后再发送
    console.error(`${res.error.code} ${res.error.message}`);
  }
```

### 10.注意事项

* 离线队列只缓存**连接未就绪时**发送的消息.WebSocket本身没有送达确认,断网瞬间已经交给系统发出的消息可能丢失,对可靠性要求高的业务(如IM)请在业务层做消息ID+服务端ACK
* 不支持STOMP、MQTT、Socket.IO等上层协议(中心仓已有stompjs、mqtt),不提供服务端,不做请求-响应式RPC
* 系统心跳的pingInterval/pongTimeout单位是秒,配置的毫秒会四舍五入换算,最小1秒

## [eftool](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Feftool)工具类ohpm地址

## star `ef_socket` 希望您可以动一动小手点点小⭐⭐

## 👴希望大家如有好的需求踊跃提交,如有问题请前往gitee提交issue，我闲暇时间会扩充与修复优化
