# Changelog

## [v2.0.0] 2026-12

### ⚠️升级须知

* 最低兼容 API 18（5.1.0(18)），使用 API 26 编译和真机验证；还在 API 12～17 的项目请继续使用 1.x 版本
* 子包之间改为精确版本依赖（统一 2.0.0），解决和 eftool 之间的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)

### ⚠️破坏性改动

* 所有 `verify` 方法（SM2/RSA/ECDSA，同步和异步）改为返回 `boolean`[issuesIB5TEO](https://gitee.com/yunkss/ef-tool/issues/IB5TEO)
* 修复签名时数据被处理两遍的问题（之前先 `update(data)` 再 `sign(data)`，Java 端验不过）。**2.x 生成的旧签名在新版本上会验不过**
* AES-GCM 重写：密文格式改为 `IV(12字节)+密文+tag(16字节)`，和 Java 的 `AES/GCM/NoPadding` 兼容。旧版把 IV 和 tag 存在进程内静态变量里，换进程就解不开
* SM2 `encode(..., isC1C3C2=true)` 输出带 `04` 前缀的 C1C3C2，和 Java/BouncyCastle 一致[issuesIDOEFP](https://gitee.com/yunkss/ef-tool/issues/IDOEFP)[issuesIFVABN](https://gitee.com/yunkss/ef-tool/issues/IFVABN)

### 🐣新特性

* `SM2.decode`/`SM2Sync.decode` 新增 `isC1C3C2` 参数，带不带 `04` 前缀都能解
* `SM2Convert` 新增静态方法 `der2C1C3C2`、`der2C1C2C3`、`c1c3c22Der`、`c1c2c32Der`、`derHex2C1C3C2Hex`、`c1c3c2Hex2DerHex`；旧的 `d2i/i2dSM2/d2c/i2cSM2` 保留

### 🐞Bug修复

* SM2 密文格式转换改用系统 `cryptoFramework.SM2CryptoUtil`，修复坐标有前导 0 时结果里出现 undefined 的问题[issuesICN0QG](https://gitee.com/yunkss/ef-tool/issues/ICN0QG)
* AES-CBC 结果和 Java `AES/CBC/PKCS5Padding` 不一致：key/IV 按长度自动识别编码（长度等于字节数按 utf8，2 倍且为 hex 按 hex，否则按 base64）；3DES 的 IV 改为 8 字节[issuesID29QM](https://gitee.com/yunkss/ef-tool/issues/ID29QM)[issuesIBFI4Q](https://gitee.com/yunkss/ef-tool/issues/IBFI4Q)[issuesIAWMSJ](https://gitee.com/yunkss/ef-tool/issues/IAWMSJ)

## [v1.0.2] 2025-07

### 🐞Bug修复

* 添加插件市场唯一code

## [v1.0.1] 2024-08

### 🐞Bug修复

* 完善开源协议,添加NOTICE

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 相比于未拆分之前的eftool加解密，去除了返回结果为OutDTO,使结果更纯粹