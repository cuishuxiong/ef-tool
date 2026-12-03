# Changelog

## [v2.0.0] 2026-12

### ⚠️升级须知

* 最低兼容 API 18（5.1.0(18)），使用 API 26 编译和真机验证；还在 API 12～17 的项目请继续使用 1.x 版本
* 子包之间改为精确版本依赖（统一 2.0.0），解决和 eftool 之间的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)

### ⚠️破坏性改动

* 错误码：有响应时为 HTTP 状态码，没有响应时为系统网络错误码（如 2300007 无法连接服务器）；新增 `data`（服务端响应体）和 `axiosCode` 字段[issuesIBF46L](https://gitee.com/yunkss/ef-tool/issues/IBF46L)
* 公共请求头和请求头同名时，以请求头为准（1.x 是公共头覆盖请求头）

### 🐣新特性

* `efAxiosParams.headersProvider`：动态公共请求头，每次请求时调用；单个请求设 `ignoreCommonHeaders: true` 可关闭公共头[issuesICTE5E](https://gitee.com/yunkss/ef-tool/issues/ICTE5E)
* `efAxiosParams.responseHandler`：响应解密后统一预处理，返回值替换 data[issuesIAUKF9](https://gitee.com/yunkss/ef-tool/issues/IAUKF9)
* README 补充响应拦截器示例[issuesIJNBPX](https://gitee.com/yunkss/ef-tool/issues/IJNBPX)
* Loading 文案支持 `ResourceStr`

### 🐞Bug修复

* 并发请求时 Loading 计数变负数关不掉[issuesIBVT5M](https://gitee.com/yunkss/ef-tool/issues/IBVT5M)
* 下载时目录已存在报错
* 平板上子窗口 Loading 铺满整屏

## [v1.0.6] 2025-07

### 🐞Bug修复

* 根据插件市场优化code

## [v1.0.5] 2024-09

### 🐞Bug修复

* 优化请求中使用as转换导致调用泛型方法报错,以及状态变量刷新UI问题

## [v1.0.4] 2024-09

### 🐞Bug修复

* 优化upload上传文件同时支持表单信息[issuesIASJA8](https://gitee.com/yunkss/ef-tool/issues/IASJA8)

## [v1.0.3] 2024-08

### 🐞Bug修复

* 优化支持多baseURL和设置公共请求头[感谢coffey的pull Request](https://gitee.com/coffey)

## [v1.0.2] 2024-08

### 🐞Bug修复

* 完善开源协议,添加NOTICE

## [v1.0.1] 2024-08

### 🐞Bug修复

* 修复全局loading在并发请求时报错导致无法关闭问题

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 暂无