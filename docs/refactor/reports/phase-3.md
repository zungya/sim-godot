# 阶段 3：编辑器状态层（新旧并存）

## 完成内容

- 先以独立提交 `bea91cd`（`refactor: phase 2 follow-up`）落实阶段 2 评审的 S1–S3，并顺手处理 S4。具体回归与结果见阶段 2 报告追加段落。
- 新增 `editor/state/` 的七个模块及 `.gd.uid`：
  - `EditorContext`：项目和文档列表、当前文档、选择、工具、事务提交、撤销 / 重做、草稿整体校验和应用、损坏文档修复、保存点及项目修改标记。
  - `DocumentSession`：正常 / 损坏文档、每文档历史和草稿、磁盘路径与原文、保存点、选择及视图快照。
  - `CommandHistory`：上限 200 的撤销 / 重做记录，每次新编辑使用不重复的递增序号，分叉清空 redo。
  - `SourceDrafts`：草稿文本与首次规范文本基线；恢复当前规范文本时自动删除草稿。
  - `DiagnosticStore`：按通道替换、清除、前缀清除及场景 / 节点查询，每个操作只通知一次。
  - `BasemapCache`：公共安全路径解析、内容哈希检查、图片解码与尺寸匹配、导入图像缓存；失败返回带定位信息的诊断。
  - `EditorActions`：动作注册、状态查询、直接触发、统一输入入口、文本焦点策略、快捷键作用域及模态阻断。
- 正常文档的草稿解析、身份绑定、事务校验和冲突检查由一个内部演练流程供校验与应用共用。绑定 id 的检查在状态层；type / parent 由事务检查，不再写第二份规则。多个草稿整体通过后只生成一个「应用文本」编辑；失败保留模型、历史和全部草稿。
- `edit` / undo / redo 共用提交后通知流程；带草稿的修改只触发一次冲突校验，节点删除也保留草稿并产生冲突。选择节点消失后回到 `map`。
- 损坏文档以完整磁盘原文叠加草稿解码，成功后整体替换并清空历史，保存点为 -1；不修改原磁盘基线。底图加载失败保留正常文档，并将图片问题写入场景诊断。
- 新增 `tests/verify_editor_state.gd`，加入 headless 与原生检查列表。测试只使用公共 API、真实 `InputEventKey` 和 `Window.push_input`；项目、资产、符号链接均位于套件管理的临时目录。
- 未修改 workspace、任何面板、旧 controller、旧保存流程或场景布局。新状态层与旧实现并存，接入属于阶段 4。

## 偏差

- `CommandHistory.state_id()` 在从未截断的空栈 / clear 后返回 0；历史超限后撤销到底时返回最早仍可达状态的序号。设计的「栈空为 0」在截断后会误判初始保存点仍可达，因此记录截断边界；已经不可达的保存点继续保持 dirty。clear 不重置已分配序号，避免后续编辑复用旧序号。
- 增加 `EditorContext.move_document(session, index)`：验收要求重排影响项目 dirty，文档顺序由 context 持有，因此通过该公共操作重排并通知，不要求面板直接修改数组。
- 损坏文档的 `validate_drafts` 直接演练整套原文，并与损坏文档的 `apply_drafts` 共用 `scene:<uid>` 通道。损坏文档没有事务可用；若校验另写 `draft:<uid>`，应用失败时两通道会重复显示同一解码错误。正常文档仍按设计使用 `draft:<uid>`。
- 输入测试实例化两个独立的 `LineEdit` / `TextEdit`，以覆盖焦点契约；没有实例化编辑器面板。除这部分测试外，状态测试使用纯模型、状态对象和文件服务。
- `open_project` 接收控制层已准备好的读取会话，记录保存点及顺序；保留控制层调用前写入的诊断和底图缓存，符合 design.md 9.1 的打开顺序。`close_project` 清理这些状态。`actions` 的静态节点引用由阶段 4 的组装根绑定。

