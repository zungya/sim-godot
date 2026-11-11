# instruction-docs：中英文使用说明与 formatInput 接口规范

- 任务 ID：instruction-docs
- 日期：2026-11-11（Asia/Singapore）
- 内容作者：Claude Code（本任务的 PM 对话，按用户直接交办执行）
- 当前角色：执行者
- 状态：已完成，待用户审阅
- 依据：用户 2026-11-11 直接交办：「在目录的 docs/ 下面建立一个 instruction/ 的文件夹，在里面写一下 1. 关于该应用的使用方式说明 2. 单独一份对于 formatinput 模式下信息接口规范的描述……中英两版」。没有另写计划。
- Git 基线：56fbff74ee0ebc5449f54baa3745f3e292d39913
- 审查目标：四份文档、文档导航、代理索引与本记录同一提交
- 下一接手者：用户

## 完成内容

| 文件 | 内容 |
| --- | --- |
| [usage.zh.md](../../instruction/usage.zh.md)、[usage.en.md](../../instruction/usage.en.md) | 使用说明：组成与端口、环境准备、建项目和地图、搭场景要点、五种运行方式、监控面板、五个常用流程、导出与命令行工具、常见问题 |
| [formatinput-interface.zh.md](../../instruction/formatinput-interface.zh.md)、[formatinput-interface.en.md](../../instruction/formatinput-interface.en.md) | 接口规范：连接与分帧、时序、消息分类、时间单位、hello（场景信息）、request、observation（角色信息）、world.events（事件信息）、world.state、ended / error、客户端消息、动作语义、观测等级、宿主与面板差异、最小客户端、用于强化学习的要点 |
| [docs/README.md](../../README.md) | 新增「使用指引」一节，链接四份文档 |

两份文档都写明：字段契约仍以 [sim_protocol](../../sim_protocol.md) 等技术文档为准。没有改代码、测试或已有技术文档；不涉及 Python 仿真。

## 验证

- **JSON 示例：** 全部取自真实运行，再做换行和省略。来源是仓库演示场景（编辑器导出）、仓库自带的 fps 示例场景，以及在演示场景上加 area / jump / global 等级的变体，都由 pysim 实际运行得到。
- **最小客户端：** 从中文版和英文版文档中各自提取代码，经真实面板（外部程序模式）加 `pysim connect` 运行，两个场景都以 0 退出，仿真进程以 0 退出。
- **流程 C 的命令：** 在默认端口上按文档原样执行。面板、`pysim connect`、Godot 命令行运行器与仓库示例客户端都跑通，结束后没有残留进程。
- **其他命令与片段：** `pysim check`、`pysim run` 与进程内 Session 片段实际运行通过。
- **链接：** 四份文档与文档导航共 65 处本地链接和锚点有效；`git diff --check` 通过。
- **未运行：** `./tools/verify.sh`，因为只新增文档，没有改代码和测试。

## 附：闭环吞吐与学习探针

为评估外部强化学习程序的可行性做的实测（Apple M5，10 核；脚本在 `.godot/rl-probe/`，不入库）。外部程序经真实面板（外部程序模式）与一个仿真进程往返，单环境。

| 场景 | 仿真进程 | 每秒决策数 | 单次往返中位数 |
| --- | --- | --- | --- |
| 5×5 fps 示例，1 个受控角色 | pysim connect | 2,120（带 world.state）/ 2,460（不带） | 0.35–0.40 ms |
| 同上 | Godot 命令行运行器 | 121 | 6.7 ms |
| 10×6 仓库演示，1 个受控角色 | pysim connect | 1,740 | 0.44 ms |
| 30×30，3 个受控角色 + 3 个行为树角色，视野 10 格全向 | pysim connect | 410–420 条 request（每条 3 个角色） | 1.85 ms |
| 5×5 fps 示例，4 套面板 + pysim 并行 | pysim connect | 每套约 1,800，合计约 7,200 | — |

独立外部程序（自己从 JSON 提特征，不用 pysim.rl；带掩码的 actor-critic，单环境）：

| 任务 | 结果 |
| --- | --- |
| 5×5 fps 示例 | 不到 1,000 次决策后，贪心策略达到最优回报 5.55（未训练策略采样为 −1.72）。pysim 路径 0.4 秒，Godot 运行器 6 秒；两条路径的学习曲线逐项相同 |
| 仓库演示：走到钥匙、拾取、过门、进入监控区触发信号（未训练策略 64 回合中成功 1 次） | 不超过 4,500 次决策（2.2 秒）后，贪心策略走出 6 步最优解；约 13,000 次决策（7 秒）后采样策略成功率超过 80%。含训练的速度为 1,700 次决策 / 秒；按 Godot 运行器 120 次 / 秒折算约 2–4 分钟 |

## 交接

文档供用户审阅；强化学习外部程序的方案在对话中讨论，确定后另写计划。未推送。
