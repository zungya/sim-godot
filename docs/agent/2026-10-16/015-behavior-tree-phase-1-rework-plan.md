# behavior-tree：阶段 1 验收与返工计划

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：返工（R1 使 AC1.4 不满足；R2、R3 一并修复）
- 依据：[计划](013-behavior-tree-plan.md)（交接时的提交 c07ca36）；[Codex 阶段 1 执行汇报](014-behavior-tree-phase-1-execution.md)
- Git 基线：c07ca363ea92e9e2f380f2949d79c69c58f649e2
- 审查目标：fca48f0d2ddc624f227f37e4070bb6bff9cb73b0（behavior-tree 阶段 1 执行提交）
- 下一接手者：用户向 Codex 下达返工指令后由 Codex 修复，完成后交回 Claude Code 复审

## 审查范围

c07ca36..fca48f0 的 54 个文件：

- core：新增 BehaviorTreeData（树的校验、规范顺序、格子遍历、冻结）与 BehaviorTemplates；PropertySpec 增加 route、behavior_tree 两种 kind；NodeTypes 的固定分类 behavior、behaviorTree 类型与角色新属性；SceneRules 的 REQUIRED_REFERENCE 与网格检查；SceneNode 冻结、SceneTransaction 与 NodeCodec 的复制；版本常量。
- sim：SimulationObservation 的三档观测；协议 v2。
- UI：Inspector 的只读摘要，场景树的 Behavior 标题；EditorContext 的等待提示。
- 测试：新增 behavior_format、behavior_format_ui 与 BehaviorFixture，修改 16 个现有套件、SimulationFixture、开发预览场景和 verify.sh。
- 文档：新增 behavior_tree.md；scene_format、sim_protocol、README、architecture、development、roadmap、fixture README、文档导航。

逐行阅读差异，对照计划的 P1–P14 与 AC1.1–AC1.12。另做五项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 把阶段 3a 写的协议参考模型改为 v2（三档观测、blocked、global 字段、当前地形格列表），随机生成 40 个 v7 项目，与命令行运行器逐字节比对；再做变异测试，确认比对能发现规则差异。
3. 用探针测试树与路线的各种畸形输入、运行时事务、缩小网格、磁盘读取。
4. 用 Python 示例客户端连接一个随机项目运行两回合。
5. 测量大地图上一次观测编码的耗时，供阶段 2 参考。

## 结论

返工。R1 是边界校验缺陷：行为树节点的 target 不是字符串时，校验代码报脚本错误，非法树反而被接受，并以空对象写入模型、节点文本和导出文件，AC1.4 不满足。R2（少了一条当前行为的测试）与 R3（外部读取方的校验清单不完整）范围很小，一并修复。其余 AC 满足，三档观测与协议 v2 经独立参考模型逐字节核对一致。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | 满足。节点 / 项目 / 导出 / 协议为 7 / 7 / 6 / 2，schema 同步；v6 项目只显示「仅支持 sim-project 格式版本 7。」且不打开；v6 节点文本报 VERSION；没有迁移分支；F5 预览目录为 `user://workspace_preview_v7` |
| AC1.2 | 部分满足，见 R2。版本拒绝集合改为 6、8、7.0、"7"、null，旧字段与旧类型的移除证明已按 P14 删除，未删除整套现行测试；但一条检查当前行为的用例被删除而不是改写 |
| AC1.3 | 满足。behavior 排在 signal 之后；右键创建的 behaviorTree 默认为巡逻守卫，没有显隐与画布标记；导出 name、root；被引用时删除被拒绝 |
| AC1.4 | **不满足**，见 R1。其余 30 种畸形的树（含未知或非字符串 type、缺字段、多字段、叶子带 children、组合缺 children、children 不是数组或元素不是对象、cell 分量数 / 类型 / 负数、ticks 与 max_distance 的类型和边界、key、action、装饰节点两个子节点、深层未知字段、各种 null）都返回正确的代码、完整路径与行号；200 个节点、16 层的边界正确；规范顺序、冻结与网格拒绝正确 |
| AC1.5 | 满足。角色新属性的顺序、默认值、分组、标签、sim 与计划一致；Controller 只有三项；REQUIRED_REFERENCE 在事务、Inspector 与磁盘文本中都生效；route 的字段、类型、范围、100 点上限、网格与缩小网格的整次拒绝都正确 |
| AC1.6 | 满足。界面套件用真实下拉、引用菜单与 Script 编辑覆盖；root 显示「根节点：selector · 在 Script 中编辑」，route 显示点数 |
| AC1.7 | 满足。见下方「协议 v2 黑盒核对」 |
| AC1.8 | 满足。hello.version 为 2；重跑记录逐字节相同；文档示例由 sim_protocol 套件逐字节比对；Python 示例客户端检查 v2 并完成两回合 |
| AC1.9 | 满足。编辑器 Output 每个行为树角色提示一次；命令行对非 formatInput 角色统一提示 |
| AC1.10 | 部分满足，见 R3。behavior_tree.md、协议、README、架构、开发、路线图、fixture README 与导航已更新，本地链接全部有效 |
| AC1.11 | 满足。编解码、存储、导出夹具通过 BehaviorFixture 包含全部 17 种节点、非空路线、global 与 pingpong；第二次保存字节稳定 |
| AC1.12 | 满足。用户数据目录只有 logs、objectdb_snapshots、shader_cache、vulkan 与 workspace_preview_v7；v7 清单版本为 7，节点版本为 7，包含固定节点 behavior |

