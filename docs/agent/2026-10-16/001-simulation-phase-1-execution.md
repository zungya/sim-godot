# simulation：阶段 1 执行汇报

- 任务 ID：simulation
- 日期：2026-10-16（Asia/Singapore；执行跨日）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 已实现并完成验证，待 Claude Code 验收
- 依据：用户授权执行[simulation 计划](../2026-10-15/019-simulation-plan.md)的阶段 1；计划交接提交 `4bc0a36f3831893401fb5278a3e93717977a72aa`
- Git 基线：`4bc0a36f3831893401fb5278a3e93717977a72aa`
- 审查目标：代码、测试、正式文档、本汇报和索引同一提交；实际 head 从本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1 | character 删除整个 destory 组；camera / detection 改为 enemy_enter_event_trigger 与 enemy_exit_event_trigger；Action 增加仅有 name 的 jump，固定排在 destroy 之后，Inspector 显示「由 jump 决定」。节点 / 项目 / 导出版本为 6 / 6 / 5，预览目录为 workspace_preview_v6 | scene_model、node_codec、project_storage、project_manager、scene_export、character；旧 v5 项目在加载节点前只报告一条版本错误 | 已完成 |
| AC1.2 | core/sim/Simulation 仅接收 SceneExport.encode 结果，深拷贝独立运行数据，不读取 SceneDocument 或 UI / state。重复输入产生相同位置、朝向、时刻和各角色事件记录；运行动作不写入文档、历史、磁盘 | simulation 的输入隔离与重复运行；simulation_ui 的模型快照、节点身份、历史、保存点和文件指纹对照 | 已完成 |
| AC1.3 | 使用每 tick 60 个整数单位（Quota 1–5 的分母最小公倍数），调度比较全为整数；耗时 c 在 t+c/q 完成。同一时刻先按 Priority 结算全部动作，再请求动作；提交意图不改变决策世界 | simulation：Quota 1–5 六个 tick 的完整请求时间线、100 quota 长动作、执行期间拒绝替换及逆序提交 | 已完成 |
| AC1.4 | 完成时转向并判断移动；墙、关门、角色或同 Layer camera 阻挡以及越界均原地转向、失败并耗时；物品 / 默认 camera / ground 可同格；占位共用 CellOccupancy 的独立占位与位交集规则 | simulation：抢格、互换、两种 Priority 的尾随、隐藏墙 / 门、32 位 Layer、IndependentOccupy | 已完成 |
| AC1.5 | CharacterVision.compute 改为纯数值接口，编辑预览和运行共用；运行视野按实际位置、朝向、地形遮挡缓存，MapScene 绘制运行标记和选中角色视野 | character_vision、character_vision_ui、simulation；native simulation_ui 检查人形位置和转向后的视野填充像素 | 已完成 |
| AC1.6 | 顶部三个按钮与 Run 菜单共用 simulation.run / pause / stop；运行前提交表单、应用草稿并检查地图与场景诊断；失败写状态栏和 Output；暂停阻止时间和输入，运行继续，结束丢弃运行数据 | simulation_ui：真实菜单和按钮、无地图 / 草稿 / 场景错误拒绝、暂停与恢复、执行中结束 | 已完成 |
| AC1.7 | Inspector、树、Script、地形卡片、工具与动作界面锁定；EditorContext 拒绝事务、历史、放置、帧、地图集合变更，ProjectController 拒绝运行中创建地图。保存 / 导出仍操作初始文档；切地图、关闭项目先停止 | simulation_ui：实际只读输入、禁用动作、公共 API 直接绕行、其他地图事务、保存 / 导出、地图页签切换与关闭；editor_state、document_edgecases 回归 | 已完成 |
| AC1.8 | InspectorDock 静态包含「运行」页；开始显示，结束恢复原页签；每次新输入自动选中角色并切回运行页，按 Priority 逐个询问。显示时间、状态、角色、阵营、Quota、物品、结果、动作耗时。三种交互动作显示但禁用并提示阶段 2 | simulation_ui：两角色真实点击、等待期间冻结、从 Inspector 自动返回、255 码位名称、960×600 / 1440×900 布局、常驻画布与纹理保留。信息区可滚动，顶部状态最多两行并保留完整 tooltip；开始运行会退出隐藏停靠栏的专注模式 | 已完成 |
| AC1.9 | patrolNpc / formatInput / algorithm 暂时选择 wait，开始各输出一次说明；无待输入时由 SimulationSession 按每秒 4 tick 推进，状态栏与运行页同步 | simulation 的三种控制方式与精确节奏；simulation_ui 的实时时钟与 Output 提示 | 已完成 |
| AC1.10 | 同步 scene_format、README、architecture、development 与开发底图说明，写明时间、完成时生效、冲突、失败耗时、运行锁与模块边界 | 文档审查与本地链接检查 | 已完成 |
| AC1.11 | 新增 simulation / simulation_ui，并在 verify.sh 登记 headless / native；往返数据包含进入 / 离开两个引用和 jump；保留第二次保存字节稳定检查 | 最终 `./tools/verify.sh --native`：61 套件、8907 检查、0 失败；资源导入及 git diff --check 通过 | 已完成 |
| AC1.12 | 完整验证通过后才清理旧预览；保留引擎目录，随后原生运行 F5 配置的 main_scene 并保存 / 重载 v6 预览项目 | 下方清理记录；F5 入口探针 17 检查、0 失败 | 已完成 |

