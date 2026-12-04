# Changelog

## [v2.0.0] 2026-12

### 🐣新特性(API18)

* 最低兼容API18(5.1.0),使用API26编译,API12~17请继续使用1.x版本
* 依赖的ef_core/ef_json改为精确版本2.0.0,解决与eftool的依赖冲突[issuesIBIRCW](https://gitee.com/yunkss/ef-tool/issues/IBIRCW)
* Toast支持offset,backgroundColor,textColor,backgroundBlurStyle,shadow[issuesID223X](https://gitee.com/yunkss/ef-tool/issues/ID223X)
* showAlertDialog支持cornerRadius,width,backgroundColor,showDialog支持backgroundColor,shadow[issuesIATV7Y](https://gitee.com/yunkss/ef-tool/issues/IATV7Y)
* ImmersionUtil新增setStatusBar,getAvoidHeight方法[issuesIAR80O](https://gitee.com/yunkss/ef-tool/issues/IAR80O)
* ExceptionUtil新增onClickCallBack
* Loading文案支持ResourceStr[issuesICO78J](https://gitee.com/yunkss/ef-tool/issues/ICO78J)

### 🐞Bug修复

* promptAction,AlertDialog.show,ActionSheet.show等废弃接口改为UIContext调用,Cascade的Panel改为bindSheet
* 优化LoadingUtil的show执行两次问题[issuesIAQFES](https://gitee.com/yunkss/ef-tool/issues/IAQFES)
* 优化级联选择器遇到只有两级的地区(如台湾省/新北市)无法完成选择[issuesIB5G5J](https://gitee.com/yunkss/ef-tool/issues/IB5G5J)
* 优化平板上子窗口Alert/Loading铺满整屏,改为限宽居中
* 说明Unknown resource name问题,需将包配置在dependencies而非devDependencies[issuesIAT3AM](https://gitee.com/yunkss/ef-tool/issues/IAT3AM)[issuesIBG4B6](https://gitee.com/yunkss/ef-tool/issues/IBG4B6)
* 说明ExceptionPrompt点击左侧文字不触发onActionTextClick为系统组件行为,请使用onClickCallBack[issuesIAT77V](https://gitee.com/yunkss/ef-tool/issues/IAT77V)

## [v1.0.0] 2024-08

### 🐣新特性

* 发布正式版本

### 🐞Bug修复

* 暂无