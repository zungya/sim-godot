# 阶段 4：全面切换新核心

## 完成内容

检查点 4a 已由 `reviews/phase-4a.md` 验收通过。本次完成阶段 4 的剩余范围，最终标签为 `refactor-p4`；剩余部分可审查 `refactor-p4a..refactor-p4`，完整阶段可审查 `refactor-p3b..refactor-p4`。

- Workspace 为 186 行，只负责绑定、动作和旧菜单连接、对话框与视图信号转接。文档、选择、工具、历史、草稿和修改标记仍由 EditorContext / DocumentSession 持有。没有恢复旧 workspace API，也没有新旧模型适配层；阶段 3 的 state API 无需修改。
- ScriptController 接入正常文档的编辑、0.35 秒防抖、整体校验、应用全部草稿与放弃当前草稿。模型修改保留已有草稿并显示 SOURCE_CONFLICT；失败显示 Output。程序绑定不产生编辑，未变化文本保留光标；隐藏 Script 时不生成文本。切文档先处理待校验会话，项目关闭停止计时，已删除会话不会被计时回调重新写入诊断。
- Inspector 改用注册表驱动的 `inspector_property_row.gd/.tscn` 与 `inspector_property_group.gd/.tscn`。覆盖文本、布尔、数值、枚举、颜色、32 位掩码、向量、引用、只读属性与格子列表；按 requires 禁用种类属性，引用保存稳定 ID。名称、种类、行列分别走对应 SceneOps；连续数值 / RGB 编辑使用 merge_key，手势结束封口。不同绑定关闭旧弹窗，目标改名更新引用标签。TerrainInspector 专用脚本与场景已删除。
- SceneTree 恢复固定标题、图标、提示与继承显隐样式；ViewportWorkspace 恢复含尺寸 / 格长的页签提示和条件 Terrain 页的返回状态；地图信息和画布帮助保留原有内容。TerrainPanel、Toolbar、StatusBar、MapOverview、FileSystem 均自行绑定 context。Output、树文本按钮、Inspector 文本按钮与 FileSystem 节点文件选择都经 reveal 定位。
- MapView / MapScene 直接读取 SceneDocument 与 BasemapCache，不复制模型、显隐或选择。几何缓存按 ID 保存，格子未变时复用，结构删除时清理。绘制底图裁切、网格、已加载地形颜色 / 不透明度、选区填充 / 孔洞 / 轮廓和测量线。2D / Script 常驻实例、隐藏 process、输入隔离、resize、相机和纹理保留继续有效。
- TerrainCanvasTool 的刷子、直线、实心 / 空心矩形、刷子擦除和矩形擦除都只修改交互预览，释放后一次提交 SceneOps.edit_cells。多次移动只有一次 document_edited；无变化不写历史；占位失败取消整次手势。切工具、选择、文档、中心模式、开始导航或撤销时取消预览。
- GridInitWindow 用满足不变式的 SceneDocument 占位草稿，测量和图片偏移回调通过事务写入，预览一次写入校准和行列。测量完成前 measurement_enabled 为假，预览前 grid_enabled 为假。原生独立窗口与主画布共用 MapView 场景；确认后立即导入便携资产，取消不新增文档。GridSizeDialog 使用新文档，缩小网格同时裁掉范围外格子，一次撤销全部恢复。
- 损坏文档保留页签、磁盘原文与诊断，画布显示损坏提示，Script 暂只读，保存被阻止。没有替代模型或丢弃损坏节点。删除损坏文档会清除其诊断。
- 删除 SceneCodec、ProjectStore、SceneDocumentSession、SceneDocumentController、TerrainController、MapLayers、TerrainRegion、MapValidation 及 UID；删除 TerrainPresets.attributes、GridCalibration.make_draft。清理旧 v1 fixture 的清单 / scenes / assets，保留 example.png 与更新后的 README。F5 继续通过 ProjectController 创建 v2 项目；shot_scene 开发工具同步改用公共新接口。

## 检查点返工 W1–W6

