# character：阶段 1 验收

- 任务 ID：character
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1）
- 依据：[计划](014-character-plan.md)（交接时的提交 670e3b8）；[Codex 阶段 1 执行汇报](015-character-phase-1-execution.md)
- Git 基线：670e3b8b0c36092c1ba31c5655218d6846e61450
- 审查目标：6aee3ae（character 阶段 1 执行提交）
- 下一接手者：用户（决定是否下达阶段 2 执行指令）

## 审查范围

670e3b8..6aee3ae 的 43 个文件：

- core：版本常量；五种类型删除 priority；destroy_quota_cost 与 jump.quota_cost；camera、detection 的 faction；character 登记与 max_count；action_list kind 的校验、规范化、冻结与默认值；PropertySpec.unique、SceneRules 的唯一值检查、SceneTransaction.add_node 的空闲值分配、SceneOps.set_unique_value 的交换；TerrainPresets；schema 的 unique。
- UI：ActionListEditor 与行模板；Priority 下拉列表；严格整数输入的提示改用属性标签；CellMarkers 的 person 形状与 facing；MapScene 的人形和朝向绘制。
- 测试：新增 character 套件，修改 11 个现有套件、UIFixture 和 verify.sh。
- 文档：scene_format、README、architecture、development、roadmap、fixture README。
- 本机清理：用户数据目录的删除结果与 v5 预览。

逐个文件阅读差异并对照 D1–D9、P1–P16 和 AC1.1–AC1.14。占位、唯一值、严格整数、导出、schema 和旧版本拒绝另用 `.godot/character-review/probe_character.gd` 在原生窗口实测，并截图核对 Inspector 与画布图标。

## 结论

通过。AC1.1–AC1.14 全部满足；P5 同时处理了 object-signals 验收单的非阻塞说明 2。阶段 2（AC2.1–AC2.5）尚未开始。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | sim-node 5、sim-project 5、sim-scene 4，schema 同步；探针确认 v4 清单只得到一条「仅支持 sim-project 格式版本 5。」；没有迁移分支；F5 预览目录为 `user://workspace_preview_v5` |
| AC1.2 | 公共的显示 / 碰撞 / 摧毁定义和 detection / area 的选区定义都去掉了 priority，地形预设同步；探针导出的 terrain、camera 都没有 priority；文档同步 |
| AC1.3 | destroy_quota_cost 与 jump.quota_cost 为 1–100 的严格整数，默认 5 和 1，标签 QuotaCost、单位 quota；terrain 的 pass_event 仍位于 IndependentOccupy 之后 |
| AC1.4 | 探针确认：视野范围输入 31 时提示「视野范围：数值超出允许范围」，输入 abc 时提示「视野范围必须为整数」，输入框都恢复为 5；timer 原来写死的「间隔」提示改为使用属性标签 |
| AC1.5 | character 默认 red，camera（position 之后）和 detection（cells 之后）默认 blue，选项显示为红方 / 蓝方；探针导出的 camera 含 faction=blue |
| AC1.6 | character 的 20 项属性、顺序、默认值、分组、标签和 sim 与计划一致；探针确认移到墙、门、另一个角色所在格时报 OCCUPANCY_OVERLAP 并指出占用者，移到 camera、object 所在格时成功 |
| AC1.7 | 放置、移动、点选复用通用的 cell 流程；截图确认人形图标使用阵营对应的颜色，选中时有高亮圈，朝右、朝左的三角指示分别在图标两侧；native 像素测试覆盖颜色、不透明度和朝向变化 |
| AC1.8 | action_list 的解码、事务写入和编码都规范为固定顺序；destroy 只能含 name，其他动作恰含 name 与 quota；诊断按原始行号定位；行与数组深度冻结 |
| AC1.9 | 截图确认 Action 栏按 up、down、left、right、wait、pick、destroy 显示，wait 的删除按钮禁用，destroy 显示「由目标决定」，全部加入后「+ 添加动作」禁用；添加、删除、改耗时各一步撤销 |
| AC1.10 | 探针确认两个角色在同一事务中新建时依次取得 Priority 1、2；下拉列表显示「1 · character」「2 · character (2)」「3 · 空闲」；把第二个角色的值直接设为 1 时报 UNIQUE_VALUE，诊断同时落在两个角色上；10 个角色满额时仍可通过交换调整（character 套件） |
| AC1.11 | character 的 max_count 为 10，满额时菜单置灰并说明原因；第 11 个在事务中因没有空闲 Priority 而以数量上限拒绝；探针确认 schema 中 max_count=10 |
| AC1.12 | 探针导出的 character 含全部模拟字段且不含 visible / opacity / color；schema 中 action_priority 带 unique=true；scene_format 写明属性、action_list、唯一值、数量上限、行动时间轴与阵营约定；README 等文档与实现一致 |
| AC1.13 | character 套件已登记到 headless 与 native；编解码、存储、导出的回归数据含非默认角色 |
| AC1.14 | 复查用户数据目录：只剩 logs、objectdb_snapshots、shader_cache、vulkan 和 workspace_preview_v5；后者清单版本 5，10 个节点文件都是版本 5。审计文件记录只删除了 workspace_preview_v4（13 个文件），四个引擎目录的设备号和 inode 未变 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 6aee3ae）：55 个套件共 8309 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行结束后用户数据目录没有测试残留。总数与汇报一致。日志在 `.godot/character-review/full-native.log`。
- 探针 `.godot/character-review/probe_character.gd`（不纳入 Git）：结果见上表；截图 `character_inspector_top.png`、`character_inspector_bottom.png`、`character_zoomed.png` 在同一目录。
- `git diff --check 670e3b8..6aee3ae` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 朝向三角很小：图标半径上限是 16 像素，默认缩放下三角只有约 2 像素宽，选中时紧贴高亮圈；放大到 848% 能看清。阶段 2 的视野高亮会直接显示朝向，届时可再看是否需要加大。
2. 唯一标记目前只用于登记时就存在的属性。以后如果给已有类型新增一个唯一属性，按「磁盘缺失属性补默认值」的规则，旧文件里的节点会全部取同一个默认值而冲突，到时需要单独设计补值方式或升版本。
