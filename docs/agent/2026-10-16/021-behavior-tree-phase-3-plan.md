# behavior-tree：阶段 3 计划增补

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认（用户 2026-10-16 确认 D6、D7），待随阶段 3 执行
- 依据：[计划](013-behavior-tree-plan.md)（交接时的提交 c07ca36，已冻结）；[阶段 2 验收单](019-behavior-tree-phase-2-review.md) 的 R4、R5 与非阻塞说明 2；[Claude Code 修正汇报](020-behavior-tree-claude-fix.md)；用户对两项决定的答复「1.保留 2.带」
- Git 基线：bdec24c
- 下一接手者：用户向 Codex 下达阶段 3 执行指令后由 Codex 执行；阶段 3 按原计划与本增补一起执行和验收

## 需求与决策

| ID | 决策 |
| --- | --- |
| D6 | 保留巡逻扫描规则：一次评估最多处理路线点数那么多次，往返模式可能重复处理端点附近的点；处理过的点都没到达、也没选出移动时失败。内核不改，规则已在 [behavior_tree.md 的「巡逻」](../../behavior_tree.md#巡逻) 写明 |
| D7 | 阶段 3 执行时补两项回归检查，锁定 R4、R5 涉及的行为，避免以后改动内核时悄悄改变对外契约 |

## 增加的验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC3.6 | 两项回归检查，任选 behavior_runtime 或 behavior_simulation 套件：<br>（1）巡逻扫描：路线为 3 个点的往返，角色站在点 0；点 1、2 不可达（例如两点都在右侧，而 Action 栏没有 right）；树为 selector[patrol, act(down)]。前三次决策都是 wait；第四次巡逻依次处理点 1、2、1 后失败，选出 down；下移后的下一次决策向点 0 走回（up）。<br>（2）记忆更新时机：树为 selector[sequence[cooldown(5)[forget], act(pick)], sequence[has_memory, act(up)]]；pick 在 Action 栏中但不可用；每次决策都感知到敌人。第一次决策为 wait：第一遍 forget 清除的记忆在再评估时仍为空，cooldown 也在拦截。第二次决策为 up：新的行动机会开始时重新记录敌人，cooldown 仍在拦截。<br>两项检查都必须能区分另一种读法：如果再评估前重新记录敌人，第一次决策会变成 up；如果扫描检查全部路线点，第四次决策会仍是 wait | 新增检查；执行汇报写明所在套件与检查数，并计入 AC3.5 的全量验证 |

## 交接

- 原计划 013 已冻结，阶段 3 的范围、AC3.1–AC3.5 不变，本文件只增加 D6、D7 与 AC3.6。
- 用户向 Codex 下达阶段 3 执行指令即为交接，交接后本文件冻结。执行汇报逐项对应 AC3.1–AC3.6；验收时 Claude Code 一并核对。
