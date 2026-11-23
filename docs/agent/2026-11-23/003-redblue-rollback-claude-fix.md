# redblue-rollback：撤销红蓝攻防主线的全部代码

- 任务 ID：redblue-rollback
- 日期：2026-11-23（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：修复者（用户直接交办）
- 状态：完成。代码已恢复并通过验证；用户确认后，Git 之外的本地数据已永久删除，监控面板已停止
- 依据：用户在 team-selfplay [阶段 1 返工计划](002-team-selfplay-phase-1-rework-plan.md)之后的指令：「前面做的全部去掉好了，地图集得换个方法收集，修改当前任务为将之前的几个全删掉从头开始，我会重新想方法，可能这类潜入的类游戏场景不适合用强化学习，不强追了，你先做清理任务」；确认删除本地数据时的指令：「全部删除吧，监控面板进程开着的你也杀掉好了」。没有单独的 Claude 计划
- Git 基线：清理前 sim-front d5ed52b、sim-rl c03d6bc；恢复目标 sim-front 25a234a、sim-rl 323d326（rl-monitor 验收时的状态）
- 审查目标：sim-rl 39d9f98；sim-front 同本记录提交
- 下一接手者：用户

## 对应问题与接手理由

用户判断程序化直接生成的地图不适合继续使用，决定撤销红蓝攻防主线，想好新的地图集收集方法后从头开始。这是用户直接交办的清理，由 Claude Code 处理。

team-selfplay 阶段 1 的 R1 返工随之取消，[返工计划](002-team-selfplay-phase-1-rework-plan.md)里给 Codex 的要求不再执行。

## 撤销范围

两个仓库在基线之后的提交全部属于下面 5 个任务（sim-front 33 个，sim-rl 7 个），没有混入其他工作。

| 任务 | 撤销的内容 |
| --- | --- |
| redblue-scenarios | sim-front 的程序化地图生成器 `tools/redblue/`、规范示例和红蓝对拍；sim-rl 的 `scenarios/redblue` 地图集、任务和评估 |
| redblue-learnability | 可学习性实验、验证集划分和评估口径 |
| standard-envs | sim-rl 的 `sim-rl-env` 包，即 Gymnasium 和 PettingZoo 接口，以及相关依赖 |
| wander-faction-perception | 行为树 wander 节点与模板，角色属性 `wander_area`、`wander_inertia`、`faction_sharing`，SplitMix64，start / reset 的 seed |
| team-selfplay | 守方变体生成、`map_area` 按规则筛选的编码 |

## 修复结果

- **方式：** 用新提交把文件恢复到基线，没有改写 Git 历史。被撤销的代码仍可从 sim-front d5ed52b、sim-rl c03d6bc 找回。
- **sim-front：** 93 个文件恢复（+120 / −12,419）。除 `docs/agent/` 外，与 25a234a 没有差异。
- **sim-rl（39d9f98）：** 58 个文件恢复（+81 / −4,084）。文件树与 323d326 完全相同。
- **环境：** 已删除两个包目录里残留的 Python 字节码，sim-rl 环境已按恢复后的锁文件同步，gymnasium、pettingzoo 和 stable-baselines3 不再安装。
- **交接记录：** 按流程冻结，继续留在 `docs/agent/` 作历史参考。其中提到的代码和地图已不在当前版本中。

## 验证

| 核对 | 结果 |
| --- | --- |
| 代码树比较 | sim-front 除 `docs/agent/` 外 0 个文件不同；sim-rl 0 个文件不同 |
| `./tools/verify.sh` | 65 个套件 PASS，0 个失败；pysim 697 passed |
| pysim.rl torch 测试 | 36 passed |
| sim-rl `uv sync --locked`、pytest | 107 passed；删除本地数据后复跑，结果相同 |
| 两个仓库的 `git diff --check` | 通过 |
| 被撤销版本保存的项目 | 用演示项目的副本在恢复后的代码上打开：被拒绝，`UNKNOWN_PROPERTY` 6 处，文件未改动 |
| 本地数据删除 | 「对用户的影响」列出的路径全部不存在；sim-rl `runs/` 从 63 项减到 50 项，其余内容未动；两个仓库的代码都没有引用这些路径 |

- **未运行：** `./tools/verify.sh --native`。它会在用户桌面打开真实窗口，而恢复后的 UI 代码与 25a234a 逐字节相同。
- **测试环境：** 没有打开浏览器，没有写入真实设置。
- **进程：** 面板（进程 27725）按用户指令用 SIGTERM 停止，5577、5578、8765 端口已释放。本任务没有操作 Godot 编辑器（进程 27659）；它的状态文件最后写入于 14:43:14，停止面板时它已退出。
- **日志：** `.godot/redblue-rollback/`（不入库）。

## 对用户的影响

1. **2026-11-20 之后保存的项目打不开。** 那段时间保存的角色节点含 `faction_sharing` 等属性，恢复后的编辑器按「未知属性始终拒绝」拒绝打开，不会改动文件。按 AGENTS.md，开发阶段没有必须保留的项目，这里不写迁移。
2. **编辑器和面板都已退出。** 下次启动时都会使用恢复后的代码。
3. **Git 之外的本地数据已按用户确认永久删除，无法恢复（共 1.95 GB）：**

| 位置 | 内容 | 大小 |
| --- | --- | ---: |
| sim-rl `data/` | v2、v3 地图集 | 163 MB |
| sim-rl `runs/` 的 13 个目录 | 训练结果、检查点、评估和审查复跑，其中 `redblue-learnability` 占 526 MB | 668 MB |
| sim-front `.godot/` 的 8 个目录 | 这些任务的验证与审查产物 | 1.2 GB |
| `/Users/zungya/Project/godotProject/redblue-demo` | 演示用的 2 张地图和脚本 | 292 KB |

- **`runs/` 的 13 个目录：** `redblue`、`redblue-learnability`、`redblue-learnability-phase-2`、`redblue-scenarios-phase-2`、`standard-envs-phase-1`、`standard-envs-phase-2`、`wander-faction-perception-phase-3`、`review-redblue-scenarios-phase-2`、`review-redblue-learnability-phase-2`、`review-standard-envs-phase-1`、`review-standard-envs-phase-2`、`review-wander-faction-perception-phase-3`、`editor-play`。
- **`.godot/` 的 8 个目录：** `redblue-scenarios`、`review-redblue-scenarios`、`review-redblue-learnability`、`review-standard-envs`、`wander-faction-perception`、`review-wander-faction-perception`、`team-selfplay`、`review-team-selfplay`。
- **保留：** sim-rl `runs/` 中其余 50 项，以及本任务的验证日志 `.godot/redblue-rollback/`。日志里用于探测的演示项目副本已一并删除。

## 交接与结论

清理完成。结果可以用下面两条命令直接核对，因此没有另外安排 Codex 复核：

```bash
git -C sim-front diff --name-only 25a234a HEAD -- . ':(exclude)docs/agent'  # 无输出
git -C sim-rl diff --name-only 323d326 HEAD                                  # 无输出
```

下一步由用户决定新的地图集收集方法。两个仓库都没有推送。
