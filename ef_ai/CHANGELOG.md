# Changelog

## [v1.0.1] 2026-12

### 🐞功能优化

* 依赖的ef_rcp升级为2.1.1,与eftool 3.1.2保持一致,避免同时安装时ef_rcp版本冲突

## [v1.0.0] 2026-12

### 🐣新特性(API18)

* 首个版本,兼容OpenAI Chat Completions协议,默认DeepSeek地址和模型,EfAi.create({ apiKey })即可使用
* 提供chat一次性对话、chatStream流式对话(可取消),思考内容(reasoning_content)单独回调,返回token用量
* 提供session多轮会话,自动保存历史,可限制保留轮数
* 支持函数调用(tools),只返回tool_calls不自动执行,addToolResult回传结果
* 新增EfStreamText流式文本组件,自动滚动到底部,生成中显示闪烁光标;scrollable传false可放进聊天气泡,高度跟随内容
* 错误信息翻译为中文并给出修改建议(401/402/404/429/5xx/超时/中途断开等)
