# <center>eftool</center>

# <center>V3.1.2(API18)</center>

--------------------------------------------------------------------------------

## 📚简介

`efTool`是一个功能丰富且易用的`兼容API18`的**HarmonyOS工具库**，通过诸多实用工具类的使用，旨在帮助开发者快速、便捷地完成各类开发任务。
这些封装的工具涵盖了字符串、数字、集合、JSON等一系列操作，
可以满足各种不同的开发需求。本人为Java开发,故封装思路借鉴Java的工具类Hutool，同时扩展了HarmonyOS的UI组件。

> ### 我很欢迎大家进行二次开发以及共建鸿蒙生态，如需二次开发,还请大家在引用时注明出处，万分感谢

> 你可以引入使用，也可以**拷贝**和修改使用，如需分享扩展
> ### **希望可以注明原出处即可**
> 也希望能把bug及时反馈回来。

> 全新2.0版本进行了模块化拆分,详细使用手册已迁移至各个模块

### 子模块目录总览

| 模块                         | 介绍                   |
|----------------------------|----------------------|
| @yunkss/ef_core(已发布)       | 提供基础工具类如字符串,正则,身份校验等 |
| @yunkss/ef_json(已发布)       | 提JSON转换相关            |
| @yunkss/ef_crypto(已发布)     | 提供加解密相关解耦结果去除OutDTO  |
| @yunkss/ef_crypto_dto(已废弃) | 不再维护,请改用ef_crypto      |
| @yunkss/ef_media(未发布)      | 提供媒体相关               |
| @yunkss/ef_audio(已发布)      | 提供音频相关               |
| @yunkss/ef_device(未发布)     | 提供设备相关               |
| @yunkss/ef_axios(已发布)      | 提供网络请求efAxios相关      |
| @yunkss/ef_rcp(已发布)        | 提供网络请求efRcp相关        |
| @yunkss/ef_ui(已发布)         | 提供弹窗,级联,Loading等UI相关 |
| @yunkss/ef_ai(3.1新增)        | 提供大模型对话相关(需单独安装)      |
| @yunkss/ef_socket(3.1新增)    | 提供WebSocket长连接相关(需单独安装) |
| @yunkss/ef_secure(3.1新增)    | 提供国密安全通信相关(需单独安装)     |

### 🎁eftool名称的由来

eftool = Efficient + Tool，Efficient是高效的表示，Tool表示工具。

-------------------------------------------------------------------------------

## 📦安装

### 🍊ohpm

* 执行安装命令

```
ohpm install @yunkss/eftool
```

## 3.1.0新增内容

> 3.1.0在3.0.0基础上只新增功能,没有不兼容改动,直接升级即可

1.ef_rcp升级为2.1.0,新增`sse()`流式请求(大模型打字机效果、服务端推送),eftool已包含,直接使用`efRcpClientApi.sse()`

2.新增3个独立包,**不包含在eftool中,按需单独安装**,最低同样兼容API18

| 模块                 | 介绍                                                       | 安装                              |
|--------------------|----------------------------------------------------------|---------------------------------|
| @yunkss/ef_ai      | 大模型对话,兼容OpenAI协议(DeepSeek、通义千问、Kimi等),流式输出、思考内容、多轮会话、流式文本组件 | `ohpm install @yunkss/ef_ai`     |
| @yunkss/ef_socket  | WebSocket长连接,心跳保活、断线自动重连、离线消息队列、按type分发消息                  | `ohpm install @yunkss/ef_socket` |
| @yunkss/ef_secure  | 国密安全通信,给ef_rcp请求加上SM2握手+SM4加密+SM3签名+防重放,附带Java服务端;国密HTTPS(TLCP) | `ohpm install @yunkss/ef_secure` |

