# 阶段 9：文档改写与最终清理

## 首个提交：阶段 8 验收小项 S1–S3

首个提交 `032d043` 单独完成 S1–S3，包含验收方的 design.md / phases.md 修订及 reviews/phase-8.md。

- S1：CLI 在读取 / 写入之前拒绝相对项目与输出路径，消息说明 Godot --path 会改变工作目录；成功输出使用已要求为绝对路径的目标。新增回归检查非零退出、明确原因及仓库 / 项目目录均未生成输出。
- S2：Workspace 第一次打开 ExportDialog 设置项目上一级目录，之后保留 FileDialog 已选择目录。真实菜单 / Mod+E 回归同时核对首次目录与再次打开保留目录，未增加等价断言。
- S3：schema 的 int 属性范围转换为整数 JSON；浮点范围仍为浮点。测试解析 schema 文本，核对整数 / 浮点的实际类型。
- 提交前运行 `./tools/verify.sh --native scene_export scene_export_ui`：32 / 22 项 headless、22 项 native 全部通过。

## 完成内容

- AGENTS.md 移除重构期间的优先级段落，保留边界校验、不可变模型 / 事务、状态所有权、模块依赖、完整保存与损坏修复、常驻中心 / 独立底部及验证要求。新增对象类型 / 属性流程明确文件清单、sim / requires、必要规则 / 工具和版本 / 测试要求。
- README 改为当前产品使用说明：开发预览与正常入口分开、地形预览提交 / 撤销、种类覆盖与卸载、网格缩小、Script 草稿 / 冲突 / 整场景修复、保存 / 关闭以及导出 / CLI。
- architecture 按 core / state / controllers / UI 重写，说明静态场景主干、唯一状态持有者、事务信号流、画布工具、校准私有草稿、动作与文件流程；不再描述旧字典模型或布局像素 / 提示时长。
- development 重写修改入口、类型 / 属性 / 工具 / 动作扩展、文件恢复与布局、验证策略与人工工具；删除旧测试信号模拟、自动截图和旧属性副本说明。
- scene_format 重写节点 / 项目 v2，并单列对外 sim-scene / 1：全部 kind 的类型 / 范围、id / 名称、坐标 / 单位、条件属性、引用 / 占位、schema 局限与用法、绝对路径 CLI、版本演进。外部读取方可按文档完成校验，不依赖源码默认值。
- roadmap 从待办中移除已经完成的撤销 / 重做和导出，说明基于登记表的对象扩展，以及独立仿真状态、共同导出输入、稳定 id、无 UI 核心和整数 tick 的后续方向；不建立运行期类或接口。
- fixture README 去掉过期格式清理措辞，保留图片来源、真实校准数据和不向 fixture 写项目的说明。
- TerrainPresetCard 的导出属性 setter 延迟同步静态控件，ready 初始化最终值，删除 is_node_ready 守卫。
- DockTabs 在 child_exiting_tree 中同步移除缓存页与对应 tab，避免 deferred refresh 持有已释放控件；移除 is_instance_valid 守卫。导出 index setter 延迟刷新已装配的静态子节点，公开 set_current_index 仍同步刷新可见性；移除 ready / null 守卫。

## 全库清理审计

使用 phases.md 所列的五组模式（rg 与行数统计），下面列出每一处保留结果。边界分类仅为文本解析或文件系统 IO；没有用内部模型不可信、生命周期不明等理由保留守卫。

| 文件与行 | 保留项 | 边界与理由 |
| --- | --- | --- |
| editor/core/scene/node_codec.gd:62 | 外层 is Dictionary | 文本解析：StrictJson 可返回任意 JSON 值，节点外层必须为对象 |
| editor/core/scene/node_codec.gd:74 | properties is Dictionary | 文本解析：尚未建立模型，拒绝非对象属性集合 |
| editor/core/scene/node_codec.gd:158 | outline 的 parsed.value is Dictionary | 文本解析：损坏场景原文不能当作有效节点，不从非对象猜身份 |
| editor/core/scene/property_spec.gd:44 | vec2 / size / color 的 is Array | 文本解析：检查 JSON 分量数组及长度，然后转换运行时类型 |
| editor/core/scene/property_spec.gd:55 | cells 的 is Array | 文本解析：拒绝非数组的格子集合 |
| editor/core/scene/property_spec.gd:60 | 单项 cell 的 is Array | 文本解析：拒绝非坐标数组及错误长度 |
| editor/core/project/project_storage.gd:264 | 清单外层 is Dictionary | 文本解析：拒绝非对象项目清单 |
| editor/core/project/project_storage.gd:276 | scenes is Array | 文本解析：拒绝非数组场景列表 |
| editor/core/project/project_storage.gd:283 | entry is Dictionary | 文本解析：拒绝非法场景条目 |
| editor/core/project/project_storage.gd:293 | nodes is Dictionary | 文本解析：拒绝非法节点路径映射 |
| editor/core/project/project_folders.gd:54 | 返回值的 "path" 键 | 文件系统 IO：文件夹打开服务返回规范化绝对路径，不是诊断兼容字段 |

其余结果：

- editor/ 下 is_instance_valid / is_node_ready()：0；原有两类 UI 生命周期问题由装配后同步与退出时清理解决。
- state / controllers / UI 下 `.get("`：0。
- editor/ 下 node_key：0；`"path":` 只有上表的 ProjectFolders IO 结果。
- 类型检查共 10 处，全部列在上表；没有对有效 SceneNode.props 进行重复类型检查。

最长脚本的行数如下，全部不超过 400，不需要 codec / parser 长度例外：

