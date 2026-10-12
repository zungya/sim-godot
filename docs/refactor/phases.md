# 分阶段实施与验收

[目标设计](design.md)

实施方：Codex。验收方：Claude。每个阶段只实现本文件中该阶段的范围；最终形态以 [design.md](design.md) 为准。

## 协作流程

1. 开始一个阶段前，阅读 `design.md` 全文和本文件中该阶段的条目。
2. 只实现该阶段的范围。发现设计有缺口、矛盾或无法实现：
   - 选择与第 1 节设计原则一致的最简单做法；
   - 不加兜底分支或兼容路径；
   - 在阶段报告的「偏差」一节写明原因。
3. 运行验证：

   ```sh
   SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
   SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh --native   # 阶段要求时
   ```

   环境没有桌面时，在报告中注明未运行 `--native`，由验收方补跑。
4. 写阶段报告 `docs/refactor/reports/phase-N.md`（模板见文末）。
5. 提交 `refactor: phase N - <标题>`，并打标签 `refactor-pN`。阶段内可以有多个提交，标签打在最后一个提交上。
6. 验收方审查 `git diff refactor-p(N-1)..refactor-pN`，逐条核对验收标准，把结论写入 `docs/refactor/reviews/phase-N.md`：「通过」或问题清单。有问题时：
   - 实施方按清单返工，并在阶段报告末尾追加「返工」一节；
   - 重新打标签（`git tag -f refactor-pN`）；
   - 验收通过后再进入下一阶段。

## 所有阶段的通用规则

- 遵守 design.md 第 1.1 节「边界校验，内部信任」，新写或改写的代码不得出现其中列出的防御写法。
- 不实现当前阶段以外的功能。不为 design.md 非目标中的功能预留抽象。
- 注释保持现有风格：少量、说明原因，不复述代码。
- 移动脚本时保留 `.gd.uid`；删除脚本时一并删除 `.gd.uid`；更新所有 `res://` 引用。
- 测试只使用公共 API 与真实输入事件。测试中不出现 `对象._成员`，测试套件自身的辅助方法除外。
- 自动测试使用临时项目目录，不写入 `tests/fixtures/`。
- 新增或删除检查脚本时，同步更新 `tools/verify.sh` 中的 `task_checks` 与原生检查列表。
- 每个阶段结束时，`verify.sh` 全部通过，日志中没有 `SCRIPT ERROR:` / `ERROR:`。

## 基线

重构前 `verify.sh`（headless）全部通过，各组检查数如下。`project` 组会扫描全部资源，检查数随脚本数量自然变化，不参与比较；其余组用于判断迁移是否丢失检查。

| 组 | 检查数 | 组 | 检查数 |
| --- | --- | --- | --- |
| headless | 38 | terrain_panel | 35 |
| project | 3105 | terrain_editing | 52 |
| display | 129 | terrain_shapes | 35 |
| project_manager | 53 | terrain_inspector | 74 |
| basemap_loader | 30 | terrain_occupancy | 42 |
| grid_calibration | 88 | scene_codec | 272 |
| grid_window_layout | 45 | project_store | 36 |
| map_tabs | 39 | node_document_ui | 56 |
| workspace_preview | 27 | scene_documents | 38 |
| scene_layers | 44 | document_edgecases | 22 |
| scene_context | 151 | | |

---

## 阶段 0：基线与测试夹具

**目标**：建立可回退的基线，统一测试辅助代码，不改动 `editor/`。

**范围**

1. 在项目根目录 `git init`，确认 `.gitignore` 忽略 `.godot/`，然后提交当前全部文件：`chore: baseline before refactor`，打标签 `refactor-base`。
2. 在 `AGENTS.md` 标题下方插入以下段落，原文照录：

   > **重构进行中。** 在 `docs/refactor/` 的全部阶段完成前，`docs/refactor/design.md` 与 `docs/refactor/phases.md` 优先于本文件及 `docs/` 中绑定旧实现的条款（例如 `mark_map_changed`、`SceneDocumentController`、`SceneDocumentSession`、`UNREGISTERED_PROPERTY`、`MapLayers`、v1 字段名、Script 模式解绑 G / C accelerator）。本文件中关于数据完整往返、失败不修改模型、结构化诊断、2D / Script 常驻实例、BottomDock 独立、保存与关闭流程的原则继续有效。每次只实施 `phases.md` 中当前阶段的范围。

