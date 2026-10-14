# 检查点 4a：新核心竖切

## 结果与范围

已完成 `phases.md` 阶段 4 的第 1、2 步及竖切所需的最少面板迁移。实际 `application.tscn` 中的路径已跑通：打开 v2 项目 → 树显示节点 → 选择 → Inspector 修改名称 → 撤销 / 重做 → 保存 → 关闭 → 重开后深度相等。检查点标签为 `refactor-p4a`，审查范围 `refactor-p3b..refactor-p4a`。其余阶段 4 工作等待本检查点验收。

阶段 3b 的验收记录与验证流程调整已由验收方提交为 `54096fb`；本阶段首次实施提交 `d0ca3b8` 完成 U1：解码失败时清空所有默认值 warnings，两个错误返回位置均有回归。`node_codec` 456 项通过。

## 实施

- `workspace.tscn` 静态放置 EditorContext、EditorActions、ProjectController、ScriptController；移除旧两个 controller 实例。Workspace 为 148 行，仅保留组件引用、对话框、专注模式与信号组装，不持有文档状态。已删除 `maps`、`_map_states`、`_dirty`、`current_map_index`、`_grid_target`、`_delete_target`、`mark_map_changed` 及旧地图接口。
- ProjectController 实现 open、save、revert、check_external_changes、create_map、delete_map。创建通过一个事务写入资产相对路径和去重名称；源图片不变。读取建立正常 / 损坏 session、保存点与诊断通道，并载入底图缓存；保存提交待编辑字段、应用草稿，拒绝损坏清单 / 文档，成功才更新基线。外部变化在项目干净时重读，有修改时保留模型并定位 EXTERNAL_CHANGE。
- Application 的修改标记、关闭三选项、Revert 和保存改用 context / project controller；保存失败不继续关闭。窗口 focus_entered 接到外部检测。检测发现变化时先发 `commit_pending_requested`，让尚未回车的 Inspector 输入也参与未保存决定。
- SceneTreePanel 读取新文档的稳定 ID、父子关系、名称、显隐和结构化诊断；结构变化才重建，普通属性修改原地更新行。选择、文本定位、显隐和新增节点走 context / SceneOps，删除地图仍由信号交给 workspace 对话框。warning 不标红。
- Inspector 的名称与显隐接入事务；回车、失焦和 commit_pending 提交名称，拒绝后从冻结节点重新绑定。其他属性暂按注册表只读展示；直接读模型，不生成节点文本。绑定 session / 冻结节点引用是控件渲染信息，不是另一份模型或选择状态。
- ViewportWorkspace 从 sessions 更新页签、修改标记与激活；无文档时回到 2D。StatusBar 接入项目修改标记和当前文档尺寸。Output 直接读 DiagnosticStore、消费 log_message，清日志保留诊断，诊断点击走 reveal。保存后 FileSystem 重新扫描，登记的节点文件经 reveal 定位。
- ScriptController 在 4a 只绑定只读源文本；隐藏时不调用 source_text，显示时再刷新。可见时跟随模型与保存更新，reveal 定位行号。正常 / 损坏文本均保持只读，应用与放弃按钮禁用；完整草稿交互仍是阶段 4 第 3 步。
- EditorActions 已静态接入并登记保存、Revert、撤销 / 重做；Edit 菜单连到撤销 / 重做动作及可用状态。菜单和原有保存输入连接继续保留，完整动作 / 快捷键迁移属于阶段 7。
- F5 入口所依赖的旧 set_map 已删除，因此提前做了第 8 步的最小入口调整：经 ProjectController 创建 v2 文档，默认目录为 `user://workspace_preview_v2`，测试覆盖为临时目录。未删除旧 v1 fixture 或冻结模块，未扩大为全部测试迁移。

## 状态层接口检验

本竖切没有发现需要更改 `EditorContext`、`DocumentSession` 或历史 API 的缺口，因此没有修改阶段 3 状态层。`edit_in`、`commit_pending_requested`、`project_saved`、`reveal` 和结构化诊断可直接支撑上述流程。

实际组装发现两点调用方需要正确处理：

