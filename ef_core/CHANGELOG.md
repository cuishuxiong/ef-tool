# Changelog

## [v2.0.0] 2026-12

### 🐣新特性(API18)

* 最低兼容API18(5.1.0),使用API26编译,API12~17请继续使用1.x版本
* 新增EfContext统一获取Context/UIContext,替代API18起废弃的getContext(),需在UIAbility中初始化[issuesICUJS6](https://gitee.com/yunkss/ef-tool/issues/ICUJS6)
* Logger重写,所有级别按1000字符分段打印,init的ctx参数可不传,新增setMaxSize[issuesIAREKS](https://gitee.com/yunkss/ef-tool/issues/IAREKS)

### 🐞Bug修复

* 修复Logger的info()不输出以及未调用init时domain为空问题
* 去除StrUtil中误引入的@ohos/hypium,避免安装后编译报错
* 优化DateUtil.isDate,8位数字只有组成合法yyyyMMdd时才算日期[issuesIBX583](https://gitee.com/yunkss/ef-tool/issues/IBX583)

## [v1.0.3] 2024-09

### 🐞Bug修复

* RegUtil修复中文正则表达式问题

## [v1.0.2] 2024-08

### 🐞Bug修复

* CharUtil优化isEmoji问题

## [v1.0.1] 2024-08

### 🐞Bug修复

* 完善开源协议,添加NOTICE

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 暂无