# character：阶段 1 执行汇报

- 任务 ID：character
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 实现、全量验证与一次性清理完成，待 Claude Code 验收
- 依据：用户授权执行 [014-character-plan.md](014-character-plan.md) 的阶段 1，交接提交为 670e3b8b0c36092c1ba31c5655218d6846e61450，覆盖 AC1.1–AC1.14；承接 [object-signals 验收单](013-object-signals-review.md) 的非阻塞说明 2
- Git 基线：670e3b8b0c36092c1ba31c5655218d6846e61450（计划原记录的实现基线为 3e90c818ee83c024b54bdf3b59d0128a87c5845b；本次从包含计划的干净工作区开始）
- 实际提交范围：上述 Git 基线之后至本报告引入提交；代码、资源、测试、正式文档、交接索引与本报告同提交，实际 head 从本文件的引入提交解析，不预填自身 SHA
- 问题 ID：无返工单；本阶段覆盖 AC1.1–AC1.14
- 下一接手者：Claude Code

## 完成与证据

| AC | 实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1 | sim-node 5、sim-project 5、sim-scene 4；schema 同步；旧 v4 清单先报一条版本消息且不进入项目，v4 节点报 VERSION，无迁移；默认预览目录 workspace_preview_v5 | node_codec / project_storage / project_manager / workspace_preview / workspace_slice；下方 F5 磁盘复核 | 已完成 |
| AC1.2 | terrain、camera、object、detection、area 的 priority 登记及地形预设全部删除；Inspector / 导出 / schema 不再包含 Collision Priority；正式文档同步 | scene_model、terrain_inspector、scene_export；旧字段 UNKNOWN_PROPERTY 回归及代码搜索 | 已完成 |
| AC1.3 | terrain、camera、object、character 使用 destroy_quota_cost，jump 使用 quota_cost；均为整数 1–100，默认 5 / 1，标签 QuotaCost、单位 quota；地形切换写新预设字段 | scene_model 范围 / 默认 / 标签 / 单位；terrain_inspector 真实输入、切种类与撤销；codec / storage / export fixture | 已完成 |
| AC1.4 | 新增 / 改名整数采用严格 JSON 整数表单：拒绝越界、小数和非数字，恢复原值，不改模型 / 历史；拒绝消息包含属性标签，timer 的原硬编码提示同步修正 | character 原生对摧毁耗时、jump 耗时、vision_range / vision_angle / awareness_range / quota 的上下界、小数、非法文本与撤销检查；object_signals timer 回归 | 已完成 |
| AC1.5 | character 默认 red，camera / detection 默认 blue；faction 只接受 red / blue，显示红方 / 蓝方；camera 的 faction 在 position 后，detection 在 cells 后 | scene_model 属性 / 选项 / 非法值；character 真实下拉选择；codec / storage / scene_export | 已完成 |
| AC1.6 | character 完整 20 项登记，属性顺序、默认值、分组与 sim 按计划；默认 Layer 2 / IndependentOccupy=true；与墙、门、其他角色冲突，与 object / camera / ground 可同格 | scene_model 精确属性 / 顺序 / 分组 / sim；character 真实重叠放置、具名拒绝；既有通用占位回归 | 已完成 |
| AC1.7 | character 接入待创建、单格移动与点选，创建 / 移动各一步撤销，取消不留节点；CellMarkers 声明 person，预览同源；图标使用自身颜色 / 不透明度，有选中高亮与 facing 指示；隐藏后无标记且移动禁用 | character headless / native 真实菜单 / 点击 / 移动 / 取消 / 点选 / 显隐；三项 native 像素检查覆盖颜色透明度及 up → right 的方向变化 | 已完成 |
| AC1.8 | action_list 严格检查动作名称、重复、必需 wait、destroy 只能含 name、其他动作恰含 name / quota、quota 整数范围；解码、事务与编码规范成固定顺序，数组与行深度冻结且复制隔离 | scene_model 结构 / 边界 / 顺序 / 冻结 / 克隆；node_codec 精确嵌套字段、原行索引与行号、字节稳定和缺失默认值 warning | 已完成 |
| AC1.9 | 静态 Action 行模板显示固定顺序，无重排；wait 禁删，destroy 显示「由目标决定」且无本地 quota；Add 仅列未加入动作；添加 / 删除 / 耗时编辑各一步撤销；非法输入恢复；切节点和保存前提交当前字段 | character headless / native 真实菜单、文本、按钮、undo / redo、保存与焦点操作；editor_state 非法动作草稿保留模型、历史、原文 | 已完成 |
| AC1.10 | PropertySpec.unique 通用标记；SceneRules 对同类型重复值的每个节点报告 UNIQUE_VALUE；创建取登记范围内最小空闲整数；Priority 下拉显示使用者 / 空闲值，选占用值经 SceneOps 一次事务交换两节点；文本重复只拒绝，schema 输出 unique=true | scene_model 分配 / 空位复用 / 交换；editor_state 双节点身份 / 历史 / 草稿原子性；node_codec 双节点诊断与各自行号；character 原生交换 / 撤销 / 改名刷新 / 满额交换 | 已完成 |
| AC1.11 | character.max_count=10；菜单在满额时禁用并说明原因；第 11 次事务创建因无空闲唯一值而拒绝，SceneRules 的通用数量上限也检查文本场景；schema 含 max_count=10 | scene_model 上限；character 真实满额菜单；scene_export 元数据 | 已完成 |
| AC1.12 | 导出包含角色全部模拟字段、新耗时与 faction，删除旧字段；schema 新增 action_list / unique；格式文档完整说明属性、唯一值、数量限制、tick / Quota 时间轴、动作、阵营与控制方式约定，其他正式文档同步 | scene_export 完整角色字段精确比较；README、scene_format、architecture、development、roadmap、fixture README；链接 / 表格 / JSON 示例检查 | 已完成 |
| AC1.13 | 新 character 套件登记 headless / native，新增 uid 已导入；codec / storage / export fixture 均含非默认角色、pick / destroy、耗时、阵营、朝向与控制参数；保留第二次保存字节稳定检查 | 全套 ./tools/verify.sh --native：33 个 headless + 22 个 native 套件，共 8309 项检查、0 失败 | 已完成 |
| AC1.14 | 全套通过后按 P15 删除 workspace_preview_v4，未发现测试残留；四个引擎目录原地保留；随后默认 F5 场景创建并保存 v5 项目 | 下方删除前清单、审计文件、F5 输出及磁盘读取复核 | 已完成 |

