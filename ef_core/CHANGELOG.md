# Changelog

## [v2.0.0] 2026-12

### ⚠️升级须知

* 最低兼容 API 18（5.1.0(18)），使用 API 26 编译和真机验证；还在 API 12～17 的项目请继续使用 1.x 版本
* 子包之间改为精确版本依赖（统一 2.0.0），解决和 eftool 之间的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)

### 🐣新特性

* 新增 `EfContext`，统一获取 Context / UIContext，替代 API 18 起废弃的全局 `getContext()`[issuesICUJS6](https://gitee.com/yunkss/ef-tool/issues/ICUJS6)。**需要在 UIAbility 中初始化**：`onCreate` 里 `EfContext.init(this.context)`，`loadContent` 回调里 `EfContext.initByWindowStage(windowStage)`
* Logger 重写：所有级别都按 1000 字符分段打印，每段带 `[L编号 i/n]`；`init` 的 ctx 参数可以不传；新增 `setMaxSize`[issuesIAREKS](https://gitee.com/yunkss/ef-tool/issues/IAREKS)

### 🐞Bug修复

* 修复 Logger 的 `info()` 不输出、不调用 `init` 时 domain 为空的问题
* 去掉 StrUtil 里误引入的测试框架 `@ohos/hypium`（未声明依赖，可能导致安装后编译报错）
* `DateUtil.isDate`：8 位数字只有能组成合法的 yyyyMMdd（1900～2099）时才算日期[issuesIBX583](https://gitee.com/yunkss/ef-tool/issues/IBX583)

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