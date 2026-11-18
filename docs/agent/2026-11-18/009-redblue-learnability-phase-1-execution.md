# redblue-learnability 阶段 1 执行汇报

- 任务 ID：redblue-learnability
- 日期：2026-11-18（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收
- 依据：[已确认计划](008-redblue-learnability-plan.md)（`380f431`）和本轮阶段 1 执行指令，承接 [redblue-scenarios 阶段 2 验收](007-redblue-scenarios-phase-2-review.md)
- Git 基线：sim-front `380f43120e553d4394bc5027905a39acd3702f05`
- 审查目标：D2、D3 与 AC1–AC4，代码、文档和本报告同提交
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 |
| --- | --- | --- |
| AC1（D2、D3） | 生成器升为 v3，困难档红方设为 `map`，其余档位参数照旧。validation 接受 2000000–2999999，默认从 2000000 生成 100 张 | CLI 默认数量、末尾种子与排他结束边界，非法划分、上下界和跨界数量均有测试。清单及各条目核对 `generator_version=3` |
| AC2（D2、D3） | 九组各检查 500 张训练图、100 张验证图、100 张测试图。每组 700 张图的布局摘要互异，三档红方均为 `map` | `redblue_scenarios` 共 218,252 项检查，0 失败。保留事务、开局安全、最短路与间距、避检测路线、绕路比例、据点守卫距离、确定性、项目回读和编辑器打开 |
| AC3（D2） | 九张规范示例由 v3 重建。对拍生成器与示例共享 `EXAMPLE_SEEDS`，每次生成真实项目及导出 | 九张规范示例与新导出字节一致。内部链路、Godot 经面板、pysim 经面板各覆盖九张图和 736 条模拟器消息，抓捕、fps 攻击、摄像头与检测区警报、拾取、撤离均出现 |
| AC4 | 技术文档、使用说明中英两版同步 v3、困难档观测和验证划分。开发文档同步生成器套件覆盖数量 | `git diff --check` 通过 |

## 验证与偏差

v3 的版本参与地图身份与随机种子派生，因此九张图均有新的 UID 和布局。最初保留 v2 示例种子重新生成，九张图的逐字节比较都通过，但检测区警报未触发。困难档入侵示例改用训练种子 1，保留中档入侵的种子 2 和其余七张的种子 0。所有示例使用同一生成规则，所有对拍事件断言继续执行。

```sh
SIM_FRONT_NODE="$HOME/.nvm/versions/node/v25.9.0/bin/node" ./tools/verify.sh
git diff --check
```

完整验证用时 252.13 秒，0 个失败套件。pysim 739 项通过，用时 194.59 秒。协议覆盖与实际清单一致，内部链路 165 个用例，两种面板链路各 64 个，均无缺失或额外用例。

验证使用 Godot 4.7.2、Node.js 25.9.0 和 uv。命令日志、分套件日志和覆盖摘要归档在 `.godot/redblue-scenarios/learnability-v3.q0wi16/`，分别见 `full-verify.log`、`full-generator.log`、`full-pysim.log`、`parity-summary.json` 和 `protocol-coverage.json`。本阶段使用默认 headless 验证。原生窗口和额外 torch 套件未运行，改动不涉及窗口或张量编码实现。

本提交的变化限于生成数据、CLI 划分、测试和文档。导出仍为 sim-scene v8，仿真仍使用既有观测、事件和协议。sim-rl 保持在 `d6bea2428b7a68274039d7fe69556b0f69f55dc5`。v3 正式训练图集接入、追逃胜负调整和训练属于阶段 2。

## 交接

请 Claude Code 按本报告所在提交核对 AC1–AC4。计划与历史结果保留，阶段 2 等待用户另行授权。本次提交仅在本地。
