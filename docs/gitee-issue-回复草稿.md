# Gitee issue 回复草稿（3.0.0 发布用）

> 状态：**草稿，未发送**。请逐批确认，确认一批我发一批。
> 建议时机：ohpm 审核通过（eftool 3.0.0 和子包 2.0.0 都能安装）之后再发，回复里的版本号才能直接用。
> “动作”一栏：关闭 = 回复后关闭 issue；保留 = 只回复不关。

## 第 1 批：ef_rcp 响应处理（同一个根因，一起回复）

**IJS9NC、IB7M8Q、IB97XV、IB94PR、IB573C、IBCDOY、IAR6DL** — 动作：关闭

> 已在 ef_rcp 2.0.0（eftool 3.0.0）修复。响应处理重写，不再使用 `response.toJSON()`：
> - 非 2xx 一律返回 `error`，`error.code` 是 HTTP 状态码；
> - 返回 `false`/`0`/`null`、204 空响应、`text/plain` 都会按原样放在 `data` 里（204 时 `data` 为 undefined）；
> - 响应里新增 `statusCode` 和 `headers`。
>
> 注意 3.0 最低兼容 API 18，需要在 UIAbility 里初始化 `EfContext`，见 README“3.0 升级说明”。有问题欢迎继续反馈。

**IBERDG**（暴露 statusCode/headers）— 动作：关闭

> ef_rcp 2.0.0 已支持，`EfRcpResponse` 新增 `statusCode` 和 `headers` 字段。

## 第 2 批：ef_rcp 其他 bug

| issue | 动作 | 回复 |
|---|---|---|
| IBWAWF | 关闭 | 已在 ef_rcp 2.0.0 修复：业务码拦截器支持数字、字符串、布尔类型的 code，也支持 `data.code` 这样的路径写法。 |
| IBKNZ6 | 关闭 | 感谢定位！ef_rcp 2.0.0 里请求的 content 默认改为 undefined，不会再触发 SSL 报错。 |
| IBDO4E | 关闭 | 已修复：同类型的内置拦截器只保留一个，同一个自定义拦截器实例也只会添加一次，重复调用 `builder()`/`create()` 不会叠加。 |
| ID4Z2A | 关闭 | 已修复：单个请求设置 `loading: false` 现在能生效；并发请求时 Loading 关不掉的问题也一起修了。 |
| IB8T89 | 关闭 | 已修复：`requestBaseParams` 新增 `params`（拼到 URL 上），可以和请求体 `query` 同时传，请求体不会再丢。 |
| IBZS8M | 关闭 | 已修复：`postMultipartForm` 的 content-type 改为 `multipart/form-data`，boundary 由 rcp 自动添加。 |
| IBIVGC、ICTZ9R | 关闭 | 已修复：下载时目录已存在可以重复下载；还新增了 `filePath` 参数可以自定义保存路径。 |
| IBIY13、IBJEI0 | 关闭 | 已支持：上传、下载都可以给每个请求单独设置 `onProgress(progress, total, transferred)`，多个请求不会再串。 |
| IATRU9、IAW80W、IB3UBX | 关闭 | 已修复：下载改为走普通请求流程，会带上 token、公共请求头、证书配置（securityCfg）和 Loading。 |
| ICG58C | 关闭 | 已支持：新增 `EfRcp.newInstance()`，子线程里自己创建实例即可。注意 `@Concurrent` 函数所在的文件只能引入 `@yunkss/ef_rcp`，不能引入 `@yunkss/eftool` 总包。README 里有完整示例。 |

## 第 3 批：ef_rcp 需求（3.0 已做）

| issue | 动作 | 回复 |
|---|---|---|
| ICO78J | 关闭 | 已支持：请求参数新增 `extra`，自定义拦截器里用 `efRcpConfig.getExtra(context.request)` 读取；Loading 文案也支持 `$r()` 多语言（rcp、axios、ef_ui 都支持）。 |
| IBZMWF | 关闭 | 已支持：新增 `deleteForm`（`putForm` 之前已有）。 |
| ID4AVC | 关闭 | 已支持：调用 `efRcp.ignoreNullParams()` 后，JSON 请求体和表单里值为 null 的字段会被去掉。 |
| ICYHCL | 关闭 | 已支持：单个请求可以设置 `timeout`，大文件上传可以单独加长。 |
| IBNDI0 | 关闭 | 已支持：全局 `efRcp.setProxy()`，单个请求也可以设 `proxy`。 |
| IC2SQ8、IBRH0Y | 关闭 | 已支持：下载可以自定义保存路径（`filePath`），也会带上证书配置。 |
| ICYKZC | 关闭 | 已支持：`downloadParams.onStart(totalSize, headers)`，收到响应头时就回调文件大小。 |
| IB4D7L、IB0OVL | 关闭 | 已支持：日志统一带 `[请求ID]` 前缀和耗时，Form/MultipartForm/对象类型的入参能正常打印。 |
| IB0IZJ | 关闭 | 已支持：`EfRcp.newInstance()` + `new EfRcpClientApi(instance)` 可以创建多个实例，各自配置 baseURL 等。 |