3. 新增 `tests/helpers/verify_suite.gd`：`class_name VerifySuite extends SceneTree`，提供 `check(ok, message)`、`frames(count)`、`temp_dir(prefix) -> String`（退出时递归删除）、`finish(title, suffix := "")`（打印 `<title> verification: N checks, M failures<suffix>` 并以失败数决定退出码）。
4. 把 21 个 `tests/verify_*.gd` 改为继承 `VerifySuite`，删除各自重复的 `_check`、`_frames`、`_remove_tree` 等。只做机械迁移，不改检查内容。

**验收标准**

- [ ] 仓库已初始化，`refactor-base` 标签指向基线提交，基线提交包含全部源码、测试、文档和 fixture。
- [ ] `AGENTS.md` 中的插入段落与上文一致。
- [ ] `editor/` 没有任何改动（`git diff refactor-base -- editor/` 为空）。
- [ ] 21 组 headless 检查全部通过，每组检查数与基线表一致。
- [ ] 测试文件中不再有重复定义的 `_check` / `_frames` / `_remove_tree`。

---

## 阶段 1：场景核心（新旧并存）

**目标**：实现 design.md 第 3–6 节的纯数据核心，并用测试固定行为。旧代码保持不动，应用仍运行旧路径。

**范围**

- 新增 `editor/core/scene/`：
  - `diagnostic.gd`
  - `strict_json.gd`
  - `property_spec.gd`
  - `node_types.gd`
  - `scene_node.gd`
  - `scene_document.gd`
  - `scene_rules.gd`
  - `scene_transaction.gd`
  - `scene_edit.gd`
  - `scene_ops.gd`
  - `node_codec.gd`
- 新增 `editor/core/terrain/terrain_rules.gd`，包含 `occupancy_conflict`、`line_cells`、`rectangle_cells`、`rectangle_outline_cells`。形状算法从 `TerrainRegion` 复制过来，边界改为接收 `Vector2i` 网格尺寸。
- `TerrainPresets` 新增 `kind_attributes(kind)`（不含 `visible`）。旧函数 `attributes()` 暂时保留。
- `GridCalibration` 不改；推导值放在 `SceneDocument.meters_per_pixel()` / `cell_px()` 中。
- 新增测试：`verify_strict_json.gd`、`verify_scene_model.gd`、`verify_node_codec.gd`，并加入 `verify.sh`。

**不做**：不修改任何现有 `editor/` 文件（`terrain_presets.gd` 只新增函数）；不接入 UI。

**验收标准**

- [ ] 类名与 API 与 design.md 第 3–6 节一致；偏差写入报告。
- [ ] `StrictJson`：拒绝注释、尾随逗号、重复键（含 `"a"` 与 `"a"` 重复）、`NaN`、前导零、单引号、控制字符、65 层嵌套、多余内容；整数解析为 `int`；`lines` 表对嵌套路径给出正确行号。
- [ ] `PropertySpec`：每种 kind 都有解码成功、编码往返、类型错误、范围外、`null` 的测试。`check()` 对类型不匹配（例如 int 属性收到 float）返回错误，不做转换。
- [ ] `NodeCodec`：
  - 所有固定节点和所有对象类型都完成「编码 → 文本 → 解析」往返，结果深度相等，文本重复编码逐字节一致；
  - 外层字段缺失 / 多余、`version: 1`、未知类型、`IMMUTABLE_IDENTITY` 场景都被拒绝；
  - 诊断的 `line` 指向出错字段所在行（至少覆盖顶层属性、struct_map 内字段、`cells` 数组元素）。
- [ ] `SceneRules`：design.md 4.5 表中每个 code 至少一个触发用例与一个不触发用例。`TERRAIN_OVERLAP` 覆盖：第 32 位、未加载种类不占位、Mask / Priority / 隐藏不影响、为两个节点各生成诊断。
- [ ] `SceneTransaction`：
  - 被拒绝的事务之后，原文档所有节点对象 `is_same` 不变；
  - 无实际变化时 `commit()` 返回 null；
  - `SceneEdit.revert` 后深度相等，`apply` 后与事务预览深度相等；
  - 新 id 与名称的生成跳过保留 id 和大小写冲突。
