# Changelog

## [v2.1.1] 2026-12

### 🐞功能优化

* create()之后再添加拦截器(enableLogInterceptor、addCodeEvent、addBusinessCodeEvent、addSysCodeEvent、addCryptoEvent、addCustomInterceptors)或调用setConfig时,拦截器不会作用到已创建的session,现在发请求时会打印一条警告日志,提示写在create()之前或重新调用create()(公共头、cookie、baseURL、超时不受影响)

## [v2.1.0] 2026-12

### 🐣新特性(API18)

* 新增sse()流式请求,按SSE规范解析data/event/id/retry、多行data、心跳注释和[DONE],支持POST+JSON请求体、取消、空闲超时,沿用baseURL、公共头、token、日志
* 新增stream()原始流式请求,用于NDJSON、纯文本等非SSE格式的流式接口,onText自动处理被拆开的UTF-8字符
* 流式请求非2xx时走onError,error.code为HTTP状态码,error.message为服务端返回内容
* 新增EfSseMessage、EfSseParser,streamParams新增withToken控制是否携带全局token

## [v2.0.0] 2026-12

### 🐣新特性(API18)

* 最低兼容API18(5.1.0),使用API26编译,API12~17请继续使用1.x版本
* 依赖的ef_core/ef_json改为精确版本2.0.0,解决与eftool的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)
* EfRcpResponse新增statusCode,headers[issuesIBERDG](https://gitee.com/yunkss/ef-tool/issues/IBERDG)
* 新增EfRcp.newInstance()多实例,EfRcpClientApi可绑定指定实例,支持在@Concurrent子线程中请求[issuesIB0IZJ](https://gitee.com/yunkss/ef-tool/issues/IB0IZJ)[issuesICG58C](https://gitee.com/yunkss/ef-tool/issues/ICG58C)
* 请求参数新增extra,自定义拦截器中通过efRcpConfig.getExtra读取[issuesICO78J](https://gitee.com/yunkss/ef-tool/issues/ICO78J)
* 单个请求支持设置timeout,proxy,新增全局efRcp.setProxy()[issuesICYHCL](https://gitee.com/yunkss/ef-tool/issues/ICYHCL)[issuesIBNDI0](https://gitee.com/yunkss/ef-tool/issues/IBNDI0)
* 上传下载支持单个请求设置onProgress[issuesIBIY13](https://gitee.com/yunkss/ef-tool/issues/IBIY13)[issuesIBJEI0](https://gitee.com/yunkss/ef-tool/issues/IBJEI0)
* 下载新增filePath自定义保存路径,onStart回调文件大小,下载携带token,公共头,证书和Loading[issuesIC2SQ8](https://gitee.com/yunkss/ef-tool/issues/IC2SQ8)[issuesICYKZC](https://gitee.com/yunkss/ef-tool/issues/ICYKZC)[issuesIATRU9](https://gitee.com/yunkss/ef-tool/issues/IATRU9)[issuesIAW80W](https://gitee.com/yunkss/ef-tool/issues/IAW80W)[issuesIB3UBX](https://gitee.com/yunkss/ef-tool/issues/IB3UBX)
* 新增deleteForm方法[issuesIBZMWF](https://gitee.com/yunkss/ef-tool/issues/IBZMWF),requestBaseParams新增params参数
* 新增efRcp.ignoreNullParams()去除请求体中值为null的字段[issuesID4AVC](https://gitee.com/yunkss/ef-tool/issues/ID4AVC)
* 日志带请求ID和耗时,Form/Multipart/对象入参可正常打印[issuesIB4D7L](https://gitee.com/yunkss/ef-tool/issues/IB4D7L)[issuesIB0OVL](https://gitee.com/yunkss/ef-tool/issues/IB0OVL)
* Loading文案支持ResourceStr

### 🐞Bug修复

* 重写响应处理,非2xx统一返回error且error.code为HTTP状态码,false/0/null/204/文本/二进制按原样返回(不兼容旧版本)[issuesIJS9NC](https://gitee.com/yunkss/ef-tool/issues/IJS9NC)[issuesIB7M8Q](https://gitee.com/yunkss/ef-tool/issues/IB7M8Q)[issuesIB97XV](https://gitee.com/yunkss/ef-tool/issues/IB97XV)[issuesIB94PR](https://gitee.com/yunkss/ef-tool/issues/IB94PR)[issuesIB573C](https://gitee.com/yunkss/ef-tool/issues/IB573C)[issuesIBCDOY](https://gitee.com/yunkss/ef-tool/issues/IBCDOY)[issuesIAR6DL](https://gitee.com/yunkss/ef-tool/issues/IAR6DL)
* downloadFile/downloadStream去除泛型,返回EfRcpResponse<string>,data为文件保存路径(不兼容旧版本)
* URL参数自动编码(不兼容旧版本)
* 优化业务码拦截器匹配不到数字/布尔类型code问题,支持a.b路径[issuesIBWAWF](https://gitee.com/yunkss/ef-tool/issues/IBWAWF)
* 优化buildRequest的content默认空字符串导致SSL报错[issuesIBKNZ6](https://gitee.com/yunkss/ef-tool/issues/IBKNZ6)
* 优化重复调用builder()重复添加拦截器[issuesIBDO4E](https://gitee.com/yunkss/ef-tool/issues/IBDO4E)
* 优化单个请求设置loading:false不生效以及并发时Loading关不掉[issuesID4Z2A](https://gitee.com/yunkss/ef-tool/issues/ID4Z2A)
* 优化post设置isParams后请求体丢失[issuesIB8T89](https://gitee.com/yunkss/ef-tool/issues/IB8T89)
* 优化postMultipartForm的content-type错误[issuesIBZS8M](https://gitee.com/yunkss/ef-tool/issues/IBZS8M)
* 优化下载时目录已存在报错[issuesIBIVGC](https://gitee.com/yunkss/ef-tool/issues/IBIVGC)[issuesICTZ9R](https://gitee.com/yunkss/ef-tool/issues/ICTZ9R)
* 优化全局进度回调覆盖超时配置,文件大小为0时进度为NaN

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