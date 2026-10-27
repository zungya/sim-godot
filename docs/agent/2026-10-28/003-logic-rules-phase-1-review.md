# logic-rules：阶段 1 复审

- 任务 ID：logic-rules
- 日期：2026-10-28（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1；R1–R2 已关闭）
- 依据：[计划](../2026-10-27/001-logic-rules-plan.md)（交接时的提交 3e8e6d4）；[阶段 1 返工计划](001-logic-rules-phase-1-rework-plan.md)（交接时的提交 ce7493e）；[Codex 返工汇报](002-logic-rules-phase-1-rework.md)；[Codex 阶段 1 执行汇报](../2026-10-27/002-logic-rules-phase-1-execution.md)
- Git 基线：ce7493ef655529bc787595754c524817be85816a
- 审查目标：0c8cdaf42e26a904d5e794c4efc311a45b082175（logic-rules 阶段 1 返工提交）
- 下一接手者：用户（向 Codex 下达阶段 2 执行指令）

## 审查范围

ce7493e..0c8cdaf 的 10 个文件：

- **pysim：** logic.py 显式声明 IMPLEMENTED_TYPES，并把动作执行抽成公共的 execute；scene.py 加载时同时要求类型在 schema 中、且已实现。
- **测试：**
  - 实现清单与 schema 逐类相等；只在 schema 中登记的类型被拒绝。
  - 覆盖要求随 schema 增长；条件与动作的覆盖来自实际调用。
  - 全部真实对拍入口写入覆盖统计。
- **其他：** verify_workspace_preview 的说明文字；python_sim 与 development 文档；交接索引与返工汇报。

逐行阅读差异，自己复现「临时加入未实现类型」的演示，重跑 `./tools/verify.sh --native`、独立规则对拍和 20 种规则语义注入。

## 结论

通过。R1–R2 均已修复并验证。连同[返工计划](001-logic-rules-phase-1-rework-plan.md)中已核对的其他各项，阶段 1 的 AC1.1–AC1.10 全部满足，阶段 1 结束。

## 问题与处置

| ID | 修复与核对 | 状态 |
| --- | --- | --- |
| R1 | 我在 scratchpad 复制 pysim，只在副本 schema 的 when 中加入未实现的类型 reach_cell，并确认导入的是副本：含该类型的规则行加载时报 UPDATE_REQUIRED「未知或尚未实现的规则类型，pysim 需要更新」，路径为 nodes[1].properties.when[0].type；实现清单测试失败，并指出 missing=['reach_cell']。覆盖统计改为从 schema 推导：条件与动作经包装 accepts / execute 记录实际调用，被短路的条件和没有执行的动作不算覆盖，时机取实际的 rule.cause。包装只观察、不改变结果，对拍字节不受影响。默认对拍中三类覆盖都与 schema 相等 | 已关闭 |
| R2 | 说明改为「format version 8」，与 `user://workspace_preview_v8` 一致 | 已关闭 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 0c8cdaf）：57 个 headless、34 个 native 共 91 个 Godot 套件 10,600 项检查，pytest 462 项（160.5 秒，比上一轮多 11 项）全部通过；日志中没有 SCRIPT ERROR / ERROR，整轮 7 分 25 秒，与返工汇报一致。日志在 `.godot/logic-rules-review/p1r/full-native.log`。
- 默认对拍：120 个随机、34 个定点会话，308 回合、13,950 条消息全部一致。实际覆盖八种时机、三种条件、三种动作，以及关门的成功、冲突失败、无变化三种结果。
- 独立规则对拍：同一批 120 个项目，17,922 行全部一致，规则执行原因、开关门次数等统计与返工前完全相同，说明动作执行的抽取没有改变语义。
- 规则语义注入：返工计划中的 20 种注入在新代码上全部被默认 pytest 检出。
- 脚本与日志在 `.godot/logic-rules-review/p1r/`，不纳入 Git。
- `git diff --check ce7493e..0c8cdaf` 通过。

## 非阻塞说明

返工计划的非阻塞说明继续有效：计划文件的记录残留（状态行与 AC1.2 的「trigger 下」），以及只读摘要中 payload 的 JSON 显示和写死的阵营中文，后者由阶段 2 的规则编辑器取代。

## 交接

阶段 1 验收通过，logic-rules 进入阶段 2（编辑体验）。由用户向 Codex 下达阶段 2 执行指令。阶段 2 只改编辑器，不涉及 Python 仿真；规则编辑器应使用参数声明里的选项标签与通道格式字段，不再写死类型名单或中文。
