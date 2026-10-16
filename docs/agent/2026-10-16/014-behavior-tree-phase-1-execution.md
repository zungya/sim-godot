# behavior-tree：阶段 1 格式、观测等级与协议 v2 执行汇报

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 已实现并完成验证，待 Claude Code 验收
- 依据：用户授权执行[behavior-tree 计划](013-behavior-tree-plan.md)阶段 1，计划提交 `c07ca363ea92e9e2f380f2949d79c69c58f649e2`；承接[run-polish 验收](012-run-polish-review.md)
- Git 基线：`c07ca363ea92e9e2f380f2949d79c69c58f649e2`
- 审查目标：代码、测试、正式文档、本汇报和索引同提交；真实 head 由本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 实现与验证 | 状态 |
| --- | --- | --- |
| AC1.1 | 节点 / 项目 / 导出 / 协议为 7 / 7 / 6 / 2，schema 和 F5 目录同步。project_manager 验证 v6 项目只报告「仅支持 sim-project 格式版本 7。」且不打开；node_codec 明确拒绝 v6。无迁移分支 | 已完成 |
| AC1.2 | 按 P14 清理旧版本、旧字段及旧类型移除证明，保留通用未知字段拒绝和现行功能覆盖；具体清单见下方 | 已完成 |
| AC1.3 | behavior 固定分类在 signal 之后，behaviorTree 仅有 name / root，无显隐 / 标记，默认巡逻守卫；引用通过通用 node_ref 接入，删除时拒绝并指出引用者。scene_layers、behavior_format_ui、scene_model / export 验证 | 已完成 |
| AC1.4 | behavior_tree 校验严格字段、全部 17 种节点与参数、装饰子节点数、target / cell 配对、200 节点 / 16 层、网格范围；规范键顺序并递归冻结。behavior_format 验证拒绝、边界、往返、精确嵌套路径 / 行号、缩网格拒绝；UI 验证 Script 应用与失败保留 | 已完成 |
| AC1.5 | 角色新增 observation_level、behavior、route、route_mode，顺序 / 分组 / 标签 / sim 与默认值同步；controller 仅三项。REQUIRED_REFERENCE 拒绝空树引用，路线严格校验且缩网格不裁剪。scene_model、behavior_format、UI 验证失败模型身份与历史不变 | 已完成 |
| AC1.6 | 三个下拉与行为树引用控件接入通用 Inspector；root / route 为只读摘要。新 UI 套件用真实菜单、下拉、CodeEdit 与 Apply 验证合法树 / 路线、非法嵌套参数 / 目标格、行号与单步撤销 | 已完成 |
| AC1.7 | seen.terrain 改为当前视野内已加载格（y / x / 文档顺序），seen 角色 / camera 增加 blocked；只有 global 增加全图其他角色、携带、现存物品 / camera 和地形变化；world.state 保持原身份 / exists / 变化格式。sim_observation 覆盖三档、阵营 / 独立占位 / Layer、移除、视野外变化及只读查询 | 已完成 |
| AC1.8 | TCP hello 为 v2，每角色独立采用等级；完整协议示例重新生成并逐字节验证；既有两次会话 / reset 确定性、observe 不消耗游标保留。Python 示例检查 v2，实际两回合成功，记录见下方 | 已完成 |
| AC1.9 | behaviorTree 在阶段 1 仍自动 wait；编辑器 Output 每角色提示一次，CLI stderr 同样提示一次。simulation_ui / sim_runner 使用有效树引用的角色验证 | 已完成 |
| AC1.10 | 新建 behavior_tree.md，README、格式 / 协议、架构 / 开发、路线图与导航同步，仅描述当前格式；模板由 core/scene 提供四种独立容器 | 已完成 |
| AC1.11 | 编解码 / 存储 / 导出共用包含全部节点类型的非默认树、非空路线、global 等级与 pingpong 模式，沿用完整往返 / 冻结 / 第二次保存字节稳定检查；新套件登记 verify.sh。完整 --native 的 76 个套件、9623 项检查全部通过 | 已完成 |
| AC1.12 | 最终全量通过后按 P13 删除 v6 预览；清理时没有测试残留，引擎数据快照一致。运行 F5 主场景创建 v7 目录，再通过该场景的公共保存接口确认项目 / 节点版本 7 与固定 behavior；清单见下方 | 已完成 |

## 实现边界

- [BehaviorTreeData](../../../editor/core/scene/behavior_tree_data.gd) 负责纯树数据的校验、规范字段顺序、坐标遍历和冻结；[BehaviorTemplates](../../../editor/core/scene/behavior_templates.gd) 提供巡逻、巡逻守卫、定点守卫、逃跑者。当前不含执行、寻路或记忆状态。
- PropertySpec 增加两种 kind，canonical 统一复制容器并规范树 / 动作；SceneTransaction 和 NodeCodec 的磁盘补默认值均复用它，避免 root 默认值共享。SceneRules 在场景边界处理网格与必选引用，SceneNode 冻结树的节点 / children 及路线的数组 / 行。
- SimulationObservation 同时服务 formatInput 与后续行为树。local / map 瞬时投影相同，开局地图由客户端依据 hello.scene 排除其他所有角色；global 另附完整投影。blocked 与移动占位共用 CellOccupancy 的位交集。协议消息顺序保持确定，编辑器节奏不变。
- Inspector 使用已有静态 Readonly Label 显示 root 类型 / 路线点数，不提前实现阶段 3 编辑器；所有 Script 修改仍为整属性事务。阶段 2 的自动行为和阶段 3 的专用树形 / 路线 / 运行状态界面均未执行。

## P14 测试清理与回归数据

