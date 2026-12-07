# Changelog

## [v1.0.1] 2026-12

### 🐞功能优化

* 依赖的ef_rcp升级为2.1.1,与eftool 3.1.2保持一致,避免同时安装时ef_rcp版本冲突

## [v1.0.0] 2026-12

### 🐣新特性(API18)

* 首个版本,最低兼容API18(5.1.0),使用API26编译,依赖ef_core 2.0.0、ef_crypto 2.0.0、ef_rcp 2.1.0
* 新增EfSecure.interceptor国密应用层加密通道:SM2握手下发会话密钥,请求/响应体SM4加密(默认GCM,可选CBC),timestamp+nonce+HMAC-SM3签名,服务端防篡改防重放
* 作为ef_rcp自定义拦截器一行接入,业务代码不用改;支持excludes排除路径,会话到期或服务端会话失效自动重新握手,并发请求只握手一次
* 服务端时间自动校正,签名时间戳不受设备时间不准影响
* 新增EfTlcp.request国密HTTPS(TLCP)请求,封装@ohos.net.http的sslType:'TLCP'(需API20+,低版本返回中文错误),EfTlcp.prepareCert把rawfile证书复制到沙箱
* 配套Java服务端tools/ef-secure-java(Spring Boot + BouncyCastle 1.76),一个Filter自动解密/验签/防重放/加密响应
* 所有错误都以EfRcpResponse.error返回中文说明,不抛异常
* 新增onTrace调试回调(默认关闭),可拿到握手、实际发出的密文报文、服务端拒绝原因,用于演示和联调