- [ ] `SceneOps`：每个函数都有「做 → 撤销 → 重做」深度相等测试；`set_terrain_kind` 卸载后保留格子与副本，重新加载恢复原副本。
- [ ] 新代码中没有 design.md 1.1 节禁止的写法。类型检查只出现在 `strict_json.gd`、`property_spec.gd`、`node_codec.gd` 的解码路径中。
- [ ] 旧测试全部通过，检查数不变。

---

## 阶段 2：项目存储 v2（新旧并存）

**目标**：实现 design.md 第 7 节。旧 `ProjectStore` 不动。

**范围**

- 新增 `editor/core/project/project_paths.gd`、`project_storage.gd`，以及结果类（`ProjectSnapshot`、`SceneSnapshot`、`ProjectSaveResult`、`AssetImportResult`）。结果类可以放在 `project_storage.gd` 同目录下的独立文件中。
- 新增测试 `verify_project_storage.gd`，加入 `verify.sh`。

**不做**：不接入应用；不删除旧 store。

**验收标准**

- [ ] 保存 → 读取往返：多个场景、所有节点类型，文档深度相等，`current_scene` 恢复，节点顺序保持。
- [ ] 第二次保存时，未修改节点复用原文件路径，只为修改过的节点写新文件；清单中混合不同 revision 的路径能正确读取。
- [ ] 外部修改清单或任一节点文件后，保存报 `EXTERNAL_CHANGE`，清单字节不变。暂存后、提交前的二次指纹检查通过代码审查确认，不为测试在生产代码中加钩子。
- [ ] 指纹不读取资产文件内容（审查代码确认），清单或节点变化时指纹改变，删除节点文件时指纹改变。
- [ ] `ProjectPaths`：拒绝绝对路径、`..`、反斜杠、冒号、空段、符号链接段、中间段为文件。
- [ ] 资产导入：内容寻址命名，相同内容复用，源文件字节不变；BMP / JPEG / WebP / PNG 扩展名按实际格式。
- [ ] 损坏读取：一个场景的某个节点 JSON 损坏时，该场景 `document == null`，全部节点原文完整保留在 `texts`；其他场景正常。清单损坏时 `manifest_ok == false`。
- [ ] 写文件路径只解析一次，没有写后回读比对。
- [ ] 旧测试全部通过。

---

## 阶段 3：编辑器状态层（新旧并存）

**目标**：实现 design.md 第 8 节的 `state/` 模块，用 headless 测试固定行为。不接入 UI。

**范围**

- 新增 `editor/state/`：
  - `editor_context.gd`
  - `document_session.gd`
  - `command_history.gd`
  - `source_drafts.gd`
  - `diagnostic_store.gd`
  - `basemap_cache.gd`
  - `editor_actions.gd`
- 新增测试 `verify_editor_state.gd`，加入 `verify.sh`。

**不做**：不修改 workspace 或任何面板。

**验收标准**

- [ ] `EditorContext.edit`：
  - 成功时发出 `document_edited` 与 `documents_changed`，且每个信号只发一次；
  - 失败时发出 `edit_rejected` 与 `notice`，文档与 `history.state_id()` 不变；
  - 无变化时不发出任何信号。
- [ ] 修改标记：编辑后为真；撤销到保存点为假；「撤销 → 新编辑」后为真，即使编辑次数与保存时相同；新建文档未保存为真；删除文档或调整顺序后项目为真。
- [ ] 撤销新建节点后，选择回到 `map`。
- [ ] `CommandHistory`：上限 200；超限后最旧记录被丢弃；`state_id` 单调且唯一。
- [ ] `SourceDrafts`：内容等于规范文本时删除草稿；`base` 只在首次建立时记录；冲突判定正确。
- [ ] `validate_drafts` / `apply_drafts`（正常文档）：
  - 多个草稿作为一个整体校验；
  - 任一失败时什么都不应用，诊断归属到各自节点；
  - 修改 id / type / parent 报 `IMMUTABLE_IDENTITY`；
  - 成功时形成一个撤销步骤，并清空草稿与 `draft:<uid>`；
  - 通过 `edit()` 修改了带草稿的节点后，出现 `SOURCE_CONFLICT`；放弃草稿后冲突消失。
