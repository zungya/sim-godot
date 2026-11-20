# 项目文档导航

[项目使用说明](../README.md)

## 使用指引

面向使用者和外部程序作者，中英文各一份。字段契约仍以下方的技术说明为准。

| 文档 | 用途 |
| --- | --- |
| [使用说明](instruction/usage.zh.md)（[English](instruction/usage.en.md)） | 从搭场景到运行、监控面板、接入外部程序与导出的步骤 |
| [formatInput 信息接口规范](instruction/formatinput-interface.zh.md)（[English](instruction/formatinput-interface.en.md)） | 外部程序何时收发哪些消息，以及场景、角色、事件信息的 JSON 结构 |

## 当前技术说明

| 文档 | 用途 |
| --- | --- |
| [架构与目录](architecture.md) | 模块边界、状态所有权、场景组成和公共操作流程 |
| [开发与验证](development.md) | 修改入口、扩展登记、事务、资源与验证方法 |
| [场景格式](scene_format.md) | 当前节点文本、私有项目存储、对外导出、schema 与版本契约 |
| [地图交互规则](interaction_rules.md) | 追逃碰撞抓捕、fps、health、出局与掉落、自动结束及规则设置 |
| [仿真外部协议](sim_protocol.md) | TCP JSON 行协议 v5、角色观测、回合控制、命令行运行器与示例客户端 |
| [协议 JSON Schema](sim_protocol.schema.json) | JSON Schema 2020-12：当前 v5 消息与共用结构；[校验反例](sim_protocol.invalid.json) |
| [Python 原生仿真](python_sim.md) | uv 工程、导出校验、协议接口、中间件 / 监控 / 记录回放、逐字节对拍、PyTorch 张量 / 批量环境、训练与性能 |
| [sim-rl](../../sim-rl/README.md)（同级独立仓库） | uv 工作区的基础工具、[标准库训练监控](../../sim-rl/packages/rl-monitor/README.md)、[红蓝攻防场景包](../../sim-rl/scenarios/redblue/README.md)与[钥匙开门场景包](../../sim-rl/scenarios/key_door/README.md)：显式场景命令、PPO 训练、三路径评估与编辑器演示；rl-status / rl-control v1、暂停，检查点 v4（单图或图集、网络、gamma 绑定），兼容 sim-protocol v5 / sim-scene v8 |
| [红蓝攻防场景与生成器](redblue_scenarios.md) | 三族三档、确定性种子与划分、清单、规范示例、可达性及双内核对拍；链接 v3 地图集训练与逐图评估。追逃以逃脱为红方成功 |
| [Gymnasium 与 PettingZoo 环境](../../sim-rl/packages/sim-rl-env/README.md)（同级 sim-rl） | 九个红蓝环境的观测、掩码、地图选择与渲染，以及单智能体训练和双阵营控制示例 |
| [行为树与巡逻路线](behavior_tree.md) | 格式 / 校验、六种模板、评估与复位、感知 / 记忆、寻路、巡逻与带种子的游走 |
| [后续规划](roadmap.md) | 尚未实现的产品方向，具体执行由新任务计划确定 |

## 项目规则与协作

| 入口 | 用途 |
| --- | --- |
| [AGENTS.md](../AGENTS.md) | 项目技术约定与 Codex 协作入口 |
| [CLAUDE.md](../CLAUDE.md) | Claude / Claude Code 项目入口，引用同一技术约定 |
| [sim-front-workflow](../.agents/skills/sim-front-workflow/SKILL.md) | Claude PM、Codex 执行、Claude Code 验收的共享流程 |
| [代理交接索引](agent/README.md) | 按任务、阶段和日期检索计划、汇报、返工与验收记录 |

## 历史资料与资源说明

| 资料 | 用途 |
| --- | --- |
| [重构阶段记录](agent/README.md#历史任务refactor) | 已结束重构的目标、计划、汇报与评审，按阶段检索 |
| [开发底图说明](../tests/fixtures/workspace/README.md) | 与测试资源相邻的底图来源、比例和使用方式 |

正式技术文档随实现维护；交接记录保留当时的计划与结论，通过新记录承接后续变化。历史重构资料已移入日期目录，不作为当前开发规范。技能正文与可复用模板保留在技能目录，资源说明保留在资源旁。
