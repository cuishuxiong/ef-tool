# <center>ef_secure</center>

# <center>V1.0.0(API18)</center>

--------------------------------------------------------------------------------

## 📚简介

`ef_secure`是`eftool`的国密安全通信包.一行配置给`ef_rcp`的请求加上**国密应用层加密通道**:

* SM2握手下发SM4会话密钥,请求体/响应体SM4加密(默认GCM,可选CBC)
* 每个请求带timestamp+nonce+HMAC-SM3签名,服务端校验签名、时间窗口,拒绝重复nonce(防篡改、防重放)
* 响应同样加密+签名,客户端自动验签解密,业务代码拿到的就是明文
* 会话密钥到期、服务端重启后自动重新握手
* 配套Java服务端(Spring Boot + BouncyCastle),一个Filter搞定,Controller不用改

另外封装了**国密HTTPS(TLCP)** 请求`EfTlcp.request`(需API20+)。

> 任何HTTP/HTTPS上都能用,不依赖服务端国密证书;已在平板真机(API26)和Java服务端联调通过。

> 你可以引入使用，也可以**拷贝**和修改使用，如需分享扩展
> ### **希望可以注明原出处即可**
> 也希望能把bug及时反馈回来。

## 🛠️包含组件

| 模块                  | 介绍                                                  |
|---------------------|-----------------------------------------------------|
| EfSecure            | 加密通道入口,`EfSecure.interceptor(options)`创建拦截器          |
| EfSecureInterceptor | 加密通道拦截器,可调用`info()`查看会话、`reset()`清除会话              |
| efSecureConfig      | 所有配置项命名空间(secureOptions、tlcpOptions等)                |
| EfTlcp              | 国密HTTPS(TLCP)请求,返回结构与EfRcpResponse一致                 |
| SecureCipher        | 通道使用的国密运算(SM4-GCM/CBC、HMAC-SM3、SM3、公钥格式转换),也可单独使用 |
| SecureConst         | 协议常量和错误码                                            |

## 📦安装

### 🍊ohpm

* 执行安装命令

```
ohpm install @yunkss/ef_secure
```

* 特殊说明

> ef_secure依赖ef_core 2.0.0、ef_crypto 2.0.0、ef_rcp 2.1.0,会自动下载,无需单独安装
> 最低兼容API18;TLCP需要API20(HarmonyOS 6.0)及以上
> 使用前需在UIAbility中初始化EfContext(见ef_core)

## 📦使用

### 1.服务端:启动Java服务端(或把它接到你自己的项目)

