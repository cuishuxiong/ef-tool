# ef_secure 加密通道协议 v1

> 客户端实现:`ef_secure/src/main/ets/secure/EfSecureInterceptor.ets`
> 服务端实现:`tools/ef-secure-java/src/main/java/com/yunkss/efsecure/web/EfSecureFilter.java`
> 按本文档可以实现其他语言的服务端(Go/Node/PHP 等)。

## 一、算法与编码

| 用途 | 算法 | 格式 |
|---|---|---|
| 握手下发会话密钥 | SM2 公钥加密 | C1C3C2,04 开头,小写 16 进制 |
| 请求体/响应体加密 | SM4-GCM(默认) | `IV(12字节) ‖ 密文 ‖ authTag(16字节)`,整体 Base64 |
| | SM4-CBC(可选) | `IV(16字节) ‖ 密文(PKCS7填充)`,整体 Base64 |
| 签名 | HMAC-SM3 | 小写 16 进制(64 位) |
| 文本编码 | UTF-8 | 签名串、明文都按 UTF-8 |

- 每次加密都使用新的随机 IV。
- nonce:16 字节随机数的小写 16 进制(32 位)。
- 时间戳:毫秒,十进制字符串。

## 二、会话密钥

客户端每次握手生成 32 字节随机数 `secret`:

- `encKey = secret[0..16)`:SM4 密钥
- `macKey = secret[16..32)`:HMAC-SM3 密钥

## 三、握手

**请求**:`POST {handshakeUrl}`(默认 `/secure/handshake`),`content-type: application/json`,明文:

```json
{
  "v": "1",
  "mode": "SM4-GCM",
  "key": "04....",
  "nonce": "32位16进制"
}
```

- `key` = SM2_C1C3C2_Encrypt(服务端公钥, hex(secret)),即加密的是 64 个字符的 16 进制字符串。
- `mode`:`SM4-GCM` 或 `SM4-CBC`,本会话后续请求和响应都用这个模式。

**服务端处理**:

1. SM2 私钥解密 `key` → 16 进制字符串 → 32 字节,失败返回 400 `EF_HANDSHAKE`。
2. `nonce` 去重(同一握手 nonce 不能重复使用),重复返回 403 `EF_REPLAY`。
3. 生成 `sessionId`(16 字节随机数的 16 进制),保存 `{encKey, macKey, mode, expireAt}`。

**响应**:200,明文 JSON:

```json
{
  "code": 0,
  "msg": "ok",
  "sessionId": "32位16进制",
  "expiresIn": 1800,
  "serverTime": 1764800000000,
  "sign": "HMAC-SM3(macKey, 握手签名串)"
}
```

握手签名串(`\n` 为换行符 LF):

```
sessionId \n expiresIn \n serverTime \n 请求中的nonce
```

客户端必须校验 `sign`:只有持有 SM2 私钥的服务端才能解出 `macKey`,签名正确即证明对方是真服务端(防中间人)。

客户端用 `serverTime - 本机时间` 作为时间差,之后的请求时间戳都加上这个差值,避免设备时间不准被服务端拒绝。
会话本地有效期 = min(客户端 ttl, expiresIn 秒),提前 min(10 秒, 有效期/10) 视为过期。

## 四、业务请求

**请求头**:

| 请求头 | 值 |
|---|---|
| `X-Ef-Session` | sessionId |
| `X-Ef-Timestamp` | 毫秒时间戳(已按服务端时间校正) |
| `X-Ef-Nonce` | 32 位 16 进制随机数 |
| `X-Ef-Sign` | HMAC-SM3(macKey, 请求签名串) |
| `X-Ef-Content-Type` | 原始 content-type(有请求体时),如 `application/json`、`application/x-www-form-urlencoded` |
| `content-type` | 有请求体时为 `text/plain;charset=utf-8` |

**请求体**:`Base64(SM4加密(encKey, 原始请求体字节))`;没有请求体(如 GET)时为空。

**请求签名串**:

```
METHOD \n PATH_AND_QUERY \n TIMESTAMP \n NONCE \n SESSION_ID \n BODY_BASE64
```

