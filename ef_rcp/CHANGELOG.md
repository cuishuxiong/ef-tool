# Changelog

## [v2.0.0] 2026-12

### ⚠️升级须知

* 最低兼容 API 18（5.1.0(18)），使用 API 26 编译和真机验证；还在 API 12～17 的项目请继续使用 1.x 版本
* 子包之间改为精确版本依赖（统一 2.0.0），解决和 eftool 之间的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)

### ⚠️破坏性改动

* 响应处理重写，不再依赖 `response.toJSON()`：非 2xx 一律返回 `error`（`error.code` 为 HTTP 状态码）；`false`/`0`/`null`、204 空响应、`text/*`、二进制都按原样返回[issuesIJS9NC](https://gitee.com/yunkss/ef-tool/issues/IJS9NC)[issuesIB7M8Q](https://gitee.com/yunkss/ef-tool/issues/IB7M8Q)[issuesIB97XV](https://gitee.com/yunkss/ef-tool/issues/IB97XV)[issuesIB94PR](https://gitee.com/yunkss/ef-tool/issues/IB94PR)[issuesIB573C](https://gitee.com/yunkss/ef-tool/issues/IB573C)[issuesIBCDOY](https://gitee.com/yunkss/ef-tool/issues/IBCDOY)[issuesIAR6DL](https://gitee.com/yunkss/ef-tool/issues/IAR6DL)
* `downloadFile`/`downloadStream` 去掉泛型，返回 `EfRcpResponse<string>`，成功时 `data` 为文件保存路径
* URL 参数自动编码

### 🐣新特性

* `EfRcpResponse` 新增 `statusCode`、`headers`[issuesIBERDG](https://gitee.com/yunkss/ef-tool/issues/IBERDG)
* 多实例：`EfRcp.newInstance()`，`new EfRcpClientApi(instance)` 绑定指定实例；可在 `@Concurrent` 子线程中使用（该文件只能引入 `@yunkss/ef_rcp`）[issuesIB0IZJ](https://gitee.com/yunkss/ef-tool/issues/IB0IZJ)[issuesICG58C](https://gitee.com/yunkss/ef-tool/issues/ICG58C)
* 请求参数新增 `extra`，自定义拦截器里通过 `efRcpConfig.getExtra(context.request)` 读取[issuesICO78J](https://gitee.com/yunkss/ef-tool/issues/ICO78J)
* 单个请求可设 `timeout`、`proxy`；新增全局 `efRcp.setProxy()`[issuesICYHCL](https://gitee.com/yunkss/ef-tool/issues/ICYHCL)[issuesIBNDI0](https://gitee.com/yunkss/ef-tool/issues/IBNDI0)
* 上传/下载支持每个请求单独设置 `onProgress`[issuesIBIY13](https://gitee.com/yunkss/ef-tool/issues/IBIY13)[issuesIBJEI0](https://gitee.com/yunkss/ef-tool/issues/IBJEI0)
* 下载新增 `filePath` 自定义保存路径、`onStart(totalSize, headers)` 开始时回调文件大小；下载会带上 token、公共头、证书和 Loading[issuesIC2SQ8](https://gitee.com/yunkss/ef-tool/issues/IC2SQ8)[issuesICYKZC](https://gitee.com/yunkss/ef-tool/issues/ICYKZC)[issuesIATRU9](https://gitee.com/yunkss/ef-tool/issues/IATRU9)[issuesIAW80W](https://gitee.com/yunkss/ef-tool/issues/IAW80W)[issuesIB3UBX](https://gitee.com/yunkss/ef-tool/issues/IB3UBX)
* 新增 `deleteForm`[issuesIBZMWF](https://gitee.com/yunkss/ef-tool/issues/IBZMWF)；`requestBaseParams` 新增 `params`（拼到 URL 上）
* `efRcp.ignoreNullParams()` 去掉请求体和表单中值为 null 的字段[issuesID4AVC](https://gitee.com/yunkss/ef-tool/issues/ID4AVC)
* 日志带 `[请求ID]` 前缀和耗时，Form/Multipart/对象入参能正常打印[issuesIB4D7L](https://gitee.com/yunkss/ef-tool/issues/IB4D7L)[issuesIB0OVL](https://gitee.com/yunkss/ef-tool/issues/IB0OVL)
* Loading 文案支持 `ResourceStr`（可传 `$r()` 做多语言）

### 🐞Bug修复

* 业务码拦截器匹配不到数字/布尔类型的 code，支持 `a.b` 路径[issuesIBWAWF](https://gitee.com/yunkss/ef-tool/issues/IBWAWF)
* `buildRequest` 的 content 默认空字符串导致 SSL 报错[issuesIBKNZ6](https://gitee.com/yunkss/ef-tool/issues/IBKNZ6)
* 重复调用 `builder()` 重复添加拦截器[issuesIBDO4E](https://gitee.com/yunkss/ef-tool/issues/IBDO4E)
* 单个请求设 `loading:false` 不生效；并发时 Loading 关不掉[issuesID4Z2A](https://gitee.com/yunkss/ef-tool/issues/ID4Z2A)
* `post` 加 `isParams` 后请求体丢失[issuesIB8T89](https://gitee.com/yunkss/ef-tool/issues/IB8T89)
* `postMultipartForm` 的 content-type 错误[issuesIBZS8M](https://gitee.com/yunkss/ef-tool/issues/IBZS8M)
* 下载时目录已存在报错[issuesIBIVGC](https://gitee.com/yunkss/ef-tool/issues/IBIVGC)[issuesICTZ9R](https://gitee.com/yunkss/ef-tool/issues/ICTZ9R)
* 全局进度回调覆盖超时配置、文件大小为 0 时进度为 NaN

## [v1.0.12] 2025-07

### 🐞Bug修复

* 优化某些情况请求入参非JSON字符串时判断错误情况[issuesICLZA4](https://gitee.com/yunkss/ef-tool/issues/ICLZA4)

## [v1.0.11] 2025-07

### 🐞Bug修复

* 优化post请求中的param类型判断[issuesICLZA4](https://gitee.com/yunkss/ef-tool/issues/ICLZA4)

## [v1.0.10] 2025-07

### 🐞Bug修复

* 根据插件市场要求优化

## [v1.0.9] 2025-07

### 🐣新特性

* 新增putForm请求方式[issuesIBRM39](https://gitee.com/yunkss/ef-tool/issues/IBRM39)

### 🐞Bug修复

* 优化响应非json或字符串时解析异常问题
* 添加插件市场唯一编码
* 优化SSL peer certificate or SSH remote key was not
  OK问题[issuesIBKNZ6](https://gitee.com/yunkss/ef-tool/issues/IBKNZ6)

## [v1.0.8] 2024-11

### 🐣新特性

* 新增支持自定义Loading[issuesIB2P5J](https://gitee.com/yunkss/ef-tool/issues/IB2P5J)
* 新增系统以及自定义编码共存拦截器

### 🐞Bug修复

* 修复方法内的Loading参数优先级[issuesIB3PAS](https://gitee.com/yunkss/ef-tool/issues/IB3PAS)

## [v1.0.7] 2024-11

### 🐞Bug修复

* 修复Loading弹框失效问题

## [v1.0.6] 2024-10

### 🐣新特性

* 新增上传文件支持断点续传

### 🐞Bug修复

* 优化全局弹框透明背景色可自定义配置[issuesIARAM8](https://gitee.com/yunkss/ef-tool/issues/IARAM8)
* 优化get方法支持record方式入参
* 优化全局Loading支持开关[issuesIAZAT7](https://gitee.com/yunkss/ef-tool/issues/IAZAT7)
* 优化单个方法支持临时启用或关闭Loading[issuesIAZAT7](https://gitee.com/yunkss/ef-tool/issues/IAZAT7)

## [v1.0.5] 2024-09

### 🐞Bug修复

* 优化拦截器异常后提示内容[issuesIASVO3](https://gitee.com/yunkss/ef-tool/issues/IASVO3)

## [v1.0.4] 2024-09

### 🐞Bug修复

* 优化enableLogInterceptor支持入参开关日志打印[issuesIAS3WI](https://gitee.com/yunkss/ef-tool/issues/IAS3WI)

## [v1.0.3] 2024-08

### 🐞Bug修复

* 优化请求中使用as转换导致调用泛型方法报错
* 优化Loading的content设置空不生效问题[issuesIANKDF](https://gitee.com/yunkss/ef-tool/issues/IANKDF)
* 优化delete支持body传参[issuesIANBVZ](https://gitee.com/yunkss/ef-tool/issues/IANBVZ)

## [v1.0.2] 2024-08

### 🐣新特性

* 新增DNS相关配置
* 新增postMultipartForm方法，可实现附件和表单字段提交

### 🐞Bug修复

* 优化单个请求支持重新设置baseURL
* 去除efRcpConfig中的baseURL参数
* 优化入参为特殊类型时报错为[issuesIAMATB](https://gitee.com/yunkss/ef-tool/issues/IAMATB)
* 完善文档中的demo

## [v1.0.1] 2024-08

### 🐣新特性

* 新增EfRcpResponse对象统一返回结果与异常
* 新增业务code监听事件

### 🐞Bug修复

* 优化post请求但是入参需要拼接url的特殊请求

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 暂无