服务端代码在仓库 [tools/ef-secure-java](https://gitee.com/yunkss/ef-tool/tree/master/tools/ef-secure-java)

```
cd tools/ef-secure-java
mvn spring-boot:run
```

启动日志会打印服务端SM2公钥,复制下来给App用:

```
[ef_secure] SM2公钥(填到App的 EfSecure.interceptor 的 serverPubKey): 04xxxxxxxx...(130位)
```

> 接到自己的Spring Boot项目:复制`core`和`web`两个包,加上BouncyCastle依赖,配置`ef.secure.private-key`即可,详见服务端README

### 2.App:EntryAbility中配置一次

```
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { EfContext } from '@yunkss/ef_core';
import { efRcp } from '@yunkss/ef_rcp';
import { EfSecure } from '@yunkss/ef_secure';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    EfContext.initByWindowStage(windowStage);
    efRcp.setBaseURL('https://api.xxx.com')
      .addCustomInterceptors([
        EfSecure.interceptor({
          //服务端SM2公钥,直接粘贴服务端打印的那串
          serverPubKey: '04xxxxxxxx...'
        })
      ])
      .create();
    windowStage.loadContent('pages/Index');
  }
}
```

### 3.业务代码不用改

```
import { efRcpClientApi } from '@yunkss/ef_rcp';

const res = await efRcpClientApi.post<UserDTO>({ url: '/api/user/save', query: { name: '张三' } });
if (res.error) {
  console.error(res.error.message);   //中文错误说明
} else {
  console.info(JSON.stringify(res.data));   //已经是解密后的明文
}
```

抓包看到的请求体和响应体都是密文,请求头多了`X-Ef-Session/X-Ef-Timestamp/X-Ef-Nonce/X-Ef-Sign`。

### 4.完整配置项 efSecureConfig.secureOptions

| 参数           | 必填 | 默认值                 | 说明                                                                          |
|--------------|----|---------------------|-----------------------------------------------------------------------------|
| serverPubKey | 是  | -                   | 服务端SM2公钥。支持04开头130位16进制、不带04的128位16进制、3059开头的16进制/base64、PEM,直接粘贴即可          |
| handshakeUrl | 否  | `/secure/handshake` | 握手地址。相对地址拼在当前请求的`协议://域名:端口`后;服务有上下文路径时写完整路径,如`/app/secure/handshake`,也可写绝对地址 |
| mode         | 否  | `SM4-GCM`           | `SM4-GCM`(推荐,自带完整性校验) / `SM4-CBC`                                          |
| ttl          | 否  | 30分钟                | 会话有效期(毫秒),实际取它与服务端`session-ttl`中较小的;到期自动重新握手                             |
| excludes     | 否  | `[]`                | 不加密的路径前缀,如`['/public/', '/login']`;握手地址自动排除                                |
| strict       | 否  | `true`              | 严格模式:2xx响应必须是加密且签名正确的,防止响应被降级为明文                                         |
| debug        | 否  | `false`             | 打印调试日志(hilog tag `ef_secure`,不打印密钥)                                       |
| onTrace      | 否  | 不设置(关闭)            | 调试回调,每一步(握手/加密请求/解密响应/服务端拒绝/重新握手)回调一次,能拿到实际发出的密文报文和签名;**含业务明文,生产环境不要设置** |

```
import { efRcp } from '@yunkss/ef_rcp';
import { EfSecure } from '@yunkss/ef_secure';

//保留拦截器实例,便于查看会话和清除会话
export const secure = EfSecure.interceptor({
  serverPubKey: '04xxxxxxxx...',
  handshakeUrl: '/secure/handshake',
  mode: 'SM4-GCM',
  ttl: 30 * 60 * 1000,
  excludes: ['/public/', '/login'],
  debug: true
});
efRcp.setBaseURL('https://api.xxx.com').addCustomInterceptors([secure]).create();

//查看会话(不含密钥):sessionId、mode、expireAt、handshakeCount、timeOffset
console.info(JSON.stringify(secure.info()));
//退出登录/切换服务端时清除会话,下次请求自动重新握手
secure.reset();
```

> 多个服务端用不同公钥:用`EfRcp.newInstance()`为每个服务端创建独立实例,各自添加拦截器

### 4.1 调试回调 onTrace(演示/联调用,默认关闭)

想看"实际发出去的是什么",设置`onTrace`即可。demo应用的`entry/src/main/ets/pages/SecurePage.ets`就是用它把握手、密文报文、服务端拒绝原因显示到页面上的。

```
import { EfSecure, efSecureConfig } from '@yunkss/ef_secure';

const secure = EfSecure.interceptor({
  serverPubKey: '04xxxxxxxx...',
  onTrace: (trace: efSecureConfig.secureTrace) => {
    //trace.stage: handshake / request / response / reject / retry
    //trace.fields: 不同阶段字段不同,如 request 阶段有 body(密文)、timestamp、nonce、sign、signStr
    console.info(`${trace.stage} ${trace.title} ${trace.url} ${JSON.stringify(trace.fields)}`);
  }
});
```

| stage     | 时机            | fields                                                          |
|-----------|---------------|-----------------------------------------------------------------|
| handshake | SM2握手成功       | key(SM2加密后的会话密钥)、nonce、sessionId、expiresIn、serverTime、mode     |
| request   | 请求已加密签名并发出    | method、plain(业务明文)、body(密文)、sessionId、timestamp、nonce、sign、signStr |
| response  | 响应验签通过并解密     | status、body(返回的密文)、timestamp、nonce、sign、plain(解密后的明文)          |
| reject    | 服务端拒绝(篡改/重放等) | status、error(如EF_BAD_SIGN/EF_REPLAY)、msg(中文原因)                    |
| retry     | 服务端会话失效,自动重握手 | status、error(EF_SESSION_INVALID)、msg                            |

> 回调不包含会话密钥;回调里抛出的异常会被忽略,不影响请求

### 5.支持的请求类型

| 请求                                    | 是否加密                              |
|---------------------------------------|-----------------------------------|
| post / put / patch / delete(JSON请求体)   | ✅ 请求体加密,原content-type由服务端还原        |
| postForm / putForm / deleteForm(普通表单) | ✅ 服务端还原为表单,`@RequestParam`可直接取     |
| get(URL参数)                            | URL参数**不加密但参与签名**(防篡改),敏感数据请放请求体 |
| 所有响应                                  | ✅ 加密+签名,业务异常(500)、404也是加密返回       |
| 文件上传(multipart)、下载                    | ❌ 暂不支持,请把地址加入`excludes`,否则返回13002错误 |

### 6.错误码

所有错误都放在`res.error`里,`message`是中文说明,不会抛异常。

| code | 含义                    | 怎么办                                     |
|------|-----------------------|-----------------------------------------|
| 13001 | serverPubKey格式不正确     | 粘贴服务端启动时打印的04开头130位公钥                   |
| 13002 | 请求体类型不支持加密(文件上传等)     | 把该地址加入excludes                          |
| 13003 | 握手失败                  | 检查handshakeUrl能否访问、公钥是否和服务端私钥匹配          |
| 13004 | 响应验签失败                | 响应在传输中被篡改,已丢弃                           |
| 13005 | 2xx响应未加密(严格模式)        | 确认服务端Filter已拦截该地址,或把地址加入excludes         |
| 13006 | 加解密异常                 | 确认客户端与服务端mode一致                         |
| 400/401/403 | 服务端拒绝,message为服务端中文原因 | 403签名错误=被篡改;403重放=nonce重复;403时间戳=检查设备时间 |
| 13010 | TLCP:系统低于API20         | 升级系统,或改用EfSecure加密通道                    |
| 13011 | TLCP:参数或证书文件错误         | 按message提示检查证书路径                        |

> 服务端返回401(会话失效,如服务端重启)时会**自动重新握手并重试一次**,业务无感知

### 7.国密HTTPS(TLCP)请求 EfTlcp

rcp不支持TLCP,所以单独提供了请求方法,基于`@ohos.net.http`的`sslType: 'TLCP'`,需要API20及以上和支持TLCP的服务端(国密SM2签名+加密双证书)。

```
import { http } from '@kit.NetworkKit';
import { EfTlcp } from '@yunkss/ef_secure';

//证书放在 entry/src/main/resources/rawfile/tlcp/ 下,先复制到应用沙箱
const caPath = EfTlcp.prepareCert('tlcp/ca.crt');

const res = await EfTlcp.request<Object>({
  url: 'https://gm.xxx.com/api/hello',
  method: http.RequestMethod.POST,
  data: { name: '张三' },
  caPath: caPath,
  clientCert: { certPath: EfTlcp.prepareCert('tlcp/client_sign.crt'), keyPath: EfTlcp.prepareCert('tlcp/client_sign.key') },
  clientEncCert: { certPath: EfTlcp.prepareCert('tlcp/client_enc.crt'), keyPath: EfTlcp.prepareCert('tlcp/client_enc.key') }
});
if (res.error) {
  console.error(res.error.message);
}
```

| 参数                     | 必填 | 说明                                |
|------------------------|----|-----------------------------------|
| url                    | 是  | https开头的完整地址                      |
| caPath                 | 是  | 签发服务端证书的CA根证书沙箱路径                 |
| clientCert             | 是  | 客户端签名证书`{certPath, keyPath, keyPassword?}` |
| clientEncCert          | 是  | 客户端加密证书,格式同上                      |
| method                 | 否  | 默认GET                             |
| headers / data         | 否  | 请求头/请求体,对象自动转JSON                 |
| connectTimeout / readTimeout | 否 | 默认10000 / 20000毫秒                 |

* `EfTlcp.isSupported()`:当前设备是否支持TLCP
* 证书私钥不要提交到Git;正式环境的国密证书需要向CA机构申请

### 8.ArkTS ↔ Java 国密对照表

同一份明文和密钥,ArkTS(ef_crypto/ef_secure)和Java(BouncyCastle 1.76)结果完全一致。
数据来自`tools/ef-secure-java`的`SecureCryptoTest`,App端DevVerify页的`secure回归`在真机上逐项比对通过。

明文:`eftool国密对照 SM2/SM3/SM4 ✓`(UTF-8),SM4密钥:`0123456789abcdeffedcba9876543210`,IV:`00112233445566778899aabbccddeeff`

| 算法 | ArkTS | Java(BouncyCastle) | 结果 |
|----|-------|-------------------|----|
| SM3 | `SecureCipher.sm3(text)` / `SM3Sync.digest(text,'hex')` | `SM3Digest` | `55ac1eb663f8f2323d39a9f943c10728c593de40037353ef9da29f3260416e32` |
| HMAC-SM3 | `SecureCipher.hmacSM3(key, text)` | `new HMac(new SM3Digest())` | `13e35f8a543ecb7ffa4d69273f98111197c7dced41ecd442db9d9683c932b408` |
| SM4-ECB | `SM4Sync.encodeECB(text, keyHex, 'hex', 'hex')` | `SM4/ECB/PKCS7Padding` | `13bffcb30096e881b15a0abd4a74f3bf5bd4f6a9d36a13802e9e1dafe6aa5e9c2946569cd7c92015ed779b839f24d343` |
| SM4-CBC | `SM4Sync.encodeCBC(text, keyHex, ivHex, 'hex', 'hex')` | `SM4/CBC/PKCS7Padding` | `853de093a8b32a1e76e87a6562d5c465bcc11f389bdef078298d11215c48063b0cdbe95aa568eaa70e67764c4e0826ff` |
| SM4-GCM | `SecureCipher.sm4Decrypt('SM4-GCM', key, data)` | `SM4/GCM/NoPadding`,tag 128位 | 格式`IV(12)‖密文‖tag(16)`,Java加密→ArkTS解密一致 |
| SM2 | `SM2Sync.decode(c, pri, 'hex', 'hex', true)` / `SM2Sync.encode(.., true)` | `SM2Engine(Mode.C1C3C2)` | 格式`C1C3C2`且04开头,Java加密→ArkTS解密一致 |
| 标准向量 | SM3("abc") | GB/T 32905 | `66c7f0f462eeedd9d1f2d46bdc10e4e24167c4875cf2f7a2297da02b8f4ba8e0` |

**和Java结果对不上?** 最常见的原因:

1. SM2密文格式:BouncyCastle默认`C1C2C3`,鸿蒙原生是ASN.1;两边统一用`C1C3C2`(`SM2Engine.Mode.C1C3C2`,ArkTS传`isC1C3C2=true`)
2. 公钥格式:Java常用04开头130位16进制,ArkTS用`SM2Sync.convertSM2PubKey`或`SecureCipher.normalizeSM2PubKey`转换
3. SM4填充:鸿蒙`PKCS7`对应Java`PKCS7Padding`(16字节分组时与`PKCS5Padding`相同)
4. 编码:明文统一UTF-8,密钥/IV注意是16进制还是普通字符串
5. HMAC-SM3要用**同一个密钥**:ef_crypto 2.0.0的`SM3Sync.hmac`每次随机生成密钥,不能用于和Java比对,请用`SecureCipher.hmacSM3`

### 9.协议说明

报文格式、签名串拼接方式见 [ef_secure加密通道协议](https://gitee.com/yunkss/ef-tool/blob/master/docs/ef_secure加密通道协议.md),可据此实现其他语言的服务端。

### 10.安全提示

* 服务端SM2私钥只放服务端(环境变量/配置中心),**不要提交到Git,不要放进App**
* 公钥建议内置在App中;Java示例中的`/public/demo/**`演示接口生产环境必须关闭(`ef.secure.demo-enabled=false`)
* 本通道是应用层加密,建议仍然走HTTPS;它解决的是抓包、中间人篡改、重放和"等保/密评要求国密算法"的问题
* 多实例部署时,服务端会话和nonce要放到共享存储(实现`SecureSessionStore`接口,如Redis)

## [eftool](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Feftool)工具类ohpm地址

## star `ef_secure` 希望您可以动一动小手点点小⭐⭐

## 👴希望大家如有好的需求踊跃提交,如有问题请前往gitee提交issue，我闲暇时间会扩充与修复优化