- `METHOD`:大写,如 `POST`。
- `PATH_AND_QUERY`:服务端看到的路径(含上下文路径)+ 原样的查询串,例如 `/api/user/7?name=%E5%BC%A0%E4%B8%89`;没有查询串时不带 `?`。Java 中为 `getRequestURI() + "?" + getQueryString()`。
- `BODY_BASE64`:请求体密文,无请求体时为空字符串(签名串以 `\n` 结尾)。
- URL 查询参数不加密,但参与签名,不能被篡改;敏感数据请放请求体。

**服务端校验顺序**(任何一步失败都返回明文 JSON `{"code":状态码,"error":"错误类型","msg":"中文原因"}`,并带响应头 `X-Ef-Error`):

| 步骤 | 失败时 |
|---|---|
| 1. 四个协议头齐全 | 400 `EF_BAD_REQUEST` |
| 2. 会话存在且未过期 | 401 `EF_SESSION_INVALID`(客户端会自动重新握手并重试一次) |
| 3. \|服务端时间 − 时间戳\| ≤ 时间窗口(默认 300 秒) | 403 `EF_TIMESTAMP` |
| 4. 签名正确(固定耗时比较) | 403 `EF_BAD_SIGN` |
| 5. `sessionId:nonce` 在 2 倍时间窗口内首次出现 | 403 `EF_REPLAY` |
| 6. SM4 解密成功 | 400 `EF_DECRYPT` |

先验签再登记 nonce,攻击者无法用伪造请求占用 nonce。
校验通过后,把请求体替换为明文、content-type 还原为 `X-Ef-Content-Type`,再交给业务处理。

## 五、业务响应

服务端对业务返回的**所有**响应(包括 500 异常、404)加密:

**响应头**:

| 响应头 | 值 |
|---|---|
| `X-Ef-Encrypted` | `1` |
| `X-Ef-Timestamp` | 服务端毫秒时间戳 |
| `X-Ef-Nonce` | 服务端生成的 32 位 16 进制随机数 |
| `X-Ef-Sign` | HMAC-SM3(macKey, 响应签名串) |
| `X-Ef-Content-Type` | 业务原始 content-type |
| `content-type` | `text/plain;charset=utf-8` |

**响应体**:`Base64(SM4加密(encKey, 原始响应体字节))`;原始响应体为空时为空。HTTP 状态码保持业务原值。

**响应签名串**:

```
STATUS \n TIMESTAMP \n NONCE \n 请求的NONCE \n SESSION_ID \n BODY_BASE64
```

签名带上**请求的 nonce**,把响应和请求绑定,防止攻击者拿别的响应替换。

**客户端处理**:

1. 有 `X-Ef-Error` → 服务端拒绝,返回错误(401 `EF_SESSION_INVALID` 先自动重握手重试)。
2. 没有 `X-Ef-Encrypted: 1`:2xx 在严格模式下视为错误(防降级);非 2xx 按普通错误返回。
3. 验签 → 失败返回 13004。
4. 解密 → content-type 还原为 `X-Ef-Content-Type` → 交给 `EfRcpClientApi` 正常解析。

## 六、示例(GET)

```
GET /api/user/7?name=tom
X-Ef-Session: 5f0c...(32位)
X-Ef-Timestamp: 1764800001234
X-Ef-Nonce: 9a1b...(32位)
X-Ef-Sign: HMAC-SM3(macKey, "GET\n/api/user/7?name=tom\n1764800001234\n9a1b...\n5f0c...\n")
```

## 七、安全边界

- 防:抓包看明文、中间人篡改请求/响应、重放、响应替换、伪造服务端(握手签名)。
- 不防:App 被逆向后拿到公钥伪造客户端(公钥本来就是公开的,客户端身份请用登录 token);客户端设备本身被攻破。
- 不提供前向安全(会话密钥由客户端生成并用服务端长期公钥加密),服务端私钥泄露后历史流量可被解密,请妥善保管并定期轮换私钥。
- 建议仍然在 HTTPS 上使用;需要传输层国密时用 TLCP(`EfTlcp`)。