| 项 | 处理与证据 |
| --- | --- |
| W1 | ProjectController 记住已报告的外部指纹；同一变化只报告一次，再变会报告。干净项目重读分支先于去重，因此撤销本地编辑后仍能重读已报告变化。document_edgecases 检查日志 / Output 次数与重读结果。 |
| W2 | documents_changed 只刷新尺寸和修改标记，文档有无变化才重置状态。画布编辑取消手势时保留 hover；真实悬停后修改名称仍保留坐标和 notice。 |
| W3 | 固定树标题 / 图标 / 提示、页签尺寸与格长、完整地图信息已恢复；scene_layers、scene_context、map_tabs 覆盖显示和同步。 |
| W4 | FileSystem 自己监听 project_changed / project_saved 扫描，自己查登记文件并 reveal；Workspace 只转接资源展示。scene_documents 用真实文件行点击验证源文件路径与节点定位。 |
| W5 | 损坏清单保存失败发出 notice；导入失败只记日志和 notice，不写持久诊断。workspace_slice 与 document_edgecases 覆盖。 |
| W6 | Inspector 的 document_edited 只绑定一次字段，documents_changed / diagnostics.changed 只更新状态。cells 默认只显示数量，展开才生成排序列表；terrain_inspector 覆盖收起、展开和继续编辑。 |

## 偏差与阶段边界

- CanvasTools 注册表属于阶段 6。阶段 4 暂由 ToolbarPanel 的静态 available_for / default_for 提供原有工具列表，MapView / TerrainCanvasTool 也使用这些静态工具定义；没有面板实例之间的引用。阶段 6 把这些定义迁入 CanvasTools 并拆分工具。
- Validation 不再运行旧 MapValidation，暂显示「诊断请查看 Output」。损坏源文本编辑、outline 修复树、Validation 分组定位与无底图提示按阶段 5 实施。本阶段不开放损坏文档编辑来提前满足旧恢复 UI 断言。
- 树的网格 / 删除动作继续通过信号交给 Workspace；旧菜单及快捷键连接按阶段 7 再统一。没有提前实现导出或其他后续功能。
- 新写和改写的代码没有模型默认值兜底、模型类型复查或 ready / instance 守卫。Script 的会话成员检查处理的是「计时期间文档已被删除」的实际生命周期；刷新中暂不存在的选择来自编辑信号早于选择恢复，等待后续 selection_changed 即可。原有 TerrainPresetCard 的序列化导出属性 ready 判断、DockTabs 的延迟页面退出处理未改写，最终清理仍在阶段 9。
- 文档只更新开发状态、当前入口链接和 fixture 说明；架构、格式和旧扩展说明的完整重写仍属阶段 9。

## 验证

环境为 Godot 4.7.2 / macOS / Forward+。最终全量 `./tools/verify.sh`：导入与 **25 组 PASS，5363 checks，0 failures**。完整 `--native` 通过后补充覆盖，并对受影响原生组重跑；当前 **14 组原生全部 PASS，939 checks，0 failures**。按 runner 的当前套件列表逐项核对最终日志，没有 SCRIPT ERROR / ERROR。未修改窗口控制或显示设置，因此未运行 `--display`。

| 套件 | 原 UI headless 基线 | 最终 headless | 最终 native |
| --- | ---: | ---: | ---: |
| headless | 38 | 38 | — |
| project | 随资源数量变化 | 2791 | — |
| display | 129 | 4 | 未运行 |
| project_manager | 53 | 19 | — |
| basemap_loader | 30 | 30 | — |
| grid_calibration | 88 | 21 | 24 |
| grid_window_layout | 45 | 45 | 46 |
| map_tabs | 39 | 13 | 13 |
| workspace_preview | 27 | 10 | — |
| scene_layers | 44 | 13 | 15 |
| scene_context | 151 | 18 | 18 |
| terrain_panel | 35 | 19 | 20 |
| terrain_editing | 52 | 20 | 25 |
| terrain_shapes | 35 | 17 | 17 |
| terrain_inspector | 74 | 31 | 31 |
| terrain_occupancy | 42 | 14 | 14 |
| node_document_ui | 56 | 25 | 25 |
| scene_documents | 38 | 14 | 14 |
| document_edgecases | 22 | 15 | — |
| strict_json | 阶段 4a：61 | 61 | — |
| scene_model | 阶段 4a：502 | 502 | — |
| node_codec | 阶段 4a：456 | 456 | — |
| project_storage | 阶段 4a：510 | 510 | — |
| editor_state | 阶段 4a：632 | 632 | 632 |
| workspace_slice | 阶段 4a：45 | 45 | 45 |