| 行数 | 文件 |
| ---: | --- |
| 355 | editor/ui/canvas/map_view.gd |
| 323 | editor/core/project/project_storage.gd |
| 300 | editor/state/editor_context.gd |
| 257 | editor/ui/panels/scene_tree_panel.gd |
| 194 | editor/core/scene/strict_json.gd |
| 190 | editor/workspace.gd |
| 179 | editor/core/scene/node_codec.gd |
| 170 | editor/ui/workspace/grid_init_window.gd |
| 169 | editor/controllers/project_controller.gd |
| 156 | editor/ui/components/inspector_property_row.gd |

## 偏差与材料保留

- 正式说明的清理范围是 AGENTS、README、architecture、development、scene_format、roadmap 和 fixture README。docs/refactor 是设计演进与逐阶段验收材料，按 design.md 第 14 节保留，不删除或改写历史记录；其中历史旧类名、字段和时长描述不是当前开发规范。
- fixture 说明也同步清理，避免正式文档链接仍指向过期叙述；保留图片尺寸和测量坐标，这些是测试底图的真实数据，并非 UI 像素或计时实现细节。
- 为清理生命周期守卫调整两个 UI 控件的初始化 / 清理顺序，沿用资源加载 / 打包、动态页增加 / 移除 / 释放、折叠、条件 Terrain、真实卡片操作和中心模式的既有有效测试；不新增镜像实现的测试。

## 验证

Godot 4.7.2 / macOS / Forward+。最终 `./tools/verify.sh --native`：**28 组 headless、17 组 native 全部 PASS，合计 5489 / 1066 checks，0 failures**。逐项审计本次运行的日志，无 SCRIPT ERROR / ERROR；git diff --check 通过。没有修改窗口控制或显示设置，按阶段规则不另跑 --display。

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
| scene_export | 32 | — |
| scene_export_ui | 22 | 22 |

相较阶段 8，scene_export 增加两项（schema 范围类型、CLI 相对路径拒绝），其余检查数不变。scene_export_ui 的首次 / 后续目录条件并入原有实际对话框断言。

清理后的局部 `project terrain_panel map_tabs node_document_ui` 为 2773 / 19 / 13 / 25 checks，全 PASS。正式文档 74 个本地链接存在，3 个 JSON 示例解析成功；旧类名 / 旧字段和具体 UI 像素 / 计时扫描无结果。日志及审计产物在 `.godot/phase9/` 和 `.godot/verification/`，没有自动截图或写入 fixture 的项目数据。

## 验收自查

- [x] 首个提交完成 S1–S3，S1 / S2 有回归，S3 实际 JSON 类型核对通过。
- [x] 六份正式文档完成重写，AGENTS 覆盖原则、扩展文件清单、sim / requires、版本演进和验证。
- [x] 导出章节完整给出 kind、坐标、身份、引用 / 占位、schema / CLI 与版本规则。
- [x] 正式说明不含旧类名 / 字段和 UI 像素 / 计时细节；历史材料保留范围已说明。
- [x] 五组清理结果逐文件说明，所有保留项属于允许的边界。
- [x] editor/ 无超过 400 行的脚本。
- [x] 全部 headless / native 与资源、文档链接、JSON 示例、差异检查通过。

## 遗留问题

没有已知阶段 9 阻塞项。阶段实施结束，提交并标记 refactor-p9，等待最终验收；对象放置与仿真等后续能力见 roadmap。

## 返工

按 reviews/phase-9.md 用一个返工提交处理 R1、R2，包含验收方的 design.md / phases.md 修订和阶段 9 验收记录，重新打 refactor-p9 标签。

- R1：DockTabs 改为同步响应 Body.child_order_changed，页面新增、移除或释放后立即刷新，不再把 child_exiting_tree 当作页面删除。监听在 _enter_tree 连接、_exit_tree 解除；整个停靠区移出场景树不修改页面缓存、标题或当前页，重新进入恢复监听。这个配对同时避免控件销毁时回调访问正在拆除的 Body / Strip，没有恢复生命周期守卫。
- R1 回归：project 套件将 bottom_dock 与 inspector_dock 选中第二页、移出场景树、再放回，汇总核对页数、标题、当前索引与选中控件、TabBar 当前页及折叠状态。原有增页 / queue_free / 移除后立即释放继续检查，立即删除改为同步断言，并补直接释放仍附着页面的回归。
- R2：节点文本及导出两个示例用 NodeCodec.text / SceneExport.text 实际生成结果替换，cells 每个坐标一行，逐字节相等；数据值保持不变。名称规则明确长度按 Unicode 码位计算，首尾裁剪仅限 U+0000–U+0020，U+000A / U+000D 在任意位置拒绝，并说明 U+0001、U+00A0、U+3000 及 UTF-16 长度的差别。
- 文档探针验证两个规范示例字节、ASCII 控制字符与两类 Unicode 空白、emoji 的 256 / 257 码位边界、换行 / 回车拒绝；76 个本地链接及锚点有效，JSON 示例可解析，正式文档旧标识扫描无结果。
- 验证：局部 project / terrain_panel / map_tabs / node_document_ui 为 2775 / 19 / 13 / 25 checks，全 PASS。最终 `./tools/verify.sh --native` 的 28 组 headless / 17 组 native 全 PASS，合计 **5491 / 1066 checks，0 failures**；project 比返工前增加 2 项，其余套件检查数不变。逐项审计本次日志，无 SCRIPT ERROR / ERROR，git diff --check 通过；仍无窗口控制 / 显示设置改动，不另跑 --display。
- 首次直接连接结构信号的导入验证在销毁时失败并退出，补齐监听的连接 / 解除流程后导入和全部测试通过。最终日志、规范输出与文档探针在 `.godot/phase9-rework/`；自动测试没有输出截图或向 fixture 写项目。

R1、R2 已完成，等待验收方核对这两项。
