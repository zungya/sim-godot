# 阶段 8：场景导出与 schema

## 首个提交：阶段 7 验收小项 V1–V2

`479304f` 单独完成两项修正，并包含验收方对 design.md、phases.md 的修订及 reviews/phase-7.md。

- V1：UIFixture 先执行 macOS 测试进程激活并保存返回值，再 assert；激活不依赖调试构建是否计算 assert 表达式。
- V2：进入项目后释放 GUI 焦点，返回项目管理页的按钮不再自动获得焦点。
- 该提交前运行 `./tools/verify.sh --native editor_actions_ui`：headless / native 各 37 checks，全部通过。

## 完成内容

- `editor/core/scene/scene_export.gd` 实现 encode、text、save、schema。grid 和全部对象均按 PropertySpec.sim / requires 筛选，不按类型名分支；对象顺序取文档顺序，属性顺序取 spec 顺序。固定节点不进入 nodes，隐藏对象照常导出，未加载 terrain 不导出种类属性。
- save 在目标目录写唯一临时文件，flush 并检查写入结果后重命名提交；失败返回中文消息并删除临时文件。已有目标文件不被提前截断。服务只依赖 core 和 Godot 数据 / 文件 API。
- schema 覆盖全部固定节点类型与对象类型，输出独立的节点 / 导出版本、已编码默认值、sim 及登记的范围、选项、引用目标和 requires。固定节点描述中的 StringName 转成 JSON 字符串。
- NodeTypes 增加公共 types() 查询，schema 不访问内部登记表。PropertySpec 对 vec2 / color 的 float32 分量从 6 到 9 位有效数字选取第一个可往返的十进制数；NodeCodec 和导出共用该编码，标量 float 和整数编码不变。
- ProjectController.export_scene 同步请求提交正在编辑的字段，再应用当前会话的草稿；草稿失败时保留全部内容、通知并显示 Output。成功导出记录日志，IO 失败记录错误日志并通知；不调用 mark_saved，不更新磁盘文本、保存点或项目指纹。
- Workspace 注册 global、text_safe 的 scene.export（Mod+E），静态 ExportDialog 提供保存路径，默认文件名由场景名生成；Scene 菜单沿用已有动作绑定。无文档 / 损坏文档禁用动作，切换文档关闭导出对话框。
- tools/export_scene.gd 提供磁盘项目的列表与 uid / 唯一名称导出。读取 warning 输出到 stderr，不阻止正常场景导出；参数、清单、名称匹配、损坏场景和写入错误均非零退出。
- tools/dump_schema.gd 输出规范 schema。调用时加 Godot 的 --no-header，标准输出可整体交给 StrictJson；开发文档补充导出入口与工具命令。
- 新增 verify_scene_export（纯数据与 CLI）和 verify_scene_export_ui（公共 UI 与真实输入）；加入 verify.sh，UI 套件同时加入 native 列表。Workspace 为 186 行，SceneExport 为 60 行。

## 偏差

- 注册表原 API 没有“全部类型”查询。增加 NodeTypes.types()，避免 schema 直接访问 ITEM_TYPES / 私有登记表或复制类型名单；返回登记顺序。
- UI 验证单列 verify_scene_export_ui，保持 verify_scene_export 不实例化 UI；原生运行仅重跑 UI 部分。
- 场景名允许文件系统不接受的字符，默认导出文件名使用 validate_filename()；文档与导出内容中的场景名保持原值。
- Godot 启动默认打印引擎标题。schema 的机器调用与测试使用 --no-header，直接解析完整标准输出；--quiet 会同时抑制脚本 print，不适用于 schema 工具。

## 验证

Godot 4.7.2 / macOS / Forward+。最终命令 `./tools/verify.sh --native`，日志 `.godot/phase8/final-native.log`；逐组日志 `.godot/verification/`。本阶段没有修改 WindowController 或显示设置，按 phases.md 不另跑 --display。

