# TLCP(国密 HTTPS)真机测试部署方案

> 状态:**已部署、真机验证通过、已清理**(2026-12-04 06:10~06:26 UTC)。目的:验证 `EfTlcp.request`(`@ohos.net.http` 的 `sslType: 'TLCP'`)在平板 QXS-W00(API 26)上真实可用。
> 依据:3.1 方案第六节第 4 条“TLCP 必须真机验证”。
> 只读检查时间:2026-12-04(`ssh nameo-home`,只执行了查看命令,未创建/拉取/写入任何东西)。

## 一、服务器现状(只读检查结果)

| 项目 | 结果 |
|---|---|
| 主机 | R720 `nameo`,192.168.1.66,Ubuntu 24.04 x86_64,40 核 |
| 内存 | 共 15G,可用约 8.4G |
| 磁盘 | `/` 10T,已用 5% |
| Docker | 29.6.1,overlayfs,data-root `/opt/nameo-data/docker`,镜像加速 `docker.m.daocloud.io` |
| 本地已有基础镜像 | `alpine:3.20`(**直接用它,不需要拉新镜像**) |
| 外网 | Docker Hub 直连不通(有加速器);GitHub、alpine 官方源、阿里云 alpine 源均可访问 |
| 端口 | `24440~24449` 均空闲(`ss -ltn`) |
| 目录 | `~/eftool-tlcp` 不存在 |
| 已有容器 | prometheus/grafana/otel/tempo/alertmanager、aladdin-live-poc-*、nameo-hermes-studio、nameo-mineru(**全部不碰**) |

## 二、方案

用 **铜锁 Tongsuo 8.4.0**(蚂蚁开源、支持 GB/T 38636 TLCP 的 OpenSSL 分支)在容器内编译,用它的 `s_server` 起 TLCP 服务,并用它自建测试 CA、签发 SM2 双证书。不用 nginx(编译和配置都更重),`s_server -WWW` 已足够返回 HTTP 响应给 `EfTlcp.request` 验证。

| 端口 | 用途 |
|---|---|
| 24443 | TLCP **双向认证**(服务端要求客户端签名+加密证书,对应 HarmonyOS 必填的 clientCert/clientEncCert) |
| 24444 | TLCP 单向认证(不校验客户端证书,出问题时用来区分是服务端证书问题还是客户端证书问题) |

### 目录(全部在 `~/eftool-tlcp`,与其他项目隔离)

```
~/eftool-tlcp/
├── Dockerfile          # 基于本地 alpine:3.20 编译 Tongsuo
├── gen-certs.sh        # 生成测试 CA 和双证书
├── start.sh / stop.sh  # 启停两个容器
├── certs/              # 证书和私钥(仅测试用,不进 Git)
└── www/hello.json      # s_server -WWW 返回的内容
```

### 1. 构建镜像(只用本地 alpine:3.20,不 pull)

```dockerfile
FROM alpine:3.20
RUN sed -i 's#dl-cdn.alpinelinux.org#mirrors.aliyun.com#' /etc/apk/repositories \
 && apk add --no-cache build-base perl linux-headers wget \
 && wget -qO /tmp/t.tgz https://github.com/Tongsuo-Project/Tongsuo/archive/refs/tags/8.4.0.tar.gz \
 && tar xzf /tmp/t.tgz -C /tmp && cd /tmp/Tongsuo-8.4.0 \
 && ./config --prefix=/opt/tongsuo enable-ntls no-shared && make -j8 && make install_sw \
 && rm -rf /tmp/* && apk del build-base perl linux-headers
ENV PATH=/opt/tongsuo/bin:$PATH
WORKDIR /www
```

```bash
cd ~/eftool-tlcp && docker build --pull=false -t eftool-tlcp:1.0 .
```

- `--pull=false` 保证只用本地 `alpine:3.20`;编译限 `-j8`,约 3~5 分钟,镜像约 30MB。
- Tongsuo 8.4 起命令名为 `tongsuo`(兼容 `openssl` 子命令),以实际编译结果为准。

### 2. 自建测试 CA 和 SM2 双证书(一次性容器,`--rm`)

```bash
docker run --rm --memory 256m -v ~/eftool-tlcp/certs:/certs -w /certs eftool-tlcp:1.0 sh /certs/../gen-certs.sh
```

`gen-certs.sh` 要点(所有 key 都是 SM2,签名算法 SM3withSM2):