- [ ] `apply_drafts`（损坏文档）：
  - 修复成功后 `document` 非空、历史为空、`is_dirty()` 为真，发出 `document_replaced`；
  - 修复失败时 `disk_texts` 与草稿都保持不变。
- [ ] `DiagnosticStore`：通道替换、清除、前缀清除，`changed` 每次操作只发一次。
- [ ] `BasemapCache`：哈希不符、解码失败、尺寸不符分别产生对应 code 的诊断。
- [ ] `EditorActions`：
  - 文本框聚焦时 `text_safe == false` 的动作不触发，`text_safe == true` 的动作触发；
  - 作用域不活动时不触发；
  - `blocked()` 为真时都不触发；
  - 一次按键只触发一次。
- [ ] `state/` 中除 `EditorActions` 的焦点类型判断外，没有对 `Control` 类型的引用。
- [ ] 旧测试全部通过。

---

## 阶段 4：切换到新核心

**目标**：应用全面改用 `SceneDocument`、`ProjectStorage`、`EditorContext`，删除旧模块。这是最大的阶段，建议在分支上按下列顺序推进，阶段内可以多次提交。

**范围**（建议顺序）

1. **Workspace 组装根**：放置 `EditorContext`、`EditorActions`、`ProjectController`、`ScriptController`；面板改为 `bind(context)`；删除 `mark_map_changed`、`maps`、`_map_states`、`_dirty`、`current_map_index`、`_grid_target`、`_delete_target`。
2. **ProjectController**：实现 design.md 9.1 节全部方法。`Application` 的未保存决定与 Revert 确认改用 `context.is_project_dirty()` 和 `ProjectController.save()`。
3. **ScriptController**（只针对正常文档）：按 design.md 9.2 节实现绑定、编辑、防抖调用 `validate_drafts`、`apply_drafts`、放弃。
4. **面板**：
   - SceneTreePanel、InspectorPanel（含注册表驱动的通用属性行与 terrain 分组，见 design.md 10.3）、TerrainPanel、ToolbarPanel、StatusBarPanel、MapOverviewPanel、OutputPanel、ViewportWorkspace 按 design.md 10.2 节改写；
   - `TerrainInspector` 的专用逻辑并入通用 Inspector；
   - 本阶段树的「删除地图」「修改行列」仍以信号交给 workspace 打开对话框，菜单与快捷键保持旧的连接方式。阶段 7 才统一改为触发动作。
5. **MapView / MapScene**：
   - 读取 `SceneDocument` 与 `BasemapCache`；几何缓存改用 `(id, revision)`；
   - 现有 `TerrainCanvasTool` 改为预览后一次提交 `SceneOps.edit_cells`，包括刷子擦除（B3）；
   - 测量 / 偏移交互暂留在 MapView 内，但改为操作校准窗口的草稿 `SceneDocument`（design.md 10.6）。
6. **损坏场景（临时形态）**：显示为页签；画布显示损坏提示；Script 以只读方式显示磁盘原文；禁止保存。完整的修复功能在阶段 5 完成。
7. **删除旧模块**：
   - 脚本：`SceneCodec`、`ProjectStore`、`SceneDocumentSession`、`SceneDocumentController`、`TerrainController`、`MapLayers`、`TerrainRegion`、`MapValidation`；
   - 函数：`TerrainPresets.attributes()`、`GridCalibration.make_draft()`；
   - 以及它们的 `.gd.uid`。
8. **开发入口与 fixture**：
   - `tests/scenes/workspace_preview.gd` 改为通过 `ProjectController` 创建地图；
   - 删除 `tests/fixtures/workspace/` 下的 v1 `project.sim.json`、`scenes/`、`assets/`，保留 `example.png` 与 README，并更新 README。
9. **测试**：
   - 删除 `verify_scene_codec.gd`、`verify_project_store.gd`（已由阶段 1、2 的测试取代）；
   - 改写其余 UI / 集成测试，使其只使用公共 API；
   - 原有覆盖点逐条保留，只有与行为变化 B1–B11 冲突的断言按新行为修改。

**验收标准**