## 实现与模块边界

- [Simulation](../../../editor/core/sim/simulation.gd) 持有运行节点、精确时间、待决策角色、意图和独立事件记录。advance_to 在需要输入时停下；submit 只提交意图。CharacterVision 使用纯数值计算，占位共享 CellOccupancy。事件、拾取、摧毁、跳跃与检测仍留在阶段 2。
- [SimulationSession](../../../editor/state/simulation_session.gd) 负责墙钟节奏、暂停和当前输入角色；EditorContext 持有它并负责生命周期、前置校验与编辑锁。墙钟累积使用浮点，转换为整数时间预算；动作时刻和结算比较均不使用浮点。
- [SimulationPanel](../../../editor/ui/panels/simulation_panel.tscn) 是静态运行页，观察 context 的运行信号；Workspace 只管理页签出现 / 恢复及动作组装。MapScene 从运行数据取角色位置和朝向，从编辑文档取显示属性；MapView 始终常驻。
- 全量回归暴露了损坏场景修复成功时的通知顺序问题：诊断刷新曾先于文档替换，树仍是没有显隐按钮的原文轮廓。现在先装载纹理、恢复选择、发送 document_replaced，再发布诊断；不以生命周期守卫跳过缺失按钮。document_edgecases 补充修复后的显隐 / Script 双按钮检查。

## 验证与偏差

最终完整命令：

```sh
./tools/verify.sh --native
```

结果：37 个 headless、24 个 native 套件，共 **8907 检查、0 失败**，另含成功的资源导入。最终聚合日志为 `.godot/simulation-phase-1/full-native.log`，逐套件日志已保留到 `.godot/simulation-phase-1/verification-final/`。新增 simulation 为 188 检查；simulation_ui 为 headless 54、native 56 检查。

局部验证包括 `./tools/verify.sh --native document_edgecases`（两种模式各 49 检查）及 simulation / simulation_ui、格式、存储、导出、character 与视野套件。初次全量中的两个失败均为上述损坏场景修复通知顺序问题，修复并补回归后重跑完整验证。之后为运行页补充滚动布局与长名称验证，又运行了最终完整验证。局部开发遇到的类型化数组分支和 headless 弹出菜单定位问题均已修正。

`git diff --check` 与修改文档的本地链接检查通过。没有修改窗口控制或显示设置，因此未运行 `--display`。自动验证未输出截图，日志和探针均放在 `.godot/`。

实现范围没有偏离阶段 1；阶段 2 的 camera 帧循环、检测 / 事件 / timer、pick / destroy / jump 及阶段 3 的外部接口未执行。

## P19 清理与 F5 入口验证

清理时间：2026-10-16 00:27:51 +08，晚于最终完整验证成功。

范围仅为 `/Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/`。停止该项目旧预览游戏进程 PID 33555，保留 Godot 编辑器 PID 50902。

| 删除前目录 | 文件数 | 字节数 | 结果 |
| --- | --- | --- | --- |
| workspace_preview_v5 | 12 | 214775 | 已删除 |
| 实际测试残留 | 0 | 0 | 当时不存在匹配测试夹具命名的残留目录 |

`logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 均保留，清理前后各目录的 device / inode 相同。清理脚本没有删除或手工改写引擎数据，也没有删除其他项目。完整清单、被停止进程和前后目录身份记录在 `.godot/simulation-phase-1/cleanup-audit.json`。

随后在原生窗口运行 `.godot/simulation-phase-1/check_f5.gd`：读取并实例化 project.godot 为 F5 配置的 `res://tests/scenes/workspace_preview.tscn`，经公开 project.save 动作保存后重载。17 检查通过，确认 `user://workspace_preview_v6` 已创建项目版本 6、十个节点均为版本 6，包含 Event，网格为 45×45。日志为 `.godot/simulation-phase-1/f5-native.log`。未修改或重建仓库底图。

## 交接

请 Claude Code 以基线 `4bc0a36f3831893401fb5278a3e93717977a72aa` 到本汇报引入提交的真实范围，独立验收 AC1.1–AC1.12，重点复核精确时间、同刻结算 / 请求顺序、编辑锁、原始模型隔离、损坏场景修复通知顺序与 P19 清理记录。本次为实现与验证完成，尚非独立验收通过；阶段 2 等待阶段 1 验收及用户后续指令。