4a 暂时允许失败的 16 组现在全部通过。project 的数量随删除旧资源、fixture 和新增通用模板自然变化，扫描范围未缩小。纯核心 / 状态套件及竖切数量保持不变。

日志：`.godot/refactor-phase-4-final-headless.log`、`.godot/refactor-phase-4-final-native.log`；补充回归 `.godot/refactor-phase-4-coverage.log`（shapes / occupancy 最终通过）、`.godot/refactor-phase-4-pixels.log`（scene_layers 最终通过）、`.godot/refactor-phase-4-coverage-final.log`（node_document_ui / terrain_panel 最终通过）、`.godot/refactor-phase-4-shape-layout.log`（工具栏边界最终通过）；逐组最终结果在 `.godot/verification/`。开发过程中脚本错误被 runner 终止的临时项目已按本阶段进程 ID 清理，没有终止用户的 Godot 编辑器。

## 测试迁移与精简记录

UIFixture 统一建立真实 application.tscn 和可清理的 v2 项目，驱动 Tree、PopupMenu、CodeEdit、SpinBox、RGB 滑条、卡片和对话框的真实鼠标 / 键盘输入。输入经过 Godot 路由，按独立窗口 / 嵌入窗口的变换换算坐标并刷新缓冲鼠标状态；拖动中只发送一次相对运动，避免原生鼠标 warp 叠加。没有跨模块私有访问或用 UI 信号代替用户操作。

| 套件 / 覆盖 | 合并、调整与保留 |
| --- | --- |
| display | 十种屏幕比例的 fit / 坐标性质在循环后汇总，保留分栏与窗口预设检查；原生窗口模式检查仍保留，仅本阶段无需运行。 |
| project_manager / workspace_preview | 合并非法名称、文件冲突、布局和配置边界；保留真实创建 / 取消 / 打开 / 保存 / 返回及源文件不变。旧字典注入改为 controller 创建和新文档校准。 |
| grid_calibration / grid_window_layout | 导航的左右按钮、平台修饰键、释放、滚轮强度、手势、锚点和模型保留汇总；保留长度 / 格数边界、重画、偏移、确认 / 取消、独立窗口 ID 和黑底 / 外侧底色 / 裁切像素。窗口布局原 45 项保留。 |
| map_tabs | 合并多次等价切图和同名编号，保留 +、信息提示、取消、两套相机 / 选择 / 视图状态、修改标记、边界布局与关闭。 |
| scene_layers | 全部固定层和动态对象 eye policy 汇总；保留父子显隐、筛选、工具联动、独立地图及隐藏底图黑底、恢复测量线的实际像素。 |
| scene_context | 所有登记类型的父节点、菜单、创建、选择和眼睛汇总；非法行列汇总。保留 10,000 边界、取消、尺寸联动、缩小裁格与一次撤销、切图关对话框、取消 / 确认删除与最后地图清理。删除「人工发出已关闭对话框的旧回调」断言，改验实际生命周期。 |
| terrain_panel | 合并三个预设的等价卡片状态和窗口布局；保留条件页 / 折叠返回、Script 共存、切换 / 卸载、节点 / 地图隔离、隐藏父层和三种原生色块像素。 |
| terrain_editing | 512 种拓扑在循环后断言，保留 10,000 格极限；刷子多次移动、矩形、两种擦除、预览 / 提交 / 一次撤销、重画无变化、几何复用、卸载仍可画、画布外释放、隔离与隐藏。合并预设颜色等价断言，保留孔洞、粉色边缘、卸载选区 / 非选区和编辑后的颜色 / 不透明度像素。 |
| terrain_shapes | 线段各方向、反向 / 退化 / 裁切轮廓汇总；保留固定起点替换、实测直线 / 空心矩形、Esc / 导航取消、隐藏、保存往返。补回穿越占位的直线、内部占位不阻止轮廓、边缘占位整次拒绝。工具栏保留最宽合法行列标签、中心最小宽度及两个窗口的边界检查。 |
| terrain_inspector | 按公共属性行验证 defaults / requires、数量与延迟列表、显隐、正向不透明度、真实 RGB 连续拖动一次撤销、模板不变、弹窗绑定、32 位 Layer / Mask、Priority、摧毁 bool / tick / 稳定引用、改名 / 拒绝 / 清除、筛选和大小窗口。旧各种类属性副本恢复改为 B12 的预设覆盖与撤销恢复。 |
| terrain_occupancy | 共同规则的纯数据边界仍由 scene_model / editor_state 保留；UI 保留整笔刷子 / 矩形拒绝、隐藏 / opacity / Mask / Priority 不绕过占位、加载 / Layer 拒绝恢复、第 32 位、释放 / 零 Layer / 地图隔离。提示到期改在 Script 模式验证，证明隐藏画布确实持续 process。 |
| node_document_ui | 合并代表与边界布局；采用不同窗口比例验证真实 resize 和手动相机中心保留。保留常驻 / 纹理 / 光标、输入隔离、预览取消、正常草稿 / 防抖 / 应用 / 撤销 / 冲突 / 放弃、隐藏时不生成文本、错误行 / 红树 / 筛选 / 清日志 / 实际定位、BottomDock 独立及关闭清理。 |
| scene_documents / document_edgecases / workspace_slice | 共享保存 / 关闭 / Revert / 外部变化 / 修改标记流程由保留的 45 项竖切承担；文档集成保留关联草稿一次应用 / 撤销、引用失败不部分应用、深度保存重开、非活动草稿、只读图片几何、损坏整场景原文与禁止保存。旧可编辑损坏场景的放弃 / 修复断言移到阶段 5；B17 修改为拒绝 Basemap size，不实现旧路径替换。新增四处真实定位、外部指纹去重、status 保留与导入失败不留诊断。 |

