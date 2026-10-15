# simulation：阶段 2 执行汇报

- 任务 ID：simulation
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 已实现并完成验证，待 Claude Code 验收
- 依据：用户授权执行 [simulation 计划](../2026-10-15/019-simulation-plan.md)的阶段 2；计划交接提交 `4bc0a36f3831893401fb5278a3e93717977a72aa`；承接[阶段 1 验收单](002-simulation-phase-1-review.md)
- Git 基线：`be181dabed351754186bde77aebf8ffa52eb234e`（阶段 1 验收提交；实现提交为 `6a816701781bd51f8278652733e2b37ae6ecf76c`）
- 审查目标：代码、测试、正式文档、本汇报和索引同一提交；实际 head 从本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | camera 从 tick 0 第一帧开始循环，整数交界先切换全部帧；持续时间之和使用 64 位整数。画布绘制每个可见且未被摧毁 camera 的当前帧，与选择无关 | simulation_phase_2 检查不等长帧、多 camera、边界、循环和超过 32 位的周期；native simulation_phase_2_ui 检查两个未选 camera 的填充、切帧清除、循环与摧毁后清除 | 已完成 |
| AC2.2 | camera / detection 按源文档顺序、角色 Priority 更新独立进入状态；初始进入、离开、重入分别触发，停留不重复，同阵营不触发；每个分数时刻动作结算后也检测。被摧毁 camera 停止检测，不补离开事件 | simulation_phase_2：Quota 5 在 tick 1/5、2/5 穿过单格范围，重入与停留；tick 0 多角色 / 多源顺序；隐藏源仍检测；交界旧帧不误报；camera 摧毁后的日志为空 | 已完成 |
| AC2.3 | eventTrigger 的 events 与 signalEvent 的 signals 顺序立即执行；passEvent 永久打开所有绑定的已加载地形群，立即影响占位和视野；noticeCli 带 tick / 事件名 / 目标名输出 | 内核测试验证同刻切帧进入 → 开门 / 两条 notice → timer → 移动 / 离开；UI 测试检查真实 Output 的初始通知、分数 tick 文字和开门日志，native 检查门的较淡填充；开门前后通行与视野均验证 | 已完成 |
| AC2.4 | timer 在 interval 的正整数倍 tick 按文档顺序执行 events；切帧检测先于 timer，timer 先于动作结算 | simulation_phase_2 覆盖 interval 2 / 3、共同倍数、tick 0 不触发，以及同刻帧 / 事件 / timer / 动作顺序；UI 用 timer 开门后通行 | 已完成 |
| AC2.5 | pick 锁定脚下首个可拾取物品；destroy 按 camera → object → 已加载 terrain、同类文档顺序锁定目标 / 单格；jump 锁定首个 S 的 E。耗时来源与完成时检查符合计划，目标消失或 E 被占均失败且耗满时间；成功移除目标并立即触发绑定事件 | 内核测试覆盖不可拾取物品、逆序提交争抢、同类多目标、同阵营摧毁、未加载地形、单格保留、目标消失不改选、两种 Priority 的 jump 终点占位与 S=E；UI 实际点击三种交互，检查标记 / 填充移除、目标耗时、暂停、结果和事件 | 已完成 |
| AC2.6 | Output 按执行顺序记录检测、触发链、事件、timer、开门及交互结果；携带列表保存稳定 id，页签显示名称；最后动作结果独立于后续 notice / 检测保存 | simulation_phase_2 检查角色相关事件和确定性；simulation_phase_2_ui 检查「钥匙」名称、pick / destroy / jump / wait 结果、日志类别、通知顺序与精确分数 tick；阶段 1 UI 回归继续通过 | 已完成 |
| AC2.7 | scene_format 写明完整时刻顺序、检测状态、触发链、timer、交互锁定与失败；README、architecture、development 同步运行操作与模块边界；新增套件登记到 verify.sh | 完整 `./tools/verify.sh --native`：64 套件、9108 检查、0 失败；资源导入、git diff --check 和本地文档链接检查通过 | 已完成 |