- node_codec / project_storage 的版本拒绝集合改为 6、8、7.0、"7"、null；删除版本 1–5 与额外独立 v5 拒绝用例。project_manager 的旧项目入口改为 v6，仍检查单条精确诊断与未打开状态。
- 删除 node_codec 对 terrain.priority、camera.destroy_timecost、jump.cost、signalEvent 单条 signal / message 字段的移除证明。
- 删除 simulation 对 detect_event_trigger、角色摧毁属性的移除证明；保留当前进入 / 离开引用、动作 quota 与运行隔离检查。
- scene_model / scene_export 去掉 entrance 类型缺席断言，保留 Event 类型集合、当前 cell kind、schema 与全部现行导出属性检查；删除旧 Collision Priority 缺席检查，terrain_inspector 仍验证 Mask / Layer 独立。
- patrolNpc / algorithm 的场景改为有合法 behavior 引用的 behaviorTree，Controller 菜单按新三项检查；原来的等待、节奏、日志、视野缓存和外部接入覆盖保留。编码 / 存储 / 导出夹具通过 BehaviorFixture.populate 增加全 17 种节点的非默认树、非空路线、global / pingpong 数据。
- 通用 UNKNOWN_PROPERTY、缺失草稿属性、同版本磁盘补默认值、保存失败身份 / 历史 / 指纹保持等用例保留；没有删除整套现行功能测试。

## 验证

最终完整命令：

```sh
./tools/verify.sh --native
```

Godot 4.7.2 资源导入通过，47 个 headless 和 29 个 native 套件，共 76 个套件、9623 项检查、0 失败；日志无 SCRIPT ERROR / ERROR。最终全量包含行为树 Script 越界与 global 地形变化的补充断言；完整日志为 `.godot/behavior-tree-1/full-native-final.log`，各套件日志归档在 `.godot/behavior-tree-1/verification-final/`，计数摘要为 `.godot/behavior-tree-1/verification-summary.json`。新 behavior_format 为 45 项，behavior_format_ui 的 headless / native 各 10 项；`git diff --check` 与变更文档本地链接检查通过。

局部开发修正了新增容器在磁盘补默认值时共享 registry 的遗漏、字典点写入新键产生 StringName 而非协议的字符串键，以及测试中无变化事务 / Script 布局等待问题；修复后的格式、观测、协议与 UI 回归通过。首轮旧预期失败是版本 / 字段 / 固定结构和协议示例需要同步，已更新而非跳过。新增 GDScript 的 uid 由资源导入生成。没有修改窗口控制 / 显示设置，未运行 --display。

### Python v2 实跑

在 `.godot/behavior-tree-1/python-project` 创建有效 v7 项目，含两个 formatInput（global / map，Quota=5 / 2）、一个 behaviorTree 角色、非默认树与路线。真实启动 run_sim.gd，选择系统分配端口后执行：

```sh
python3 tools/sim_client_example.py --port <实际端口> --steps 20 --seed 7
```

实际输出：

```text
connected: Interface, controlled=character,character_2
episode 1: 20 decisions, tick 17/5, reason=client
episode 2: 20 decisions, tick 17/5, reason=client
closed
```

双方退出码 0，项目全部文件内容指纹不变，behaviorTree 的 stderr 提示恰一次。Python 语法检查通过，pycache 置于 .godot 内。项目生成器、目录 / uid、客户端 / 宿主日志为同目录 `manual_project.gd`、`manual-project.json`、`manual-python-client.log`、`manual-runner.log`。

## 本机清理与 F5

清理范围为 `/Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/`。在最终全量验证通过后，清理前目录及结果如下：

| 目录 | 结果 |
| --- | --- |
| workspace_preview_v6 | 删除，共 12 个文件 |
| logs | 保留，清理前后递归文件 / 元数据快照一致 |
| shader_cache | 保留，清理前后递归文件 / 元数据快照一致 |
| vulkan | 保留，清理前后递归文件 / 元数据快照一致 |
| objectdb_snapshots | 保留，清理前后递归文件 / 元数据快照一致 |

清理时没有测试项目残留，未删除其他项目或仓库中的文件。脚本先核实最终验证摘要为零失败，再仅匹配 v6 预览与 VerifySuite 的测试目录命名；不跟随符号链接。审计为 `.godot/behavior-tree-1/user-data-cleanup.json`，受保护目录的快照 SHA-256 为 `7b7fa0981f5dae2696ca7169b8eac07a99072abfdf5a859fff16f8989cb069cb`。清理后仅余上述四个引擎目录。

随后在本机 Godot 编辑器点击 Run Project（F5 对应的工具栏操作），实际启动配置的 `res://tests/scenes/workspace_preview.tscn`，创建 `user://workspace_preview_v7`。通过同一主场景的公共 `project_controller.save()` 保存后重新读取：startup_error 为空、项目版本 7、全部节点文本版本 7、共 11 个节点且包含固定 behavior。复查记录为 `.godot/behavior-tree-1/f5-saved-project.json` / `.log`，探针为 `f5_saved_project.gd`。清理操作后启动 Godot 的正常日志 / 缓存写入不计入清理前后快照比较。验证创建的预览保留在 v7 目录，辅助进程已退出；用户原有编辑器仍保留。

## 交接

本次仅执行阶段 1，交付待 Claude Code 独立验收 AC1.1–AC1.12；阶段 2 等待验收及用户后续执行指令。请以本汇报基线到引入提交的真实范围复核新 kind 的边界 / 默认值 / 冻结、树引用与网格约束、三档观测权限、v2 消息和示例、旧测试清理的准确范围，以及 P13 目录与 F5 证据。计划及前序交接文件未修改。
