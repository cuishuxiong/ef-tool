# ef-secure-java

`@yunkss/ef_secure` 国密加密通道的 Java 服务端(Spring Boot 2.7 + BouncyCastle 1.76,JDK 11+)。

一个 Filter 搞定:握手、请求解密、验签、时间窗口、nonce 防重放、响应加密。**Controller 不用改。**

## 快速运行

```bash
cd tools/ef-secure-java
mvn spring-boot:run
```

- 端口 18093(`src/main/resources/application.yml`)
- 第一次启动没有配置私钥时,会自动生成测试密钥保存到 `./data/ef-secure-sm2.key`(已在 .gitignore 中),并打印公钥:

```
[ef_secure] SM2公钥(填到App的 EfSecure.interceptor 的 serverPubKey): 04xxxx...
```

把这串公钥填到 App 的 `EfSecure.interceptor({ serverPubKey: '04xxxx...' })` 即可联调。

## 示例接口

| 接口 | 说明 |
|---|---|
| `POST /secure/handshake` | 握手(Filter 内置) |
| `POST /api/echo` | JSON 回显(加密) |
| `GET /api/user/{id}?name=` | GET + 路径参数 + URL 参数(加密响应) |
| `POST /api/form` | 普通表单,`@RequestParam` 直接取(加密) |
| `GET /api/error` | 业务异常,返回加密的 500 |
| `GET /public/hello` | 不加密(excludes) |
| `GET /public/demo/pubKey` | 演示:获取公钥(生产关闭) |
| `POST /public/demo/expireSessions` | 演示:清空会话,模拟服务端重启(生产关闭) |

## 接入自己的项目

1. 加依赖:

```xml
<dependency>
    <groupId>org.bouncycastle</groupId>
    <artifactId>bcprov-jdk18on</artifactId>
    <version>1.76</version>
</dependency>
```

2. 复制 `com.yunkss.efsecure.core` 和 `com.yunkss.efsecure.web` 两个包(改成你的包名也行,确保被 Spring 扫描到)。
3. 配置:

```yaml
ef:
  secure:
    handshake-path: /secure/handshake   # 握手地址(不含上下文路径)
    excludes:                           # 不加密的路径前缀(不含上下文路径)
      - /public/
      - /login
    session-ttl: 1800                   # 会话有效期(秒)
    time-window: 300                    # 时间戳允许误差(秒)
    private-key: ${EF_SECURE_PRIVATE_KEY}  # 64位16进制SM2私钥,用环境变量注入,不要提交Git
    demo-enabled: false
```

生成正式密钥对:运行一次 `SecureCrypto.generateSM2KeyPair()`(返回 `[私钥, 公钥]`),或不配置私钥启动一次,从 `data/ef-secure-sm2.key` 取出后删除该文件。

4. 多实例部署:实现 `SecureSessionStore`(如用 Redis 存会话和 nonce)并注册为 Bean,会自动替换默认的内存实现。

## 测试

```bash
mvn test
```

- `SecureCryptoTest`:GB/T 标准向量、ArkTS↔Java 对照表向量、SM2/SM4 往返和篡改
- `EfSecureFilterTest`:握手、GCM/CBC、GET/表单、篡改、重放、时间窗口、会话失效、公钥不匹配、excludes、异常/404 加密、响应替换检测

协议细节见仓库 `docs/ef_secure加密通道协议.md`。