## 实现与模块边界

- [Simulation](../../../editor/core/sim/simulation.gd) 继续只接收 SceneExport.encode 的有效结果并深拷贝。新增运行帧、检测成员、打开状态、对象移除标记与意图目标。移除对象保留 id / 名称元数据，供携带列表及已锁定动作的失败说明使用，exists 决定其是否仍参与世界。
- 内核生成纯数据日志，由 drain_logs 交出；[EditorContext](../../../editor/state/editor_context.gd) 在初始化和每次推进后添加精确 tick，经 log_message 交给 OutputPanel。tick 0 的进入通知不会丢失，core 不依赖 state 或 UI。
- [SimulationPanel](../../../editor/ui/panels/simulation_panel.gd) 使用 available_actions 的目标耗时 / 可用性、carried 的名称及 last_action。检测和 notice 追加到角色事件列表后仍保留上个动作。
- [MapScene](../../../editor/ui/canvas/map_scene.gd) 从运行状态读取当前帧、地形格、对象存在性与开门状态；颜色、opacity、visible 仍读编辑文档。运行格子几何缓存保留快照，单格原地删除会重新构建；结束后恢复编辑数据。

## 验证与偏差

专项命令：

```sh
./tools/verify.sh --native simulation simulation_ui simulation_phase_2 simulation_phase_2_ui
```

已通过：simulation 188、simulation_ui headless 54 / native 56、simulation_phase_2 106、simulation_phase_2_ui headless 39 / native 52，共 595 检查、0 失败。阶段 2 native UI 包含 13 项像素检查，自动验证不输出截图。聚合日志为 `.godot/simulation-phase-2/targeted-final.log`。

最终完整命令为 `./tools/verify.sh --native`：Godot 4.7.2，39 个 headless、25 个 native 套件，共 **9108 检查、0 失败**，资源导入成功，日志没有 SCRIPT ERROR / ERROR。聚合日志位于 `.godot/simulation-phase-2/full-native.log`，逐套件日志保存在 `.godot/simulation-phase-2/verification-final/`，汇总为 `.godot/simulation-phase-2/verification-summary.json`。完整回归一次通过。

`git diff --check` 与本次修改文档的本地链接检查通过；新增脚本的 `.gd.uid` 已随资源导入生成并纳入本次提交。

局部 UI 验证曾因测试误用中文默认名称、并要求显式保存不更新项目清单指纹而失败；已按既有名称和保存语义修正断言。保存前检查文档、历史、保存点、节点文件与指纹均未被运行动作改变；显式保存后允许正常发布新清单 revision，确认节点文件路径 / 原文、文档和历史仍相同，并以新的保存指纹验证结束恢复。没有更改 ProjectStorage 的保存行为。

实现范围与阶段 2 一致。节点 / 项目 / 导出版本保持 6 / 6 / 5；P19 清理和 v6 预览已在阶段 1 完成，本阶段不重复执行。未修改窗口控制或显示设置，未运行 `--display`。外部控制接口、按角色的信息协议、巡逻 / Algorithm、战斗 / 奖励、Mask / area 运行语义仍留待后续计划。

阶段 1 验收的两项非阻塞说明保留：运行前仍应用全部地图草稿；Quota 仍为 1–5，若未来扩大到 7 或以上须重新审视时间单位。当前没有新增需要用户决定的范围变更。

## 交接

请 Claude Code 以基线 `be181dabed351754186bde77aebf8ffa52eb234e` 到本汇报引入提交的真实范围，独立验收 AC2.1–AC2.7，重点复核同刻与分数时刻检测顺序、触发链立即生效、目标锁定与失败耗时、单格缓存失效、Output 顺序和运行数据隔离。本次交付为实现与验证完成后的待验收交接，不代替独立验收结论。
