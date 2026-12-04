# Changelog

## [v2.0.0] 2026-12

### 🐣新特性(API18)

* 最低兼容API18(5.1.0),使用API26编译,API12~17请继续使用1.x版本
* 依赖的ef_core改为精确版本2.0.0,解决与eftool的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)
* SM2.decode/SM2Sync.decode新增isC1C3C2参数,带不带04前缀都能解密
* SM2Convert新增der2C1C3C2,der2C1C2C3,c1c3c22Der,c1c2c32Der,derHex2C1C3C2Hex,c1c3c2Hex2DerHex静态方法
* SM2(C1C3C2),AES-CBC,AES-GCM,签名验签与Java(BouncyCastle)互通测试通过

### 🐞Bug修复

* 所有verify方法(SM2/RSA/ECDSA,同步和异步)返回值改为boolean(不兼容旧版本)[issuesIB5TEO](https://gitee.com/yunkss/ef-tool/issues/IB5TEO)
* 修复签名时数据被处理两遍导致Java端验签失败,旧版本生成的签名无法在新版本验签(不兼容旧版本)
* 修复SM2使用C1C3C2格式时开头未拼接04问题,与Java/BouncyCastle保持一致[issuesIDOEFP](https://gitee.com/yunkss/ef-tool/issues/IDOEFP)[issuesIFVABN](https://gitee.com/yunkss/ef-tool/issues/IFVABN)
* 修复SM2密文格式转换时坐标有前导0结果出现undefined问题[issuesICN0QG](https://gitee.com/yunkss/ef-tool/issues/ICN0QG)
* 重写AES-GCM,密文格式改为IV(12)+密文+tag(16),可与Java的AES/GCM/NoPadding互通(不兼容旧版本)
* 优化AES-CBC与Java的AES/CBC/PKCS5Padding结果不一致问题,key/IV按长度自动识别utf8/hex/base64,3DES的IV改为8字节[issuesID29QM](https://gitee.com/yunkss/ef-tool/issues/ID29QM)[issuesIBFI4Q](https://gitee.com/yunkss/ef-tool/issues/IBFI4Q)[issuesIAWMSJ](https://gitee.com/yunkss/ef-tool/issues/IAWMSJ)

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