- [ ] `grep -rnE "SceneCodec|ProjectStore\b|SceneDocumentSession|SceneDocumentController|TerrainController|MapLayers|TerrainRegion|MapValidation|mark_map_changed|make_draft" editor tests tools` 无结果。
- [ ] `grep -rnE "\b[a-z_]+\._[a-z]" tests/*.gd` 无结果，只允许套件访问自身成员。
- [ ] `workspace.gd` ≤ 250 行，不持有文档状态。
- [ ] 面板之间没有相互引用；controller 只调用面板的公共方法；`state/` 不引用 `Control`。
- [ ] 每次画布编辑、Inspector 修改、文本应用都形成一个撤销步骤（测试中通过 `context.undo()` / `redo()` 验证），撤销后画布、树、Inspector、Script 文本与模型一致。
- [ ] 一次涂选拖动（多次鼠标移动）只产生一次 `document_edited`。
- [ ] 修改标记不通过序列化比较得出（审查代码确认）；页签 `(*)`、状态栏、Save 按钮与 `is_project_dirty()` 一致。
- [ ] 以下流程有集成测试：保存 → 关闭 → 重新打开后深度相等；Revert；外部修改（项目干净时自动重新读取，有修改时报 `EXTERNAL_CHANGE`）；未保存关闭的三个选项；保存失败时不继续关闭。
- [ ] 中心模式要求（design.md 10.7）的原有测试继续通过：常驻实例、后台 process、输入隔离、Script 中 resize、相机与纹理保留、删除最后一张地图或关闭项目后回到 2D。
- [ ] 两个文档之间选择、视图、撤销历史相互独立。
- [ ] `verify.sh` 与 `verify.sh --native` 全部通过。

---

## 阶段 5：损坏场景修复与诊断视图

**目标**：完成 D3（损坏场景作为纯文本文档）与 B8（Validation 页显示诊断）。

**范围**

- SceneTreePanel：损坏文档的树来自 `NodeCodec.outline`。能解析的节点按自身 `parent` 归类；不能解析的挂在根下并标红；固定节点始终显示在固定位置。
- ScriptController：损坏文档可编辑；应用与放弃走阶段 3 已实现的 `apply_drafts` 与草稿规则。
- ValidationPanel：显示当前场景的诊断与项目级诊断，按节点分组，可点击定位。
- 底图加载失败时文档正常打开，`scene:<uid>` 通道有诊断，画布显示无底图状态。

**验收标准**

- [ ] 损坏场景打开后，每个节点的磁盘原文逐字节可见；没有替代模型，没有按名称推测类型的代码（审查 `outline` 与 ScriptController）。
- [ ] 修复后保存，清单引用新文件；修复前保存被阻止，诊断明确。
- [ ] 在损坏文档中 Discard，恢复的是最初磁盘原文，而不是任何生成文本。
- [ ] 清单损坏：没有文档，项目级诊断可见，保存被阻止；修复磁盘文件后 Revert 可以正常打开。
- [ ] 删除损坏文档后，`scene:<uid>` 与 `draft:<uid>` 通道被清除。
- [ ] Validation 页与 Output 中的诊断数量一致（同一过滤条件下）；点击两者都能定位。
- [ ] 原 `verify_document_edgecases` 的覆盖点保留或按 D3 改写。
- [ ] `verify.sh` 与 `--native` 全部通过。

---

## 阶段 6：画布工具插件化

**目标**：实现 design.md 10.4–10.6 节。MapView 只负责相机、输入路由和工具托管。

**范围**

- 新增 `editor/ui/canvas/tools/`：
  - `canvas_tool.gd`
  - `canvas_tools.gd`
  - `select_tool.gd`
  - `terrain_paint_tool.gd`
  - `measure_tool.gd`
  - `offset_tool.gd`
- 删除 `terrain_canvas_tool.gd`，以及 MapView 中的 `interaction` 字符串分支、测量 / 偏移字段与逻辑。
- 校准窗口改用 `MeasureTool` / `OffsetTool`；`MapView.grid_enabled` 控制网格显示。
- `hover_changed` 只携带格子坐标。
- 工具栏按钮由 `CanvasTools.available_for` 决定；默认工具规则只在 `CanvasTools.default_for` 一处。

**验收标准**

- [ ] `map_view.gd` 中没有 terrain、测量、偏移的业务逻辑（只有相机、路由、提示栏、托管工具）。
- [ ] 新增一个工具只需新建一个 `CanvasTool` 子类并在 `CanvasTools` 登记；审查确认没有其他需要同步修改的地方。
- [ ] 原有地形绘制、形状、取消时机、相机优先、画布外释放、占位拒绝提示、校准测量 / 偏移 / 预览 / 确认的测试全部通过（原生输入）。
- [ ] `verify.sh` 与 `--native` 全部通过。

