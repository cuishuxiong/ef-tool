# Changelog

## [v2.0.0] 2026-12

### ⚠️升级须知

* 最低兼容 API 18（5.1.0(18)），使用 API 26 编译和真机验证；还在 API 12～17 的项目请继续使用 1.x 版本
* 子包之间改为精确版本依赖（统一 2.0.0），解决和 eftool 之间的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)

### 🐣新特性

* `JSONObject.parseObject`、`JSONUtil.parseObject`、`JSONUtil.parseArray` 新增 `cls` 参数，传入后返回该类的实例（基于 class-transformer）[issuesIBOIQT](https://gitee.com/yunkss/ef-tool/issues/IBOIQT)
* `JSONObject` 按插入顺序输出字段[issuesIBETJ1](https://gitee.com/yunkss/ef-tool/issues/IBETJ1)

### 🐞Bug修复

* 数字字符串被解析成日期：只认带分隔符的日期字符串[issuesICNMRP](https://gitee.com/yunkss/ef-tool/issues/ICNMRP)[issuesIAT0XF](https://gitee.com/yunkss/ef-tool/issues/IAT0XF)
* `JSONUtil.parseObject` 不再把 `"123"`、`"true"`、单元素数组转成数字或布尔值
* 字符串数组解析后元素被拆成对象[issuesIAS4Y2](https://gitee.com/yunkss/ef-tool/issues/IAS4Y2)
* 字符串里带换行时解析报错；带缩进格式的 JSON 也能解析[issuesIC7ITS](https://gitee.com/yunkss/ef-tool/issues/IC7ITS)
* `JSONUtil.toJSONString` 嵌套对象被重复序列化、数字变成字符串
* `JSONUtil.parseArray` 解析对象数组报错
* `toString` 输出时正确转义引号和换行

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