# behavior-tree：阶段 3 编辑界面与增补回归执行汇报

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现与验证完成；待 Claude Code 独立验收
- 授权：用户「开始阶段 3，按 013 计划和 021 增补执行」
- 依据：[013 计划](013-behavior-tree-plan.md)（交接时提交 c07ca363ea92e9e2f380f2949d79c69c58f649e2）的阶段 3、[021 增补](021-behavior-tree-phase-3-plan.md)（提交 2817af0c8c5528d55aa573c670dd884f77eca111）；[阶段 2 验收](019-behavior-tree-phase-2-review.md)与[文档修正](020-behavior-tree-claude-fix.md)
- Git 基线：2817af0c8c5528d55aa573c670dd884f77eca111
- 审查目标：代码、测试、正式文档、索引与本汇报同提交；实际 head 由本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code（独立审查 AC3.1–AC3.6）

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC3.1 | BehaviorTreeEditor 用中文树形列表显示全部 17 类节点及参数摘要。分组菜单添加子节点、套父节点、删除子树、上移 / 下移、更换类型、参数编辑均通过完整 root 的一次事务提交。根不能删除；组合 / 装饰互换保留子树，子节点数不允许的类型变更拒绝；新类型参数采用计划默认值。严格整数、目标格、200 节点 / 16 层拒绝后恢复模型显示，身份与历史不变。运行中仍可选择查看，全部编辑入口只读 | behavior_tree_ui：真实菜单、树选择与表单、逐操作 undo / redo、拒绝恢复、大小窗口、运行只读；headless / native 各 57 项 | 已完成，待独立验收 |
| AC3.2 | 顶部模板菜单列出巡逻、巡逻守卫、定点守卫、逃跑者，整棵替换为独立模板容器；一个撤销步骤 | behavior_tree_ui：四种模板分别用真实菜单替换并逐个撤销 / 重做 | 已完成，待独立验收 |
| AC3.3 | RouteEditor 列出编号、坐标与停留 tick，可修改、删除、排序、清空。CanvasTools 注册仅角色可用的「路线」，点击追加、拖动移动，松开一次提交，Esc / Script 切换取消；重合点命中最上方绘制的编号，保留对应停留 tick。越界 / 非整数 / 第 101 点拒绝，身份与历史不变。MapScene 用统一路线条目绘制编号点和连线、命中点；循环连回起点，角色或祖先隐藏时不画且禁用工具 | route_ui：真实输入、单步 undo / redo、预览与隐藏输入、边界 / 数量拒绝、大小窗口、保存重开、显隐；native 像素核对编号 / 圆环 / 连线 / 循环闭合与往返差异；headless 53 项、native 56 项 | 已完成，待独立验收 |
| AC3.4 | SimulationPanel 监听选择和运行信号，通过 Simulation.behavior_state / BehaviorRuntime.snapshot 读取独立快照，显示所选行为树角色的树名、中文进行中路径与记忆。选择其他控制方式隐藏这些信息；运行中继续绘制路线，编辑只读，结束恢复。内核只新增查询接口，未改变决策、感知或协议 | route_ui：树名「巡逻守卫」、路径「选择 › 顺序 › 追击」、记忆 last_enemy = (14, 7)、快照隔离、切换选择与停止恢复、native 运行路线像素；场景快照和历史不变 | 已完成，待独立验收 |
| AC3.5 | README、behavior_tree、architecture、development、roadmap 同步；新增两个套件登记 verify.sh。behavior_format_ui 的两项摘要预期更新为实际编辑器，Script / 拒绝 / 行号覆盖保留；character 的工具预期增加 route | 全量 84 个套件、10,395 项检查、0 失败，见下节 | 已完成，待独立验收 |
| AC3.6 / R4、R5 | behavior_runtime 新增恰好 2 项契约回归：往返三点、不能向右、selector[patrol, act(down)] 的前五次结果为 wait / wait / wait / down / up；forget + cooldown + 不可用 pick 的第一次结果 wait 且记忆为空，第二次为 up 且重新记录敌人。分别区分「每次检查全部路线点」与「根再评估前重新记录敌人」两种不同实现。D6 保留现有扫描规则 | behavior_runtime 从 71 增至 73 项；局部与全量均运行。choose、_patrol、记忆更新与评估算法没有修改 | 已完成，待独立验收 |