1. `add_document` 先发 documents_changed，再 activate；第一次创建期间允许页签短暂没有活动文档，不能把非空列表当作一定已有 active。
2. 修改标记和状态栏不能只监听编辑：保存、文档增删和活动文档切换都有各自信号。Script 保存后还需读取更新后的文件路径，但隐藏面板仍不生成文本。

## 验证

环境：Godot 4.7.2 / macOS。未修改 WindowController 或显示设置，按验证规则未运行 `--display`。未添加截图、兼容适配器或旧模块测试；旧套件覆盖未删减，留待阶段 4 后续按原行为改写。

- `./tools/verify.sh`：导入通过；25 个 headless 套件中 9 个通过、16 个旧 UI / 资源扫描套件失败。该次竖切为 39 项，随后补充损坏读取和开发入口等必要检查。
- 最终 `./tools/verify.sh --native workspace_slice`：导入通过；headless 45 项、native 45 项，均 0 failures，日志无 SCRIPT ERROR / ERROR。
- `git diff --check` 通过；新 controllers、竖切测试没有模型 `.get` 默认值或跨模块私有访问。Inspector 隐藏 Script 时不调用 codec；workspace 没有新文档转旧 Dictionary 的适配路径。

全量通过的基础套件：

| 套件 | checks | failures |
| --- | ---: | ---: |
| headless | 38 | 0 |
| basemap_loader | 30 | 0 |
| grid_window_layout | 45 | 0 |
| strict_json | 61 | 0 |
| scene_model | 502 | 0 |
| node_codec | 456 | 0 |
| project_storage | 510 | 0 |
| editor_state | 632 | 0 |

新竖切覆盖：真实树鼠标选择与 LineEdit 键盘输入；一次提交一个 edit；冻结节点撤销恢复；重做与拒绝恢复；保持焦点时 Command/Ctrl+S 提交待编辑名称；保存标记与原生 Back；包含 false 显隐、格子、32 位掩码、事件引用、UUID / ID 与校准的深度相等；创建去重 / 源文件不变；独立选择与历史；外部干净重读 / 脏项目冲突；保存失败不关闭、取消、放弃、Revert；默认值 warning 生命周期；损坏 JSON 与清单禁止保存 / 原文保留；清日志保留诊断；Script 定位 / 隐藏不生成 / 重新显示同步；BottomDock 独立；1440×900 代表窗口和 960×600 边界窗口；删除最后文档；开发入口不写 fixture。

旧失败清单：

| 套件 | 失败原因 |
| --- | --- |
| project | 3173 checks、7 failures；扫描到旧 SceneDocumentController 和 6 个尚未迁移的测试脚本编译失败 |
| display、project_manager、grid_calibration、workspace_preview | 依赖已移除的 set_map、project_path 或 show_new_map_dialog 等旧 workspace 接口 |
| scene_layers、scene_context、terrain_panel、terrain_editing、terrain_shapes | 依赖旧地图字典、旧选择 / 显隐 / 创建接口及尚未迁移的画布 |
| map_tabs、terrain_inspector、terrain_occupancy、node_document_ui、scene_documents、document_edgecases | 旧接口导致类型推导或旧 Dictionary 诊断参数的编译失败 |

其中 9 个旧套件发生 SCRIPT ERROR 后没有到达 finish，手动终止对应 Godot 进程，runner 记录 exit 143；其余失败由 runner 正常报告。没有跳过套件或修改 runner 的失败规则。被终止套件创建的临时目录已按进程 ID 清理。

总日志 `.godot/refactor-phase-4a-all.log`；最终原生与竖切日志 `.godot/refactor-phase-4a-native.log`；逐组日志 `.godot/verification/`。

## 后续范围

4a 的画布保持静态常驻、继续 process，但没有绑定新文档，显示为空；Toolbar 编辑功能与新地图 UI 入口暂时禁用，校准 / 修改行列对话框未迁移。MapOverview、Validation、Terrain 页和完整注册表 Inspector、Script 草稿编辑、画布工具 / 几何缓存、损坏树 outline 与提示、旧模块及 v1 fixture 清理、全部旧 UI 测试改写仍按阶段 4 后续步骤实施。完整中心模式的纹理 / 相机保留与画布输入行为也在画布接入后复验。

没有通过保留旧 workspace API 或新旧模型桥接掩盖这些待实施项。检查点验收通过后继续；本报告不宣称阶段 4 全部完成。