---

## 阶段 7：动作与快捷键、撤销 / 重做入口

**目标**：实现 design.md 8.7 节，开放 B9。

**范围**

- Workspace 注册 design.md 8.7 表中的全部动作；Application 注册 `project.close`、`app.quit`。
- MenuBarPanel 由动作驱动，包括文字、可用状态、勾选状态和快捷键文本；`MenuBar.set_process_shortcut_input(false)`。
- 删除 `application.gd._input`、`workspace.gd._unhandled_key_input`、`NodeScriptPanel._on_editor_input` 中的快捷键处理，以及 `window_controller.gd._input` 中的 F10 / F11 处理（改为动作）；删除 `set_workspace_mode` 中增删 G / C accelerator 的代码。
- 启用 Edit → Undo / Redo；菜单项可用状态跟随 `can_undo` / `can_redo`。
- 工具栏的网格、坐标、适配按钮改为触发动作。

**验收标准**

- [ ] `grep -rnE "_unhandled_key_input|_shortcut_input|func _input" editor` 只剩 `editor_actions.gd`、`map_view.gd`（相机修饰键与画布外释放）和 `window_controller.gd`（若仍需监听窗口事件，需在报告中说明）。
- [ ] 原生输入测试：
  - Script 中按 G / C / Home 不影响画布，Mod+Enter 应用，Mod+S 保存；
  - Script 中 Mod+Z 只撤销文本框内容，不撤销场景；
  - 2D 中 Mod+Z 撤销场景编辑；
  - 任一模态窗口打开时快捷键全部不生效；
  - 每次按键只触发一次（用计数断言）。
- [ ] Undo / Redo 菜单在无可撤销内容时禁用。
- [ ] `verify.sh` 与 `--native` 全部通过。

---

## 阶段 8：文档改写与最终清理

**目标**：完成 design.md 第 14 节，并做一次全库清理检查。

**范围**

- 改写：
  - `AGENTS.md`：删除阶段 0 插入的「重构进行中」段落；
  - `README.md`；
  - `docs/architecture.md`；
  - `docs/development.md`；
  - `docs/scene_format.md`（v2）；
  - `docs/roadmap.md`（移除已完成的撤销 / 重做，补充基于注册表的对象类型扩展流程）。
- 全库清理，逐条处理以下检查的结果：

  ```sh
  grep -rnE "is (Dictionary|Array|String)\b" editor --include=*.gd
  grep -rn "is_instance_valid\|is_node_ready()" editor --include=*.gd
  grep -rnE "\.get\(\"" editor/state editor/controllers editor/ui --include=*.gd
  grep -rnE "node_key|\"path\":" editor --include=*.gd
  find editor -name "*.gd" | xargs wc -l | sort -n | tail -10
  ```

  每一处剩余结果都要么删除，要么在报告中按文件列出保留理由。保留理由必须属于 design.md 1.1 节的四类边界之一。

**验收标准**

- [ ] 文档中不再出现已删除的类名、v1 字段名、像素级或计时级实现细节（例如「26 逻辑像素」「六秒」只能出现在代码常量中）。
- [ ] `AGENTS.md` 覆盖 design.md 第 14 节列出的全部要点，并能指导「新增一种对象类型」：给出需要修改的文件清单与测试要求。
- [ ] 清理检查的剩余结果都有保留理由。
- [ ] `editor/` 下除 `node_codec.gd` 与 `strict_json.gd` 外，没有超过 400 行的脚本；超出的在报告中说明。
- [ ] `verify.sh` 与 `--native` 全部通过。

---

## 阶段报告模板

```markdown
# 阶段 N：<标题>

## 完成内容
- 按模块列出新增 / 修改 / 删除的文件与职责

## 偏差
- 与 design.md / phases.md 不同之处、原因、影响

## 验证
- verify.sh：各组 PASS / 检查数（附与上一阶段相比的变化）
- verify.sh --native：结果，或「未运行：原因」

## 验收自查
- 逐条对应本阶段验收标准：已满足 / 未满足及原因

## 遗留问题
- 需要验收方决定的问题
```