| 证书 | 用途 | KeyUsage | 其他扩展 |
|---|---|---|---|
| `ca.crt/ca.key` | 测试根 CA,有效期 2 年 | keyCertSign, cRLSign | BasicConstraints CA:TRUE, SKI |
| `server_sign.crt/key` | 服务端签名证书 | digitalSignature | CA:FALSE, SKI, AKI, SAN `IP:192.168.1.66` |
| `server_enc.crt/key` | 服务端加密证书 | keyEncipherment, dataEncipherment, keyAgreement | 同上 |
| `client_sign.crt/key` | 客户端(平板)签名证书 | digitalSignature | CA:FALSE, SKI, AKI |
| `client_enc.crt/key` | 客户端(平板)加密证书 | keyEncipherment, dataEncipherment, keyAgreement | CA:FALSE, SKI, AKI |

- 主题字段只用英文(PrintableString/UTF8String),扩展只用 BasicConstraints、KeyUsage、SKI、AKI、SAN——这是 `js-apis-http.md` 中 SslType 说明列出的 TLCP 证书支持范围(SAN 从 API 22 起支持,平板是 API 26)。
- 命令骨架:`tongsuo genpkey -algorithm EC -pkeyopt ec_paramgen_curve:SM2 -out x.key` → `tongsuo req -new -key x.key -sm3 -subj "/C=CN/O=eftool-test/CN=..." -out x.csr` → `tongsuo x509 -req -sm3 -CA ca.crt -CAkey ca.key -extfile ext.cnf -extensions v3_xxx -days 365 -in x.csr -out x.crt`。
- 私钥不加密码(测试用,对应 `keyPassword` 不传)。

### 3. 启动两个服务容器

```bash
# 24443 双向认证
docker run -d --name eftool-tlcp-mutual --memory 128m --cpus 0.5 --restart no \
  -p 192.168.1.66:24443:24443 \
  -v ~/eftool-tlcp/certs:/certs:ro -v ~/eftool-tlcp/www:/www:ro \
  eftool-tlcp:1.0 tongsuo s_server -accept 24443 -enable_ntls -ntls \
  -sign_cert /certs/server_sign.crt -sign_key /certs/server_sign.key \
  -enc_cert /certs/server_enc.crt -enc_key /certs/server_enc.key \
  -CAfile /certs/ca.crt -Verify 1 -WWW

# 24444 单向认证(去掉 -Verify 1)
docker run -d --name eftool-tlcp-oneway --memory 128m --cpus 0.5 --restart no \
  -p 192.168.1.66:24444:24444 ... -accept 24444 ... -WWW
```

- 只绑定 `192.168.1.66`,`--restart no`(服务器重启后不会自己起来,不占资源),每个容器内存上限 128M、0.5 核。
- 不加入任何已有 Docker 网络,用默认 bridge。
- 部署前再执行一次 `ss -ltn | grep -E ':2444[34]'` 确认端口仍空闲。

### 4. 服务器上自测(部署后)

```bash
docker run --rm --memory 128m --network host -v ~/eftool-tlcp/certs:/certs:ro eftool-tlcp:1.0 \
  tongsuo s_client -connect 192.168.1.66:24443 -enable_ntls -ntls \
  -sign_cert /certs/client_sign.crt -sign_key /certs/client_sign.key \
  -enc_cert /certs/client_enc.crt -enc_key /certs/client_enc.key -CAfile /certs/ca.crt
# 然后输入 GET /hello.json HTTP/1.0 回车两次,能看到 JSON 且 Cipher 为 ECC-SM2-SM4-* 即服务端正常
```

## 三、平板端怎么放证书

`EfTlcp` 的 `caPath / clientCert / clientEncCert` 只能是**应用沙箱路径**。做法:

1. 把 `ca.crt、client_sign.crt/key、client_enc.crt/key` 从服务器 `scp` 到本机 `entry/src/main/resources/rawfile/tlcp/`。
2. 该目录加入 `.gitignore`(**私钥不进 Git**),只用于本机构建测试包。
3. 运行时用 `EfTlcp.prepareCert('tlcp/ca.crt')` 等把文件复制到 `filesDir/ef_tlcp/`,返回沙箱路径直接传给 `EfTlcp.request`。
4. DevVerify 增加 “tlcp回归”:
   - 24443 双向认证 GET `https://192.168.1.66:24443/hello.json` → 期望 200 + JSON
   - 24444 单向认证 → 期望 200
   - 故意传错 CA(用另一个自签 CA)→ 期望失败且中文错误提示(2300060)
   - 不传客户端证书访问 24443 → 期望失败

