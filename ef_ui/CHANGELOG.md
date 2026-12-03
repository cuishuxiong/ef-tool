# Changelog

## [v2.0.0] 2026-12

### ⚠️升级须知

* 最低兼容 API 18（5.1.0(18)），使用 API 26 编译和真机验证；还在 API 12～17 的项目请继续使用 1.x 版本
* 子包之间改为精确版本依赖（统一 2.0.0），解决和 eftool 之间的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)

### 🐣新特性

* Toast 支持 `offset/backgroundColor/textColor/backgroundBlurStyle/shadow`[issuesID223X](https://gitee.com/yunkss/ef-tool/issues/ID223X)
* `showAlertDialog` 支持 `cornerRadius/width/backgroundColor`；`showDialog` 支持 `backgroundColor/shadow`[issuesIATV7Y](https://gitee.com/yunkss/ef-tool/issues/IATV7Y)
* `ImmersionUtil.setStatusBar({ backgroundColor, contentColor, visible })`、`getAvoidHeight()`[issuesIAR80O](https://gitee.com/yunkss/ef-tool/issues/IAR80O)
* `ExceptionUtil` 新增 `onClickCallBack`
* Loading 文案支持 `ResourceStr`[issuesICO78J](https://gitee.com/yunkss/ef-tool/issues/ICO78J)

### 🐞Bug修复

* `promptAction`、`AlertDialog.show`、`ActionSheet.show` 等废弃接口改为 UIContext 调用；Cascade 的 `Panel` 改为 `bindSheet`
* `Unknown resource name`：真机验证 HAR 内的图片资源能正常加载。出现该报错多半是把包写在了 `devDependencies` 里（资源不会合进 HAP），请放到 `dependencies`[issuesIAT3AM](https://gitee.com/yunkss/ef-tool/issues/IAT3AM)[issuesIBG4B6](https://gitee.com/yunkss/ef-tool/issues/IBG4B6)
* LoadingUtil 的 show 执行两次[issuesIAQFES](https://gitee.com/yunkss/ef-tool/issues/IAQFES)
* 级联选择器遇到只有两级的地区（如台湾省/新北市）无法完成[issuesIB5G5J](https://gitee.com/yunkss/ef-tool/issues/IB5G5J)
* 平板上子窗口 Alert/Loading 铺满整屏，改为限宽居中
* ExceptionPrompt 在 API 26 上点击左侧文字不触发 `onActionTextClick` 属于系统组件行为，请使用 `onClickCallBack`[issuesIAT77V](https://gitee.com/yunkss/ef-tool/issues/IAT77V)

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 暂无