## 第 4 批：ef_rcp 需求（放到 3.1）

| issue | 动作 | 回复 |
|---|---|---|
| IBDLSM、IB1DAX | 保留 | 3.0 已支持多实例（`EfRcp.newInstance()`），Session 池化计划在 3.1 做。 |
| IAZQMW | 保留 | 断点续传计划在 3.1 做。 |
| ICQ7FB | 保留 | 返回值支持 bigint 计划在 3.1 做。 |
| IDLOON | 保留 | 参数支持 HashMap 计划在 3.1 做，目前请先转成 Record。 |

## 第 5 批：ef_crypto

**IDOEFP、IFVABN、ICN0QG**（SM2 C1C3C2 / 04 前缀 / 结果里有 undefined）— 动作：关闭

> 已在 ef_crypto 2.0.0（eftool 3.0.0）修复，并和 Java BouncyCastle 做了互通测试：
> - `SM2.encode(str, pubKey, true)` 输出带 04 前缀的 C1C3C2，Java 端 `SM2Engine.Mode.C1C3C2` 可以直接解；
> - `SM2.decode(str, priKey, true)` 带不带 04 前缀都能解；
> - 密文格式转换改用系统 `SM2CryptoUtil`，之前手写 ASN.1 解析在坐标有前导 0 时出错，就是“偶尔出现 undefined”的原因。

**ID29QM、IBFI4Q、IAWMSJ**（AES-CBC 和 Java 不一致）— 动作：关闭

> 已修复。原因是 AES-256 下 16 位字符串 IV 被当成 hex 解析，只剩 8 字节。2.0.0 起 key/IV 按长度自动识别编码（长度等于字节数按 utf8，2 倍且为 hex 按 hex，否则按 base64），和 Java `AES/CBC/PKCS5Padding` 结果一致（真机 + Java 互通测试通过）。

**IB5TEO**（verify 返回 boolean）— 动作：关闭

> 已改：2.0.0 起所有 `verify` 都返回 `boolean`。另外修了一个签名 bug（数据被处理两遍，Java 端验不过），所以 1.x 生成的旧签名在新版上会验不过，需要重新签名。

**I96P0S**（PKCS1v15）— 动作：先回复确认，暂不关闭

> RSA 现有的加解密默认就是 PKCS1 填充（`RSA1024|PKCS1` 等），想确认一下你说的场景是加解密还是签名，方便的话贴一下 Java 端的写法。

## 第 6 批：ef_axios

| issue | 动作 | 回复 |
|---|---|---|
| IBVT5M | 关闭 | 已修复：按请求记录 Loading，每个请求只关闭自己打开的，并发时计数不会再变负数。 |
| IBF46L | 关闭 | 已修复：`EfAxiosError.code` 有响应时是 HTTP 状态码，没有响应时是系统网络错误码（比如 2300007 无法连接服务器），新增 `data`（响应体）和 `axiosCode` 字段。 |
| ICTE5E | 关闭 | 已支持：`efAxiosParams.headersProvider` 每次请求时调用；单个接口设 `ignoreCommonHeaders: true` 可以关闭公共头。注意公共头和请求头同名时，2.0 起以请求头为准。 |
| IAUKF9 | 关闭 | 已支持：`efAxiosParams.responseHandler` 在响应解密之后统一预处理，返回值替换 data。 |
| IJNBPX | 关闭 | README 已补充自定义响应拦截器示例：`efAxios` 就是 axios 实例，可以直接 `efAxios.interceptors.response.use(...)`，自己加的拦截器在内置拦截器之后执行。 |
| IAY05Z、IB77DJ | 保留 | 多文件上传计划在 3.1 做。 |

## 第 7 批：ef_json / ef_core

