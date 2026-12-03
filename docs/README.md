# 文档导航

[返回项目首页](../README.md)

按读者分为三类：使用者、外部程序作者、编辑器开发者。字段和消息的精确定义以「技术说明」中的文档为准。

## 使用

| 文档 | 内容 |
| --- | --- |
| [使用说明](instruction/usage.zh.md)（[English](instruction/usage.en.md)） | 从建项目、搭场景、分析路线、运行仿真，到使用监控面板、接入外部程序和导出的完整步骤 |
| [formatInput 信息接口规范](instruction/formatinput-interface.zh.md)（[English](instruction/formatinput-interface.en.md)） | 写外部程序用：什么时候收发哪些消息，场景、角色和事件信息的 JSON 结构 |

## 技术说明

| 文档 | 内容 |
| --- | --- |
| [场景格式](scene_format.md) | 节点文本、项目存储、对外导出的场景文件、schema 和版本规则 |
| [仿真外部协议](sim_protocol.md) | TCP 上的 JSON 行协议 v5：连接方式、回合控制、角色观测和错误处理 |
| [协议 JSON Schema](sim_protocol.schema.json) | 协议 v5 全部消息的机器可读定义（JSON Schema 2020-12），另有[校验反例](sim_protocol.invalid.json) |
| [地图交互规则](interaction_rules.md) | 追逃抓捕、fps 攻击与 health、出局与物品掉落、自动结束 |
| [行为树与巡逻路线](behavior_tree.md) | 行为树的格式、四种模板、执行规则、感知与记忆、寻路和巡逻 |
| [Python 仿真](python_sim.md) | pysim：安装、加载导出文件、进程内接口、监控面板、记录文件、与 Godot 的一致性测试、PyTorch 批量环境和训练 |
| [sim-rl](../../sim-rl/README.md)（同级的独立仓库） | 基于 pysim 的训练工具：PPO 训练与评估、[训练监控](../../sim-rl/packages/rl-monitor/README.md)、[钥匙开门场景包](../../sim-rl/scenarios/key_door/README.md) |

## 开发

| 文档 | 内容 |
| --- | --- |
| [文字规范与术语](i18n.md) | 固定英文的对外文字和登记名称、中文界面的翻译范围、用户数据与两用诊断的边界 |
| [开发与验证](development.md) | 从哪里改、如何扩展节点类型和规则、事务、测试与验证工具 |
| [打包与平台说明](packaging.md) | 在 Mac 上生成 Windows / macOS 导出包、程序旁的 pysim、Windows 开发与待验证清单 |
| [架构](architecture.md) | 模块划分与依赖、状态归属、场景组成、分析与仿真的运行方式 |
| [后续规划](roadmap.md) | 尚未实现的产品方向 |
| [AGENTS.md](../AGENTS.md) | 开发约定。Codex 和 Claude 都以它为准 |
| [CLAUDE.md](../CLAUDE.md) | Claude 的项目入口 |
| [协作流程](../.agents/skills/sim-front-workflow/SKILL.md) | Claude 写计划、Codex 实现、Claude Code 审查的分工与记录方式 |
| [代理交接索引](agent/README.md) | 每个任务的计划、实现说明和审查结论，按任务和日期检索。其中的内容反映当时的情况，当前规则以本页列出的文档为准 |

## 其他

| 文档 | 内容 |
| --- | --- |
| [开发底图说明](../tests/fixtures/workspace/README.md) | 开发预览所用示例底图的来源和比例 |
| [重构记录](agent/README.md#历史任务refactor) | 已结束的大型重构的计划与评审 |
