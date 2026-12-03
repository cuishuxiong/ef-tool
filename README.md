# <center>eftool</center>

# <center>V3.0.0(API18+)</center>

--------------------------------------------------------------------------------

## 📚简介

`efTool`是一个功能丰富且易用的`兼容API 18 及以上`的**HarmonyOS工具库**，通过诸多实用工具类的使用，旨在帮助开发者快速、便捷地完成各类开发任务。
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

### 🎁eftool名称的由来

eftool = Efficient + Tool，Efficient是高效的表示，Tool表示工具。

-------------------------------------------------------------------------------

## 📦安装

### 🍊ohpm

* 执行安装命令

```
ohpm install @yunkss/eftool
```

## 🚀3.0 升级说明【必读】

3.0.0 是破坏性升级：**最低兼容 API 18（5.1.0(18)）**，使用 API 26 编译和真机验证。子包统一升级到 **2.0.0**，eftool 升级到 **3.0.0**，子包之间都是精确版本依赖，不会再出现版本冲突。

还停留在 API 12～17 的项目请继续使用 2.0.x。

### 1. 必须初始化 EfContext

API 18 起全局的 `getContext()` 已废弃，3.0 统一通过 `EfContext` 获取 Context 和 UIContext，**需要在 UIAbility 里初始化**：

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

### 2. 破坏性改动清单

| 模块 | 改动 | 迁移方式 |
|---|---|---|
| 全部 | 最低 API 18；`getContext()` 改为 `EfContext` | 按上面初始化 |
| ef_crypto | 所有 `verify` 返回 `boolean`（之前是字符串） | 判断 `if (await SM2.verify(...))` |
| ef_crypto | 签名不再对数据处理两遍，2.x 生成的旧签名在 3.0 上会验不过 | 重新签名 |
| ef_crypto | SM2 `encode(..., isC1C3C2=true)` 输出带 `04` 前缀，和 Java/BouncyCastle 一致 | `decode` 新增 `isC1C3C2` 参数，带不带 04 都能解 |
| ef_crypto | AES-GCM 密文格式改为 `IV(12)+密文+tag(16)` | 2.x 的 GCM 密文无法解密（2.x 本身就跨进程解不开） |
| ef_crypto | key/IV 按长度自动识别编码（utf8 / hex / base64），3DES 的 IV 改为 8 字节 | 和 Java 的 `AES/CBC/PKCS5Padding` 结果一致 |
| ef_rcp | 非 2xx 一律返回 `error`，`error.code` 是 HTTP 状态码；响应按原样返回（false/0/null/204/文本/二进制） | 之前把错误页当 data 处理的地方要改为判断 `error` |
| ef_rcp | `downloadFile`/`downloadStream` 去掉泛型，返回 `EfRcpResponse<string>`（data 是文件保存路径） | 去掉调用处的泛型 |
| ef_rcp | URL 参数自动编码 | 之前自己先编码过的参数不要再编码 |
| ef_axios | 错误码：有响应时是 HTTP 状态码，没有响应时是系统网络错误码（如 2300007） | 不要再依赖 `NaN`/`-1` |
| ef_axios | 公共头和请求头同名时以**请求头**为准（2.x 是公共头覆盖请求头） | — |
| ef_json | 数字字符串不再被当成日期；`parseObject` 不再把 `"123"`/`"true"` 转成数字/布尔 | 需要类实例时传 `cls` 参数 |
| ef_core | Logger 重写：所有级别都按 1000 字符分段；`init` 的 ctx 可不传 | — |
| ef_crypto_dto | 不再维护 | 改用 ef_crypto |

各模块的详细改动见对应模块的 `CHANGELOG.md`。

### 3. 子线程（@Concurrent）里使用 efRcp

`@Concurrent` 函数所在的文件**只能引入 `@yunkss/ef_rcp`**，不能引入 `@yunkss/eftool` 总包，否则会把 UI 模块带进子线程导致报错。子线程里请用 `EfRcp.newInstance()` 新建实例：

```ts
// RcpWorker.ets：只引入 ef_rcp
import { EfRcp, EfRcpClientApi } from '@yunkss/ef_rcp';

@Concurrent
export async function requestInWorker(baseURL: string): Promise<string> {
  //子线程拿不到主线程的单例,需要自己创建实例(子线程没有 UI,不会显示 Loading)
  const inst = EfRcp.newInstance().setBaseURL(baseURL).create();
  const api = new EfRcpClientApi(inst);
  const res = await api.get<boolean>({ url: '/api/test/bool/true' });
  return res.error ? `error:${res.error.code}` : `data=${res.data} status=${res.statusCode}`;
}
```

### 4. syscap 编译告警

编译时 ef_crypto 等模块会出现 “The system capacity of this api is not supported on all devices” 告警。这是 API 26 SDK 给同一个接口标了两条带版本区间的 syscap 导致的工具链误报，对应能力在手机、平板、2in1 上都支持，不影响运行。

* 特殊说明

> eftool拆分后默认保持全量包

> eftool依赖的子模块均无需自行下载,eftool会自动下载对应依赖版本

## 🛠️版本说明【重要】

> - <span style='color:red;'>3.0.x版本系列兼容**API18**及以上(子包2.0.x)</span>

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