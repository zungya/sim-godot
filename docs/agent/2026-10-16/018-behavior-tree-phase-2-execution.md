# behavior-tree：阶段 2 确定性执行、寻路与记忆

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 已实现并验证，待 Claude Code 验收
- 依据：用户指令「开始阶段2」；[原计划](013-behavior-tree-plan.md)，计划交接提交 `c07ca363ea92e9e2f380f2949d79c69c58f649e2`；承接[阶段 1 复审](017-behavior-tree-phase-1-review.md)，R1–R3 已关闭
- Git 基线：`bbd58d12b2f804463bf9027f035b4c27c21f4889`
- 审查目标：实现、测试、正式文档、本汇报和索引同提交；实际 head 从本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 实现与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | BehaviorRuntime / BehaviorNavigation 位于 core，仅接收观察者获准的输入和自身状态。Simulation 为每角色建独立状态 / 游标，请求阶段先评估同刻角色，再统一 submit；reset 随内核重建 | behavior_simulation：同刻移动争用、共同摧毁目标、Priority 完成顺序、Quota 成本、原场景不变、宿主 / reset 确定性 | 已完成，待验收 |
| AC2.2 | selector 重新检查、sequence 续接 / 复位、四类装饰、空节点、根最多两次评估与 wait 兜底。结束 / 中断清理临时状态，保留冷却、巡逻索引 / 方向、角色记忆 | behavior_runtime：抢占 act / wait / patrol、sequence 失败重启、精确 wait / timeout / cooldown 截止、持久状态 | 已完成，待验收 |
| AC2.3 | 全部 17 类节点、三个 target 来源、last_enemy / forget、携带、act 可用性与结果；路线 loop / pingpong、停留、跳过不可达点、单点驻守、中断续接；chase / flee 的目标和平局 | behavior_runtime 71 项，含缺动作、不可达敌人 / 路线、巡逻有限扫描 | 已完成，待验收 |
| AC2.4 | 四向无权 BFS，第一步按 up / down / left / right；仅使用 Action 中的方向，不用 jump；目标格例外，占位无路时退回地形。flee 用反向多源 BFS 算到最近敌人的有向地形路径距离 | 导航的方向 / 耗时 / 平局、占位回退、地形无路、flee 绕行 / 无穷大；内核角色 / camera 避障、目标失败仍转向 | 已完成，待验收 |
| AC2.5 | local / map 使用 seen，global 使用 global；初始知识与逐次更新分离，home 保持初始位置，last_enemy 按最近曼哈顿距离 / 观测顺序 | 墙后敌人仅 global 追击；map 提前绕墙、local 看到后改道；视野外 timer 开门仅 global 立即改路；视野外知识保留与可见清空 | 已完成，待验收 |
| AC2.6 | 所有宿主经同一内核自动执行，删除 behaviorTree 等待提示，CLI directInput 仍 wait 并提示 | behavior_ui 的真实控件 / TCP / native 像素：移动、暂停、恢复、外部事件、reset、结束还原与数据隔离；真实 CLI 双向巡逻、无占位提示；两种协议宿主记录逐字节一致 | 已完成，待验收 |
| AC2.7 | behavior_tree.md 补齐评估、返回、复位 / 中断、感知、知识、寻路、巡逻和持久状态；README、格式 / 协议、架构、开发、路线图同步 | 文档对照原计划，本地链接与 diff 检查；版本仍为 7 / 7 / 6 / 2，root / route 继续 Script 编辑 | 已完成，待验收 |
| AC2.8 | 测量 100×100、9 个 Quota=5 的 map 巡逻守卫加 1 个 formatInput；处理阶段 1 观测性能建议；完整 native 验证 | 每 tick 协议计算中位数 31.86 ms，真实 TCP 往返中位数 33.44 ms；方法、样本、P95 见下方 | 已完成，待验收 |

## 实现边界