```ts
//大模型流式对话
EfAi.create({ apiKey: '你的Key' }).chatStream('你好', {
  onDelta: (text: string, full: string) => this.answer = full
});

//WebSocket长连接,默认开启心跳、断线重连、离线队列;服务端推送{"type":"chat",...}时触发
const ws = EfSocket.create({ url: 'wss://xxx/ws' });
ws.on<ChatMsg>('chat', (data: ChatMsg) => console.info(data.text));
ws.connect();

//国密加密通道,作为ef_rcp拦截器一行接入,业务代码不用改
efRcp.setBaseURL('https://api.xxx.com')
  .addCustomInterceptors([EfSecure.interceptor({ serverPubKey: '服务端SM2公钥' })])
  .create();
```

> 各包详细用法见对应模块的README.md

## 升级说明

> 3.0.0版本最低兼容API18,升级改动较大,升级需要保持充足时间

> API12~17的项目请继续使用2.0.x版本

## 升级内容

1.最低兼容API18,使用API26编译,子包统一升级为2.0.0并改为精确版本依赖,不会再出现依赖冲突

2.新增EfContext统一获取上下文,**需要在UIAbility中初始化**

```ts
import { EfContext } from '@yunkss/eftool';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    EfContext.init(this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', () => {
      EfContext.initByWindowStage(windowStage);
    });
  }
}
```

3.ef_crypto与Java(BouncyCastle)互通,SM2(C1C3C2)、AES-CBC、AES-GCM、签名验签均可互相加解密/验签

4.efRcp响应处理重写,支持多实例以及在子线程(@Concurrent)中请求

5.efAxios错误码优化,支持动态公共请求头和响应统一预处理

6.ef_json数字字符串不再被当成日期,parseObject支持返回类实例

7.ef_crypto_dto不再维护,请改用ef_crypto

## 不兼容改动

1.所有模块:最低API18,`getContext()`改为`EfContext`,需按上面方式初始化

2.ef_crypto:所有`verify`返回`boolean`(之前是字符串);签名不再对数据处理两遍,2.x生成的旧签名在3.0上验不过;SM2的C1C3C2输出带`04`前缀,`decode`新增`isC1C3C2`参数;AES-GCM密文格式改为`IV(12)+密文+tag(16)`;key/IV按长度自动识别utf8/hex/base64,3DES的IV改为8字节

3.ef_rcp:非2xx一律返回`error`,`error.code`为HTTP状态码,响应按原样返回(false/0/null/204/文本/二进制);`downloadFile`/`downloadStream`去掉泛型,data为文件保存路径;URL参数自动编码,之前自己编码过的参数不要再编码

4.ef_axios:有响应时错误码为HTTP状态码,无响应时为系统网络错误码(如2300007);公共头和请求头同名时以请求头为准

5.ef_json:`parseObject`不再把`"123"`/`"true"`转成数字/布尔,需要类实例时传`cls`参数

6.ef_core:Logger重写,所有级别都按1000字符分段

> 各模块详细改动见对应模块的CHANGELOG.md

## 子线程中使用efRcp

> `@Concurrent`函数所在文件**只能引入`@yunkss/ef_rcp`**,不能引入`@yunkss/eftool`总包,否则会把UI模块带进子线程导致报错,子线程中请用`EfRcp.newInstance()`新建实例

```ts
// RcpWorker.ets:只引入ef_rcp
import { EfRcp, EfRcpClientApi } from '@yunkss/ef_rcp';

@Concurrent
export async function requestInWorker(baseURL: string): Promise<string> {
  //子线程拿不到主线程的单例,需要自己创建实例(子线程没有UI,不会显示Loading)
  const inst = EfRcp.newInstance().setBaseURL(baseURL).create();
  const api = new EfRcpClientApi(inst);
  const res = await api.get<boolean>({ url: '/api/test/bool/true' });
  return res.error ? `error:${res.error.code}` : `data=${res.data} status=${res.statusCode}`;
}
```

* 特殊说明

> 编译时ef_crypto等模块会出现"The system capacity of this api is not supported on all devices"告警,这是API26 SDK的syscap标注导致的工具链误报,对应能力在手机、平板、2in1上都支持,不影响运行

> eftool拆分后默认保持全量包

> eftool依赖的子模块均无需自行下载,eftool会自动下载对应依赖版本

## 运行示例工程

仓库中的 `entry` 是示例和回归测试工程,联调地址统一在 `entry/src/main/ets/common/AppConfig.ets` 中配置:

1. 把 `AppConfig.LAN_HOST` 改成你电脑的局域网IP(macOS 可用 `ipconfig getifaddr en0` 查看),设备和电脑需在同一个局域网
2. 构建 ef_secure 的 Java 服务端:`cd tools/ef-secure-java && mvn -q package -DskipTests`
3. 在仓库根目录执行 `zsh tools/dev-services.sh`,一键启动本机测试服务:

| 端口 | 服务 | 用途 |
|---|---|---|
| 18089 | tools/mock-server | rcp/axios/加解密回归 |
| 18091 | tools/ai-mock | ef_ai、sse 回归与演示 |
| 18092 | tools/ws-mock | ef_socket 回归与演示 |
| 18093 | tools/ef-secure-java | ef_secure 回归与演示 |
| 18088 | ef-axios-java | 示例中的登录等页面(该后端暂未开源,没有时会自动跳过,不影响回归测试) |

node 和 java 的路径可以用环境变量 `NODE`、`JAVA` 覆盖。

## 🛠️版本说明【重要】

> - <span style='color:red;'>3.0.x/3.1.x版本系列兼容**API18**(子包2.x)</span>

> - <span style='color:red;'>2.0.x版本系列兼容**API12**</span>

> - <span style='color:red;'>1.2.x版本系列兼容**API12**</span>

> - <span style='color:red;'>1.1.x版本系列兼容**API11**</span>

> - <span style='color:red;'>1.0.x版本系列兼容**API9**</span>

## 🛠️包含组件

### 暂未拆分组件

| 模块             | 介绍            |
|----------------|---------------|
| FileUtil       | 提供对文件的一系列操作方法 |
| ImageUtil      | 提供对图片的一系列处理方法 |
| ImgPreviewUtil | 图片预览工具类       |
| PreUtil        | 首选项工具类        |
| KvUtil         | 数据库工具类        |
| NetUtil        | 提供对网络的方法操作工具类 |

### 已拆分组件

一个HarmonyOS基础工具类，组成各种工具类，同时提供以下七部分组件：

### @yunkss/ef_core eftool的核心基础包[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_core)

### @yunkss/ef_json eftool的JSON相关包[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_json)

### @yunkss/ef_crypto eftool的加密封装包(解耦了OutDTO)[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_crypto)

### @yunkss/ef_crypto_dto(已废弃,不再维护) eftool的加密封装包(与1.2.x版本保持一致,返回结果为OutDTO)[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_crypto_dto)

### @yunkss/ef_axios eftool的efAxios网络请求封装包[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_axios)

### @yunkss/ef_rcp eftool的rcp网络请求封装包[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp)

[//]: # (### @yunkss/ef_device eftool的设备相关工具包[地址]&#40;&#41;)

[//]: # (### @yunkss/ef_media eftool的媒体相关工具包[地址]&#40;&#41;)

### @yunkss/ef_ui eftool的UI组件封装包[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ui)

### @yunkss/ef_ai eftool的大模型对话包(3.1新增,需单独安装)[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ai)

### @yunkss/ef_socket eftool的WebSocket长连接包(3.1新增,需单独安装)[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_socket)

### @yunkss/ef_secure eftool的国密安全通信包(3.1新增,需单独安装)[地址](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_secure)

## 特别鸣谢

### [幻凡ss](https://blog.csdn.net/q2158798)

* 提供自定义键盘工具类
* 提供首选项工具类
* 提供图片预览工具类

## star`eftool`希望您可以动一动小手点点小⭐⭐

## eftool公众号现已开通，保持初心做最能帮助鸿蒙开发者的公众号

![eftool.jpg](https://z4a.net/images/2024/11/13/eftool.jpg)

## 鸿蒙开发交流群现已有2群,HarmonyOS开发者可积极交流

![qrcode.jpg](https://img.picgo.net/2025/05/27/_20250527101525_76ff5aaf71dc111c7.md.jpg)

## 👴希望大家如有好的需求踊跃提交,如有问题请前往gitee提交issue，我闲暇时间会扩充与修复优化