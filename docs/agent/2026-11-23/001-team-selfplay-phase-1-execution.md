# team-selfplay 阶段 1 执行汇报

- 任务 ID：team-selfplay
- 日期：2026-11-23（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收 AC1–AC4
- 依据：[计划](../2026-11-20/013-team-selfplay-plan.md)（`70fb832`）和本轮阶段 1 授权
- sim-front 基线：`70fb83265cccc04182ee39907a71a83b584da763`
- sim-front 实现与验证版本：`4a89d2a47e389e710d7673549e5043602ef083f8`。本汇报与索引另行同提交
- 下一接手者：Claude Code

## 完成与证据

| 验收项 | 实现与结果 | 状态 |
| --- | --- | --- |
| AC1（D2） | CLI 和生成 API 支持 `patrol`、`loop`、`wander`。同种子先生成同一基础布局，变体再通过独立随机流生成守卫路线或区域。测试按 3 族 × 3 档 × 3 划分各取一组种子，比较布局、规则、战斗分支、四点循环、游走区连通性和可重生成性。非法变体返回非零码。基线与实现各重生成 6,300 份默认导出和 27 份清单，逐文件字节完全相同 | 已完成 |
| AC2（D4） | `map_area` 读取逻辑规则登记中的 area 引用。torch 验证了 area_enter、area_exit、纯游走区及有无规则引用的情况。基线与实现对九张旧红蓝示例和 key_door 共 119 份观测比较了全部网格、特征和动作掩码，形状、类型和字节摘要一致 | 已完成 |
| AC3（D2） | 三族易档各新增 loop、wander 示例，六份导出均与生成器字节相同。三条链路各对拍全部 15 张规范图，每条 1,155 条服务端消息，逐字节一致。每条链路均观察到两种变体的守卫移动，协议覆盖清单完整 | 已完成 |
| AC4 | 同步[生成器技术文档](../../redblue_scenarios.md)、[中文使用说明](../../instruction/usage.zh.md)、[英文使用说明](../../instruction/usage.en.md)和 [Python 仿真文档](../../python_sim.md)。开发文档的对拍数量同步为 15 | 已完成 |

loop 从出生点附近（据点则以目标为中心）的可达格中按方位取四个点。wander 从每名守卫的出生点扩展到相邻空格，入侵、追逃以出生点为中心限制曼哈顿距离 3，据点以目标为中心限制为 4，惯性为 65%。两者沿用原树的追击、攻击和记忆分支。

同一地图的三个版本共用变体应用前的 `layout_sha256`。loop 和 wander 的 UID 与随机流分别从带变体名的身份派生。清单和地图条目登记 `variant`，`roles.wander_areas` 记录守卫与游走区的对应关系。生成器为 v3，导出为 v8，协议为 v5。

## 验证与交接

- `./tools/verify.sh` 通过，66 项 PASS，pysim 784 项通过（196.50 秒）。生成器套件 218,863 项检查，零失败。Node.js 由 `SIM_FRONT_NODE` 指定。
- `uv run --project pysim --extra torch --locked pytest pysim/torch_tests` 有 44 项通过。PyTorch 保留一条可选测试环境缺少 NumPy 的提示。
- `git diff --check` 通过。默认地图全量重生成、张量比较、完整验证和三链路摘要保存在 `.godot/team-selfplay/phase1/`，依次在已提交版本上运行。
- 交付范围为 sim-front 的 `70fb832..4a89d2a` 及本汇报。请 Claude Code 复核 AC1–AC4。
