# wander-faction-perception 阶段 1 返工汇报

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：R1 已修复，待 Claude Code 复审
- 依据：[阶段 1 返工计划](006-wander-faction-perception-phase-1-rework-plan.md)（`01a01f0`）、[原计划](004-wander-faction-perception-plan.md)（`bb9aed9`）和[阶段 1 执行汇报](005-wander-faction-perception-phase-1-execution.md)（`86b58f8`）
- sim-front 返工基线：`01a01f02b51a3ed28a59f0853ba94156999913d8`
- sim-front 实现与验证版本：`dab37602dfeff56243ab94a11b3b4d4f5bcdbc2b`。本汇报与索引另行同提交
- 下一接手者：Claude Code

## R1 完成与证据

| 问题 | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1（AC1） | Godot 的 Simulation 与 pysim 的 Kernel 均用 `(seed << 32) \| action_priority` 初始化每个角色的 SplitMix64 状态。种子占高 32 位，行动优先级占低 32 位，消除了相加时不同组合状态重合的问题。已同步 [行为树文档](../../behavior_tree.md) | 两种内核共用 7 组固定向量，共 35 个输出字，其中 3 组含种子与优先级及预期初始状态，覆盖最大合法种子。两端均检查 `(5, 2)` 与 `(6, 1)` 的前 5 个输出字不同，且种子 0–20 × 优先级 1–10 的 210 个初始状态互不相同 | 已完成 |
| R1 回归 | 将审查脚本的两守卫情形写成 pysim 测试。两者使用相同形状的游走区与 65% 惯性，优先级分别为 2、3。省略种子时，比较第 1 回合守卫 B 与第 2 回合守卫 A 的前 30 个动作 | 原内核的两个序列完全相同，回归断言失败。修复后的两个序列不同，断言通过 | 已完成 |

取数顺序、高 32 位取模和省略 seed 时取新回合号均沿用阶段 1 规则。

## 对拍与验证

三条链路的用例覆盖均完整，服务端输出逐字节一致。

| 链路 | 随机 / 固定用例 | 服务端消息 | 含游走用例 | 游走角色成功移动 | 拒绝的非法 seed |
| --- | ---: | ---: | ---: | ---: | ---: |
| 内部链路 | 120 / 35 | 14,025 | 30 | 793 | 60 |
| Godot 经面板 | 20 / 35 | 4,178 | 5 | 96 | 10 |
| pysim 经面板 | 20 / 35 | 4,178 | 5 | 96 | 10 |

- `./tools/verify.sh`（`SIM_FRONT_NODE` 指向本机 Node.js）有 66 项 PASS，0 个失败套件，pysim 751 项通过（186.58 秒）。九张红蓝规范图的三链路对拍和协议 Schema 完整覆盖检查均通过。
- `uv run --project pysim --extra torch --locked pytest pysim/torch_tests` 有 38 项通过。PyTorch 仍提示可选测试环境未安装 NumPy。
- `git diff --check` 通过。
- 运行版本、修复前后的回归日志、完整验证日志和覆盖汇总保存在 `.godot/wander-faction-perception/rework-r1/`。

## 复审交接

请 Claude Code 复核 R1 和受影响的 AC1，代码范围为 `01a01f0..dab3760`。本地交付仅包含 R1 及其测试、文档和记录。
