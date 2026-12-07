# Changelog

## [v2.0.1] 2026-12

### 🐞Bug修复

* 关闭HAR混淆,修复2.0.0版本导出的类名被混淆导致项目中无法导入使用的问题

## [v2.0.0] 2026-12

### 🐣新特性(API18)

* 最低兼容API18(5.1.0),使用API26编译,API12~17请继续使用1.x版本
* 依赖的ef_core/ef_json/ef_crypto改为精确版本2.0.0,解决与eftool的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)
* efAxiosParams新增headersProvider动态公共请求头,单个请求可设置ignoreCommonHeaders关闭公共头[issuesICTE5E](https://gitee.com/yunkss/ef-tool/issues/ICTE5E)
* efAxiosParams新增responseHandler,响应解密后统一预处理[issuesIAUKF9](https://gitee.com/yunkss/ef-tool/issues/IAUKF9)
* 文档补充自定义响应拦截器示例[issuesIJNBPX](https://gitee.com/yunkss/ef-tool/issues/IJNBPX)
* Loading文案支持ResourceStr

### 🐞Bug修复

* 优化错误码,有响应时为HTTP状态码,无响应时为系统网络错误码(如2300007),新增data和axiosCode字段(不兼容旧版本)[issuesIBF46L](https://gitee.com/yunkss/ef-tool/issues/IBF46L)
* 优化公共请求头与请求头同名时以请求头为准(不兼容旧版本)
* 优化修改EfAxiosConst.loadingTxt后全局Loading文案不生效问题
* 优化并发请求时Loading计数变负数关不掉[issuesIBVT5M](https://gitee.com/yunkss/ef-tool/issues/IBVT5M)
* 优化下载时目录已存在报错
* 优化平板上子窗口Loading铺满整屏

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