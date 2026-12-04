# Changelog

## [v1.0.0] 2026-12

### 🐣新特性(API18)

* 首个版本,基于@ohos.net.webSocket封装,最低兼容API18,使用API26编译
* EfSocket.create({ url })一行创建,connect()即可使用,默认开启心跳、断线重连、离线队列
* 心跳保活:API21及以上使用系统pingInterval/pongTimeout,API18~20由库发送应用层心跳,超时判定断线
* 断线自动重连:指数退避,可设最大次数和最大间隔,网络恢复立即重连,主动close后不再重连
* 离线消息队列:断线期间发送的消息先缓存,重连后按顺序补发,长度可配置
* 自动区分文本和二进制,JSON自动解析,按type字段分发on('chat', cb)
* 连接状态connecting/open/reconnecting/closed可订阅,运行日志(心跳收发、重连次数与等待时长、离线补发)可通过onLog订阅
* 支持请求头、token(请求头或url参数)、子协议、CA证书、客户端证书、代理
* 多连接按名字区分,EfSocket.get(name)获取,EfSocket.closeAll()全部关闭
* 前后台切换策略:进入后台保持或断开,回到前台自动恢复
* 返回统一结果对象EfSocketResponse,不抛异常,错误信息为中文并说明如何处理