## 验证

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh --native
```

导入、**26 组 headless、14 组原生检查全部 PASS**。headless 共 **6089 checks**，原生共 **1091 checks**，均为 **0 failures**。本轮各组日志无 `SCRIPT ERROR:` / `ERROR:`。

| headless 组 | 阶段 2 | 阶段 3 | 结果 |
| --- | ---: | ---: | --- |
| headless | 38 | 38 | PASS |
| project | 3151 | 3167 | PASS（新增 8 个脚本的 16 项资源检查） |
| display | 129 | 129 | PASS |
| project_manager | 53 | 53 | PASS |
| basemap_loader | 30 | 30 | PASS |
| grid_calibration | 88 | 88 | PASS |
| grid_window_layout | 45 | 45 | PASS |
| map_tabs | 39 | 39 | PASS |
| workspace_preview | 27 | 27 | PASS |
| scene_layers | 44 | 44 | PASS |
| scene_context | 151 | 151 | PASS |
| terrain_panel | 35 | 35 | PASS |
| terrain_editing | 52 | 52 | PASS |
| terrain_shapes | 35 | 35 | PASS |
| terrain_inspector | 74 | 74 | PASS |
| terrain_occupancy | 42 | 42 | PASS |
| scene_codec | 272 | 272 | PASS |
| project_store | 36 | 36 | PASS |
| node_document_ui | 56 | 56 | PASS |
| scene_documents | 38 | 38 | PASS |
| document_edgecases | 22 | 22 | PASS |
| strict_json | 61 | 61 | PASS |
| scene_model | 369 | 379 | PASS（阶段 2 follow-up 的 ID 边界回归） |
| node_codec | 381 | 381 | PASS |
| project_storage | 475 | 479 | PASS（阶段 2 follow-up 的诊断归属和提交清理回归） |
| editor_state | — | 316 | PASS（新增） |

| 原生组 | 检查数 | 结果 |
| --- | ---: | --- |
| grid_calibration | 92 | PASS |
| grid_window_layout | 46 | PASS |
| map_tabs | 39 | PASS |
| scene_layers | 48 | PASS |
| scene_context | 181 | PASS |
| terrain_panel | 37 | PASS |
| terrain_editing | 64 | PASS |
| terrain_shapes | 39 | PASS |
| terrain_inspector | 75 | PASS |
| terrain_occupancy | 44 | PASS |
| node_document_ui | 56 | PASS |
| scene_documents | 38 | PASS |
| display | 16 | PASS |
| editor_state | 316 | PASS（新增，包含真实窗口焦点和输入） |

- 新测试覆盖：无变化 / 失败 / 成功的信号数与顺序、失败保留节点对象与历史、保存基线、撤销保存点及分叉、后台文档编辑、选择回退、文档顺序和删除、新建未保存、历史上限及 clear 后序号不复用。
- 草稿测试覆盖关联改名整体通过、重复名称归属各节点且原子失败、身份三字段不可修改（包括把 id 改成另一个现有同类型节点）、格式变化清草稿但不新增历史、独立解析错误及准确行号、模型编辑 / 删除后的冲突、撤销消除和 redo 恢复冲突、放弃清除诊断。
- 修复测试覆盖完整磁盘原文保留、失败草稿保留、成功无历史但 dirty、替换通知、底图加载、实际保存修复内容，以及底图缺失时仍成为正常文档。
- 资产缓存测试分别触发 `ASSET_HASH`、`IMAGE_DECODE`、`IMAGE_SIZE`、缺失资产和不安全链接路径；验证失败后没有旧纹理、导入缓存和 clear。
- 动作测试在 headless 和原生窗口分别覆盖两种文本控件焦点、text_safe、作用域、菜单触发不受快捷键作用域限制、disabled、blocked、echo、释放事件，以及同键多个匹配动作只执行一个。
- `git diff --check` 通过；新状态代码无模型类型复查、`.get` 默认值、UI 生命周期守卫、跨模块私有调用。只有 `EditorActions` 为输入边界判断 `LineEdit` / `TextEdit`；state 中没有 `Control` 类型引用。
- 总日志：`.godot/refactor-phase-3.log`；新增单组日志：`.godot/refactor-phase-3-state.log`；本轮各组日志位于 `.godot/verification/`。

## 验收自查

- [x] 成功 edit 的两个信号各一次；失败 rejection / notice 各一次且模型与历史不变；无变化无信号。
- [x] 编辑、撤销保存点、分叉、新建、删除和重排的修改标记正确。
- [x] 撤销新建节点后选择回到 map。
- [x] 历史上限 200，最旧记录丢弃，编辑序号递增且不复用。
- [x] 草稿恢复规范文本自动删除，base 只首次记录，冲突可产生和消除。
- [x] 正常文档的多个草稿整体校验，失败不部分应用，诊断归属正确，身份变更拒绝，成功一个撤销步骤并清通道。
- [x] 损坏文档修复成功整体替换、无历史且 dirty；失败保留 disk_texts 和草稿。
- [x] 诊断通道替换、删除、前缀删除每个操作通知一次。
- [x] 底图哈希、解码及尺寸问题使用不同 code。
- [x] 动作焦点、text_safe、作用域、阻断及单次触发在 headless / 原生均通过。
- [x] state 无 Control 引用，焦点类型判断仅存在于 EditorActions。
- [x] 旧测试全部通过，检查数没有减少。

## 遗留问题

- 没有已知验证失败。请验收方确认截断历史的边界状态及损坏文档校验通道这两项设计解释。
- 阶段标签为 `refactor-p3`，审查范围 `git diff refactor-p2..refactor-p3`，其中包括要求的阶段 2 follow-up。阶段 3 验收通过后再开始阶段 4。