| issue | 动作 | 回复 |
|---|---|---|
| ICNMRP、IAT0XF、IBX583 | 关闭 | 已修复：ef_json 只把带分隔符的字符串当日期；`DateUtil.isDate` 的 8 位数字只有能组成合法的 yyyyMMdd 才算日期。 |
| IAS4Y2 | 关闭 | 已修复：字符串数组解析后元素不会再被拆成对象。 |
| IC7ITS | 关闭 | 已修复：字符串里的换行、带缩进格式的 JSON 都能正常解析。 |
| IBETJ1 | 关闭 | 已修复：`JSONObject` 按插入顺序输出字段。 |
| IBOIQT | 关闭 | 已支持：`parseObject`/`parseArray` 新增 `cls` 参数，传入后返回类实例（基于 class-transformer）。 |
| IB0V3X | 保留 | GSON 式字段映射计划在 3.1 做。 |
| IAREKS | 关闭 | 已支持：Logger 重写，所有级别都按 1000 字符分段打印，每段带 `[L编号 i/n]`。 |
| IASK8Y | 保留 | PrefUtil 支持复杂结构计划在 3.1 做。 |

## 第 8 批：ef_ui / ef_audio

| issue | 动作 | 回复 |
|---|---|---|
| IAT3AM、IBG4B6 | 关闭 | 3.0 真机验证 HAR 内图片资源能正常加载。出现 `Unknown resource name` 多半是包写在了 `devDependencies` 里（资源不会合进 HAP），请放到 `dependencies`。如果仍有问题请贴一下 oh-package.json5。 |
| IAQFES | 关闭 | 已修复：LoadingUtil 不会再打开两次。 |
| IB5G5J | 关闭 | 已修复：级联选择器遇到只有两级的地区直接完成，比如回传“台湾省/新北市”。 |
| IAT77V | 关闭 | 排查后确认是系统组件行为：在 API 26 真机上直接使用系统 `ExceptionPrompt` 也一样，点左侧文字不会触发 `onActionTextClick`，点右侧触发的是 `onTipClick`。ExceptionUtil 新增了 `onClickCallBack`，请改用它。 |
| ID223X | 关闭 | 已支持：Toast 可设置 `offset/backgroundColor/textColor/backgroundBlurStyle/shadow`。 |
| IATV7Y | 关闭 | 已支持：`showAlertDialog` 支持 `cornerRadius/width/backgroundColor` 和对齐方式。系统的 `showDialog` 本身不支持圆角，需要圆角请用 `showAlertDialog`。 |
| IAR80O | 关闭 | 已支持：`new ImmersionUtil().setStatusBar({ backgroundColor, contentColor, visible })`，以及 `getAvoidHeight()`。 |
| ICX3KW、IBF3QJ | 保留 | `EfAVPlayer.init` 是异步方法，需要 `await` 之后再设置 url 和播放，文档已补充。进度条为空的问题本轮还没复现修复，会在后续版本跟进。 |

## 第 9 批：工程 / 兼容性

| issue | 动作 | 回复 |
|---|---|---|
| IBIRCW、ID3SHN、IBC59A | 关闭 | 已修复：子包统一升级到 2.0.0，eftool 3.0.0 对子包使用精确版本依赖，不会再出现版本冲突。 |
| ICUJS6 | 关闭 | 3.0 最低兼容 API 18，全局 `getContext()` 已统一换成 `EfContext`（需要在 UIAbility 里初始化，见 README）。API 12～17 的项目请继续使用 2.0.x。 |
| IDAXD7、IAU6NX、IBN2BU | 关闭 | 仓库里的 entry 已整理成完整 demo，Home 页按模块列出演示入口；另有 DevVerify 页包含各模块的一键回归用例。 |
| IAX39L | 关闭 | 从 3.0.0 开始每个版本都会打 tag、建 Gitee 发行版，并更新各模块 CHANGELOG。 |
| IDQB9L | 保留 | 想确认一下你看到“还是 1.0”的是哪个页面？ohpm.openharmony.cn 上目前显示的版本和 repo.harmonyos.com 一致。 |

## 第 10 批：不在范围内（回复后关闭）

| issue | 回复 |
|---|---|
| IBR1WC（webdav） | 感谢建议！webdav 不在 eftool 的定位范围内，暂不计划支持，先关闭了。 |
| IAQ5YY（扫码） | 系统已提供 Scan Kit，可以直接使用，eftool 不再重复封装，先关闭了。 |
| IAJOVE（上下拉刷新） | 系统 `Refresh` 组件和社区已有成熟的刷新库，eftool 不再重复封装，先关闭了。 |
| IB3D5F（ArkUI-X） | 暂不计划适配 ArkUI-X，先关闭了，后续有计划会再更新。 |
| IAIQLG（元服务） | 3.0 已升级到 API 18+，元服务场景欢迎试用，遇到具体问题请新开 issue 并附上报错。 |

> 使用咨询类（IEZXSW、ICKYLT、IBKLOM、ICW0DD 等）需要我逐条看一下原问题再写，下一轮补充。