### 协议 v2 黑盒核对

- 项目：`.godot/behavior-tree-review/p1/make_projects.gd` 随机生成 40 个 v7 项目。角色共 118 个：观测等级 local 33、map 39、global 46；控制方式 formatInput 85、behaviorTree 14、directInput 19；Layer 2 / 4 / 6 混合，27 个角色不勾选 IndependentOccupy；camera 与门的 Layer 随机；包含不占位的墙、ground / floor、未加载地形、多个地形重叠的格子。
- 参考模型：`protocol_model.py` 按 sim_protocol.md 的 v2 字段独立实现；`client_session.py` 启动真实的 run_sim.gd，每个项目运行两回合，前 6 个项目附带错误探针和 observe 查询（含非 formatInput 角色）。
- 结果：40 个会话全部通过，3,212 条消息与参考模型逐字节一致；3 次重跑记录相同。比对覆盖 1,478 条带 global 字段的观测；地形、角色、camera 的 blocked 两种取值都有；还覆盖了 34 次开门、160 次摧毁、2,016 处一格多地形。
- 变异测试（`mutations.py`）：6 种改动全部被发现。忽略观察者的 IndependentOccupy（15 个会话出现差异）、map 等级也附带 global（24）、地形按文档顺序优先排序（35）、打开的门仍算阻挡（10）、global 包含自己（25）、global 地形变化只取视野内（17）。

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R1 | `editor/core/scene/behavior_tree_data.gd:22` 的 `value.target == "cell"` 没有先判断类型（`ordered` 第 62 行同样）。节点文本中 at / move_to 的 target 为数字、数组、对象、布尔或小数时，Godot 报「Invalid operands 'int' and 'String' in operator '=='」，check 因脚本错误返回空字典，被当作合法；该节点在模型中变成 `{}`，保存的节点文本和 SceneExport 都输出 `{}`。通过 SceneTransaction.set_value 设置同样的树也会提交成功。复现：`.godot/behavior-tree-review/p1/probe_bounds.gd`、`probe_target.gd`。target 为 null 时已能正确拒绝 | 五种非字符串 target 都返回 PROPERTY_RANGE，定位到完整路径（如 `properties.root.children[0].target`）和行号；事务返回同样的诊断，模型和历史不变；全过程没有脚本错误。behavior_format 补文本与事务两条路径的用例 | Codex | 待修复 |
| R2 | `tests/verify_node_codec.gd` 删除了「旧版本节点只报一条 VERSION 诊断、消息精确、在场景规则之前拒绝」的独立用例。保留的版本循环只检查诊断中含有 VERSION，不再覆盖「只有一条诊断」和消息内容，与 AC1.2「当前行为的覆盖不减少」不符 | 把该用例改为版本 6：恰好一条诊断，代码 VERSION，消息「仅支持 sim-node 格式版本 7」 | Codex | 待修复 |
| R3 | `docs/scene_format.md`「外部读取与校验」逐类列出导出属性与需要检查的约束，但没有 behaviorTree 的导出属性（name、root），也没有本阶段新增的约束：Controller 为 behaviorTree 时 behavior 必须非空（REQUIRED_REFERENCE）、route 各点与树中 cell 参数在网格内。外部读取方按这一节实现校验会漏掉它们 | 在该节补上 behaviorTree 的导出属性和上述约束，树的结构规则可链接 behavior_tree.md | Codex | 待修复 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head fca48f0）：76 个套件共 9,623 项检查全部通过，日志中没有 SCRIPT ERROR / ERROR，总数与汇报一致；结束后用户数据目录只有引擎目录和 workspace_preview_v7。日志在 `.godot/behavior-tree-review/p1/full-native.log`。现有测试没有覆盖 R1，所以全量通过。
- 协议核对、变异测试、边界探针、Python 客户端运行记录都在 `.godot/behavior-tree-review/p1/`，不纳入 Git。
- `git diff --check c07ca36..fca48f0` 通过；变更文档的本地链接全部有效。

## 非阻塞说明

1. SimulationObservation.encode 对每个角色都计算 global 投影（含全图地形变化），即使只有 global 等级才输出。100 × 100 网格、100 个地形节点时，一次编码约 4–6 毫秒；视野 30 格、全向时约 7 毫秒。阶段 2 中行为树每次决策都要生成观测，建议只为 global 等级计算该投影，并在 AC2.8 的测量中关注这部分耗时。
2. root 的只读摘要显示根节点类型，没有显示计划中举例的节点数。计划写的是「例如」，不要求修改。

## 交接

- 执行者：Codex。只修复 R1–R3，按问题 ID 写返工汇报，以 `[Codex][rework]` 提交。
- 验证：修复后运行 `./tools/verify.sh --native` 与 `git diff --check`；汇报给出 R1 新增用例的数量与通过情况。
- 复审：Claude Code 聚焦 R1–R3 及受影响范围，复跑本单的边界探针与协议核对。复审通过后阶段 1 结束，再由用户下达阶段 2 执行指令。