## 实现边界

- 新控件及路线行使用相邻静态 .tscn；菜单只将数据填入预先声明的分组。中文名称、摘要与界面创建默认值集中在 UI 的 BehaviorTreePresentation，核心格式仍由 BehaviorTreeData / PropertySpec 登记与校验。
- 控件绑定冻结节点，只保留树选择路径；提交时复制候选，经 InspectorPanel → EditorContext.edit_in → SceneTransaction。RouteTool 只保留手势索引与预览坐标，经 EditorContext.edit 提交；不直接写模型、历史或草稿。
- CellTarget 增加派生的 node_type，CanvasTools 用登记的 types 限定路线工具只对 character 提供。工具按钮仍从静态模板实例化，并通过 EditorActions 分派。
- 运行状态查询返回路径类型与复制的记忆，中文转换只在 UI；不访问其他模块私有字段，不把运行状态写回初始模型。节点 / 项目 / 导出 / 协议版本保持 7 / 7 / 6 / 2。

## 验证与偏差

- 最终 `./tools/verify.sh --native`（Godot 4.7.2，包含所有最终代码与测试）：52 个 headless、32 个 native，共 **84 个套件、10,395 项检查，0 失败**；导入及每个套件日志均无 SCRIPT ERROR / ERROR。完整日志 `.godot/behavior-tree-3/full-native.log`，逐套件冻结副本 `verification-final/`，统计 `summary.json`。
- 局部验证：behavior_runtime 73 项；behavior_tree_ui 57 / 57 项；route_ui 53 / 56 项、behavior_format_ui 10 / 10 项、character 74 / 77 项均通过。最终全量包含所有最新代码和测试。
- 开发中修正了 GDScript 局部变量类型推断；UI 测试修正了撤销 / 重做后选择路径、删除 / 清空后的夹具状态，以及树名断言（应读取实际树名）。首轮全量发现 project 的静态节点路径检查失败：分组 PopupMenu 被 reparent；已采用静态 Button + PopupMenu 的父子结构，通过 add_submenu_node_item 绑定子菜单，保留 .tscn 中全部路径；直接绑定其他父节点下的子菜单也被 Godot 拒绝，调整静态布局后 project 3,768 项及两个原生 UI 套件全部通过。相关失败均立即终止对应套件，修正后重跑；内核巡逻 / 记忆规则保持不变。
- 第二轮全量仅 native_terrain_editing 的原生焦点检查失败（未能获得主窗口焦点，连带失焦取消检查失败）；同一套件首轮通过，随后单独复跑 `./tools/verify.sh --native terrain_editing` 的 29 / 34 项全部通过，没有改动该套件或地形实现。保留失败日志 `.godot/behavior-tree-3/native-terrain-focus-failure.log`、整轮日志 `full-native-focus-failure.log` 与复跑 `terrain-focus-rerun.log`；最终全量结果以 `full-native.log` 为准。
- `git diff --check` 通过；7 份变更 Markdown 的 167 个本地链接与锚点检查通过，结果在 `.godot/behavior-tree-3/document-links.json`。
- 没有计划范围偏差。没有修改冻结的 013、019、020、021 交接文件。

## 交接

请 Claude Code 以本汇报引入提交为 head、上述基线为 base，逐项独立审查 AC3.1–AC3.6，重点核对真实输入 / 原生绘制、每次操作单步撤销、拒绝后身份和历史不变、运行快照和初始文档隔离，以及 R4 / R5 两项回归能区分增补列出的另一种读法。实现与测试通过不代替独立验收；未向其他聊天自动发送消息。