## 验证与处理

- `./tools/verify.sh --native`：资源导入通过，33 个 headless 套件共 6904 项、22 个 native 套件共 1405 项，合计 8309 项检查、0 失败。最终日志 `.godot/character/full-native-final.log` 和各套件 `.godot/verification/`，没有 SCRIPT ERROR / ERROR。
- character 新套件：headless 79 项、native 82 项。主要定向套件：scene_model 882 项、node_codec 776 项、project_storage 531 项、scene_export 44 项、editor_state 669 项、terrain_inspector 41 项。原 camera_placement 原生 52 项与 object_signals 原生 77 项继续通过。
- 早期失败来自旧属性 / 版本断言，以及新增测试的 field_line 参数、lambda 捕获与布局等待，已修正。删除 Collision Priority 后，将原浮点精度、隐藏控件下 undo / save 的回归转到 Basemap.real_length_m，并保留地形 opacity 百分比精度检查，没有丢弃原有性质覆盖。
- 原生人形像素检查发现躯干与手臂重叠绘制会叠加透明度，已改为一次绘制躯干 / 四肢轮廓，保证自身不透明度；复测三项像素检查通过。失败均立即结束对应套件，日志保留在 `.godot/character/`。
- `git diff --check` 通过；修改正式文档的 84 个本地链接、表格列数检查通过。scene_format 三个 JSON 示例分别为 sim-node 5、sim-project 5、sim-scene 4。
- Godot 4.7.2 / macOS / Forward+。没有修改窗口控制或显示设置，未运行 --display。

无范围扩展。本阶段只保存视野参数、阵营与控制选择，不实现视野计算 / 高亮或动作运行器。画布编辑器的移动只改 position，方向动作未来在仿真中改变朝向；当前由 facing 参数决定初始图标朝向。整数 Priority 使用下拉值，不接收自由文本；新 / 改名的其余整数使用严格整数表单。P5 已处理 object-signals 非阻塞说明 2；其他已有整数控件不在本阶段统一改造范围内。计划和历史交接文件保持冻结。

## 本机一次性清理与 F5 复核

清理时间：`2026-10-15T21:37:22.725725+08:00`，在最终全套验证返回 0 失败之后。唯一清理根目录：

`/Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/`

删除前没有旧 F5 游戏进程，保留 Godot 编辑器；测试临时目录已由夹具清理。本次实际删除前清单：

| 目录名 | 文件数 | 字节数 | 结果 |
| --- | ---: | ---: | --- |
| workspace_preview_v4 | 13 | 215342 | 已删除 |

其余只有 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 四个引擎目录，未删除或重建；设备号与 inode 在清理前后相同。删除后匹配的旧目录 / 测试残留为 0。审计文件 `.godot/character/cleanup-audit.json` 包含删除前清单、逐项结果与保留目录身份，终端记录为 `.godot/character/cleanup.log`。其他位置的项目不在范围内，也没有增加编辑器自动删除功能。

随后以 native Godot 加载 ProjectSettings.application/run/main_scene 指定的默认 F5 场景，通过公开 project.save 动作保存。验证脚本 `.godot/character/check_f5.gd` 与日志 `.godot/character/f5-preview.log` 留在忽略目录，没有增加产品入口：

```text
F5 preview verified: /Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/workspace_preview_v5 · project v5 · nodes v5 · 10 nodes · Event present · grid 45 × 45
```

再次读取磁盘确认清单版本 5、一张地图、包含 event 的 10 个固定节点全部为版本 5。最终根目录只有四个引擎目录和 workspace_preview_v5，旧 workspace_preview_v4 不存在。

## 交接

请 Claude Code 以本报告引入提交为 head、670e3b8b0c36092c1ba31c5655218d6846e61450 为 base，验收 AC1.1–AC1.14。重点复核动作结构与规范化 / 冻结 / 行号，唯一值分配与双节点交换原子性，严格整数表单，角色占位 / 人形 / 朝向，以及旧目录清理和 v5 预览。

阶段 2 的 AC2.1–AC2.5 尚未执行；按计划，在阶段 1 验收通过且用户下达执行指令后继续。当前结论是阶段 1 实现与验证完成，待独立验收。