全部自动截图输出删除；像素断言直接读取渲染结果，不落盘。等价尺寸主要保留 1440×900 与 960×600；Script 的 resize 用 960×640 改变比例，避免项目的画布缩放设置使相同比例窗口只缩放物理像素而不改变逻辑布局。未为删除的旧模块继续保留重复测试，新核心规则 / IO 往返由已有核心套件承担。

## 验收自查

- [x] 4a 已验收，W1–W6 完成，竖切保留。
- [x] 旧模块 / 旧函数引用扫描为空；测试跨模块私有访问扫描为空；git diff --check 通过。
- [x] Workspace ≤ 250 行，无文档状态；panel / controller 通过公共接口，状态层没有新增 UI 依赖。
- [x] 画布、Inspector 与正常文本应用经过事务并同步撤销；多次画布移动一次提交，颜色滑条整次拖动一次撤销。
- [x] 修改标记依据历史与保存点，页签 / status / 保存流程同步；保存、关闭三选项、失败不关闭、Revert、外部重读 / 冲突与深度重开均有集成验证。
- [x] 中心常驻、后台 process、输入隔离、实际 resize、相机 / 纹理保留、删除最后地图 / 项目关闭回到 2D；两文档选择 / 视图 / 历史独立。
- [x] 缺失属性补默认值、warning 不标红、保存清 warning 与修改标记由保留的 workspace_slice 验证。
- [x] 行列缩小裁格及一次撤销；种类预设写入、卸载属性禁用；校准事务与显示开关均已覆盖。
- [x] 四处 reveal、保存 / 应用 / 外部失败切 Output、防抖不切页、保存扫描、隐藏 Script 不生成文本均完成。
- [x] 全部 headless 与所要求的原生套件通过。

## 遗留问题

没有已知阶段 4 阻塞项。阶段 5 的损坏文档修复 / 诊断视图、阶段 6 工具插件化、阶段 7 动作统一、阶段 8 导出、阶段 9 最终文档清理继续等待各自阶段授权与验收。