- [BehaviorRuntime](../../../editor/core/sim/behavior_runtime.gd) 不接收 Simulation 或完整世界。静态输入为网格、自身属性、树与初始已加载地形；local 不读取初始地形，map / global 仅取相对自身占位的阻挡格。后续数据来自与 formatInput 共用的 SimulationObservation。构造时复制静态属性和树，调用方之后修改源数据不会污染运行实例；每角色、每节点状态独立，不修改文档、历史或项目。
- 临时状态为进度 / 计时 / 待取动作结果，持久状态为巡逻 / 冷却，记忆属于角色。选择动作立即结束评估；新旧进行中路径差集清理被抢占节点。无动作的根只再评估一次。零步 chase 路径（敌人与自己同格）选 wait 并进行中，已在正式规则中说明，供复审核对。
- [BehaviorNavigation](../../../editor/core/sim/behavior_navigation.gd) 的四向顺序同时供 Simulation.MOVES 使用。BFS 返回步数和确定的第一步；flee 距离只用地形，合法候选还排除感知占位。未知 / 已知可通行格的寻路语义相同，以阻挡格集合保存知识。
- 内核持有独立行为树事件游标，协议游标和 observe 不受影响。任何宿主输入名单均不能接管行为树；动作仍经 submit 锁定目标 / 成本，结算规则未改。
- 处理[阶段 1 复审非阻塞说明 2](017-behavior-tree-phase-1-review.md#非阻塞说明)：仅为 global 计算完整投影 / 地形变化；当前地形以视野与各地形的较小集合求交，再按 y、x、文档顺序输出。协议字段、数组顺序和字节契约保持不变。

## 验证

```sh
./tools/verify.sh --native
git diff --check
```

Godot 4.7.2 资源导入通过，50 个 headless、30 个 native，共 80 个套件、9774 项检查，0 失败；最终日志无 SCRIPT ERROR / ERROR。完整日志为 `.godot/behavior-tree-2/full-native.log`，套件日志归档为同目录 `verification-final/`，摘要为 `verification-summary.json`。新增 behavior_runtime 71 项、behavior_simulation 25 项、behavior_ui 的 headless / native 各 9 / 10 项；现有 sim_runner 为 31 项，其余现行测试保留并通过。新增脚本及 uid 还自动增加 project 套件的 10 项资源检查。新套件已登记 verify.sh，uid 由导入生成。

局部开发修正了夹具的宿主输入名单、camera 的 Layer、两个 UI 角色的创建 / 放置顺序，以及 native 像素采样位置；最终复核还补了构造输入的快照复制与源数据后续修改回归，随后重跑受影响套件与完整 --native；对应局部验证与最终全量均通过。未修改窗口控制或显示设置，未运行 --display。变更 Markdown 本地链接与 `git diff --check` 通过。

## 性能测量

机器为 Apple M5、macOS 26.5、Godot 4.7.2 headless。项目位于 `.godot/behavior-tree-2/benchmark-project`，uid 为 `837fa73b-f64b-477b-93c3-4f820fb5837d`：100×100 网格；9 个 Quota=5、map、默认巡逻守卫，默认视野 5 / 90° / 贴身 1；每人一条水平 8 格、无停留的双点循环路线；1 个 Quota=1、仅 wait(1 quota) 的 formatInput。另有 100 个 ground 节点共 10000 格，Layer=1，角色 Layer=2；角色同阵营、路线不相交。每 tick 实际完成 45 次行为移动，外部请求间隔恰为 60 单位。

预热 20 tick，收集 200 tick，统计中位数和最近秩 P95。每 tick 计算在独立 headless 探针内计时运行器复用的协议路径：actions 解析、内核推进、行为评估、观测 / 世界事件构造和 request 编码，不含网络。往返启动真实 run_sim.gd 子进程，经 127.0.0.1 TCP，用 Python perf_counter_ns 从发送 actions 到收到并解码下一条 request 计时。两项顺序运行，没有并行验证；所有移动成功，运行前后项目全部文件内容指纹一致。

| 项目 | 中位数 | P95 |
| --- | --- | --- |
| 每 tick 协议路径计算 | 31.86 ms | 33.04 ms |
| 真实 CLI TCP 往返（每请求 1 tick） | 33.44 ms | 34.52 ms |

同目录 `benchmark.gd` 生成项目并测核心路径，`benchmark_cli.py` 测真实 CLI；参数、原始样本和统计为 `benchmark-kernel.json` / `benchmark-cli.json`，日志为相应 `.log` 和 `benchmark-cli-stderr.log`。数值描述此巡逻场景，不是所有地图 / 追击 / 逃跑的性能上限。

另在同一初始场景对比基线 `bbd58d1` 的观测实现与当前实现，每档预热 20、测量 200 次，观测输出逐字节相同：

| 观测等级 | 优化前单次中位数 | 优化后单次中位数 |
| --- | --- | --- |
| local | 9.171 ms | 0.508 ms |
| map | 8.958 ms | 0.504 ms |
| global | 9.018 ms | 8.706 ms |

脚本为 `benchmark_observation.gd`，基线源为 `baseline_observation.gd`，结果 / 日志为 `benchmark-observation.json` / `.log`。global 仍计算全图变化，local / map 省去该扫描。全部探针、测量项目和日志位于 .godot，不纳入 Git。

## 交接

仅执行阶段 2，未实现阶段 3 的树形编辑器、模板菜单、路线工具 / 绘制或运行状态面板。原计划和阶段 1 交接记录保持冻结。请 Claude Code 以基线到本汇报引入提交的真实范围独立验收 AC2.1–AC2.8，重点用参考模型核对返回 / 中断语义、巡逻有限扫描、方向 / 目标平局、观测权限及所有宿主的逐字节动作记录；通过后再由用户下达阶段 3 指令。