## 四、回滚 / 清理

```bash
docker rm -f eftool-tlcp-mutual eftool-tlcp-oneway
docker rmi eftool-tlcp:1.0
rm -rf ~/eftool-tlcp
```

只删除本方案创建的 2 个容器、1 个镜像、1 个目录,不影响其他任何东西。测试完成后默认执行清理(或按你的意见保留)。

## 五、红线核对

- 不动 3002/3003/3005 端口,不动 pm2 及其进程(不执行任何 pm2 命令)。
- 不动 `/opt/nameo-*`(Docker 的 data-root 在 `/opt/nameo-data/docker`,镜像/容器由 dockerd 自己管理,我们不直接读写该目录)。
- 不动 Mongo/Redis/系统 nginx、已有 Docker 容器和网络。
- 不需要 sudo(nameo 在 docker 组);不输入任何密码。
- 自己的东西只在 `~/eftool-tlcp`、容器名/镜像名都以 `eftool-tlcp` 开头,容器限内存、限 CPU、不自动重启。
- 部署前、部署后、清理后都会告知你。

## 六、风险

| 风险 | 应对 |
|---|---|
| Tongsuo 编译依赖下载慢 | 已确认阿里云 alpine 源和 GitHub 可访问;失败就本机下载源码 `scp` 上去 |
| HarmonyOS 对证书格式更挑剔(握手失败) | 先用 24444 单向认证缩小范围;对照 SslType 说明调整扩展;`EfTlcp` 已把 2300035/2300058/2300060 翻成中文提示 |
| HarmonyOS TLCP 只支持部分套件 | `s_server` 默认同时开 ECC-SM2-SM4-CBC/GCM-SM3 和 ECDHE 套件,覆盖面足够 |
| 占用服务器资源 | 两个容器合计 ≤256M 内存、≤1 核,测试完即清理 |

## 七、需要你确认

1. 同意在 192.168.1.66 按上面方案部署(构建 1 个镜像、起 2 个容器、占用 24443/24444)。
2. 测试完是否保留(默认清理)。

## 八、执行结果(2026-12-04)

| 时间(UTC) | 节点 |
|---|---|
| 06:10 | 部署开始:复查 24440~24449 空闲、`~/eftool-tlcp` 不存在 |
| 06:20 | 镜像 `eftool-tlcp:1.0` 构建完成(73.8MB),证书生成并 `verify` 通过 |
| 06:21 | 两个容器启动;服务器 `s_client` 自测:24443/24444 均 200,24443 不带客户端证书被拒(alert 40) |
| 06:26 | 清理完成:2 个容器、1 个镜像、`~/eftool-tlcp` 均已删除,端口已释放,`alpine:3.20` 保留 |

**平板 QXS-W00(API 26)tlcp回归 5/5 通过**(DevVerify “tlcp回归”):

- 24443 双向认证 GET → 200 + JSON
- 24444 单向认证 GET → 200 + JSON
- 错误 CA → 失败,2300999 + 中文提示
- 不带客户端证书访问 24443(直接调系统 http)→ 失败(2300999)
- `EfTlcp` 缺客户端证书 → 参数校验 13011

**和方案的偏差 / 踩坑**:

1. 容器内 `wget` GitHub 源码卡住 6 分钟:按风险预案改为本机下载 `Tongsuo-8.4.0.tar.gz` 后 `scp`,Dockerfile 用 `COPY`。
2. `s_server -WWW` 回的响应没有 `Content-Length`,且关闭连接时没有 close_notify,鸿蒙(curl + OpenSSL3)报 2300056“Failed to receive data from the peer”(此时握手其实已成功)。改用 `-HTTP`,`hello.json` 写成带 `Content-Length` 和 `Connection: close` 的完整 HTTP 响应后正常。
3. 证书校验失败在鸿蒙上返回的是 **2300999 Internal error**,不是 2300060;`EfTlcp` 已补 2300999、2300056 的中文提示。
4. 客户端私钥用 `ecparam -genkey -noout` 生成的 SEC1 PEM(`BEGIN EC PRIVATE KEY`)可直接使用;证书扩展只用 BasicConstraints/KeyUsage/SKI/AKI/SAN,鸿蒙正常接受。
5. docker build 产生的构建缓存留在 dockerd 中(不影响其他服务);如需清理可执行 `docker builder prune --filter until=1h`(会作用于全局缓存,未执行)。
