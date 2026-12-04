# Changelog

## [v2.0.0] 2026-12

### 🐣新特性(API18)

* 最低兼容API18(5.1.0),使用API26编译,API12~17请继续使用1.x版本
* 依赖的ef_core改为精确版本2.0.0,解决与eftool的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)
* JSONObject.parseObject/JSONUtil.parseObject/JSONUtil.parseArray新增cls参数,可返回类实例[issuesIBOIQT](https://gitee.com/yunkss/ef-tool/issues/IBOIQT)
* JSONObject按插入顺序输出字段[issuesIBETJ1](https://gitee.com/yunkss/ef-tool/issues/IBETJ1)

### 🐞Bug修复

* 优化数字字符串被解析成日期问题,只识别带分隔符的日期字符串[issuesICNMRP](https://gitee.com/yunkss/ef-tool/issues/ICNMRP)[issuesIAT0XF](https://gitee.com/yunkss/ef-tool/issues/IAT0XF)
* 优化JSONUtil.parseObject将"123"/"true"/单元素数组转为数字或布尔值问题(不兼容旧版本)
* 优化字符串数组解析后元素被拆成对象问题[issuesIAS4Y2](https://gitee.com/yunkss/ef-tool/issues/IAS4Y2)
* 优化字符串中带换行以及带缩进格式的JSON解析报错[issuesIC7ITS](https://gitee.com/yunkss/ef-tool/issues/IC7ITS)
* 优化JSONUtil.toJSONString嵌套对象重复序列化,数字变成字符串问题
* 优化JSONUtil.parseArray解析对象数组报错
* 优化toString输出时引号和换行的转义

## [v1.0.3] 2025-07

### 🐞Bug修复

* 根据插件市场规则优化code

## [v1.0.2] 2024-08

### 🐞Bug修复

* JSONObject.toString去除默认转换日期格式字符串[issuesIAM199](https://gitee.com/yunkss/ef-tool/issues/IAM199)

## [v1.0.1] 2024-08

### 🐞Bug修复

*
JSONObject.parseObject新增是否转换日期字符串为日期对象开关[issuesIAKSEQ](https://gitee.com/yunkss/ef-tool/issues/IAKSEQ)

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 暂无