28 组 headless / 17 组 native 全部 PASS，合计 5487 / 1066 checks，0 failures。逐项审计本次运行的日志，没有 SCRIPT ERROR / ERROR；git diff --check 通过。

| 套件 | headless | native |
| --- | ---: | ---: |
| headless | 38 | — |
| project | 2773 | — |
| display | 4 | — |
| project_manager | 19 | — |
| basemap_loader | 30 | — |
| grid_calibration | 24 | 27 |
| grid_window_layout | 45 | 46 |
| map_tabs | 13 | 13 |
| workspace_preview | 10 | — |
| scene_layers | 13 | 15 |
| scene_context | 18 | 18 |
| terrain_panel | 19 | 20 |
| terrain_editing | 26 | 31 |
| terrain_shapes | 18 | 18 |
| terrain_inspector | 40 | 40 |
| terrain_occupancy | 14 | 14 |
| node_document_ui | 25 | 25 |
| scene_documents | 14 | 14 |
| document_edgecases | 48 | 48 |
| strict_json | 61 | — |
| scene_model | 502 | — |
| node_codec | 456 | — |
| project_storage | 510 | — |
| editor_state | 633 | 633 |
| editor_actions_ui | 37 | 37 |
| workspace_slice | 45 | 45 |
| scene_export | 30 | — |
| scene_export_ui | 22 | 22 |

相较阶段 7，新增 30 + 22 项 headless 和 22 项 native；project 增加 12 项，来自 5 个新脚本的加载 / 编译及静态导出对话框节点的路径 / 打包检查。其余套件检查数不变。

核心用例覆盖全部对象类型、隐藏与未加载对象、32 位掩码与稳定引用、顺序与字节稳定、显示属性不影响导出、4096 个固定种子的随机 float32 及零 / 次正规数 / 正规数极值、schema 默认值与约束、临时文件创建 / 重命名失败及已有文件保留。CLI 用当前 Godot 可执行文件执行临时项目，覆盖列表、warning、uid / 名称、重名 / 缺失 / 损坏 / 写入失败和完整 schema 输出。

UI 用例覆盖真实 Scene 菜单、FileDialog 确认 / 取消、2D 与 Script 文本焦点下 Mod+E、模态阻断、Inspector 输入提交、Script `[0.1, -12.25]` 应用后的规范文本、干净 / 修改状态与 Undo / Redo 保存基线保留、导出前应用草稿及撤销、非法草稿不写文件、IO 通知、损坏文档禁用，以及 CLI / 编辑器输出逐字节一致。

开发中的类型声明错误和 schema 字符串类型差异均在失败后立即结束对应套件，修正后局部重跑通过。没有自动输出截图，所有项目与导出文件均位于夹具的临时目录。

## 验收自查

- [x] 首个提交处理 V1–V2。
- [x] 导出结构与 15.1 一致，sim / requires 过滤覆盖每个登记的对象类型；隐藏对象保留，固定节点排除。
- [x] encode 不按类型名分支；相同文档逐字节稳定且可被 StrictJson 解析。
- [x] vec2 / color 分量读回相等、再次编码字节稳定，Script 十进制示例通过。
- [x] 导出不更新项目修改标记、历史或 disk_texts；字段提交 / 草稿应用本身仍产生正常的可撤销编辑。草稿失败不写目标。
- [x] 写入失败返回消息、清理临时文件、保留已有目标。
- [x] CLI 列表、导出与错误状态符合要求，warning 不阻断导出。
- [x] schema 覆盖全部类型与默认值；dump_schema --no-header 输出可整体解析。
- [x] core 不引用 state / Control；测试不访问跨模块私有成员。
- [x] verify.sh 全部 headless / native 通过；临时文件与项目清理正常。

## 遗留问题

没有已知阶段 8 阻塞项。只实现本阶段范围，仿真 / 运行期接口和阶段 9 文档改写保持后续阶段处理。
