# 分阶段实施与验收

[目标设计](001-refactor-design.md)

实施方：Codex。验收方：Claude。每个阶段只实现本文件中该阶段的范围；最终形态以 [design.md](001-refactor-design.md) 为准。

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
   SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh scene_model editor_state   # 开发中只跑受影响的检查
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
- 验证按需运行，不要每次都跑全套：
  - 开发过程中只运行受影响的检查：`./tools/verify.sh <名称…>`；测试脚本出错的套件会立即失败并报告出错位置，不需要等待，也不要手动结束进程；
  - 阶段结束时运行一次完整的 `./tools/verify.sh`（headless，并行，约 10 秒）；
  - `--native`（约 1 分钟，会弹出窗口并移动鼠标）只在本阶段修改了 `editor/ui`、`editor/workspace.gd`、`editor/application.gd` 或输入处理时运行；
  - `--display`（约 1 分钟，窗口会反复进入全屏）只在修改了 `window_controller.gd` 或显示设置时运行。
- 测试保持精简，只留能发现问题的断言：
  - 每条验收标准用能证明它的最少断言覆盖；
  - 同一性质取一个代表值加边界值，不为多组等价数据或多个窗口尺寸重复断言；
  - 循环里的检查在循环结束后断言一次，不要每轮断言；汇总断言的失败消息要写出是哪一项出了问题；
  - 不输出截图；不为已删除或即将删除的旧模块写测试。
- 每个阶段结束时，`verify.sh` 全部通过，日志中没有 `SCRIPT ERROR:` / `ERROR:`。

## 基线

`scene_codec`、`project_store` 两组在阶段 3b 验收后删除：它们测试的旧模块已冻结并将在阶段 4 删除，对应行为由阶段 1、2 的新测试覆盖。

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

## 阶段 3b：设计修订返工（核心与状态层）

**目标**：把 design.md 的修订（D6–D9，2026-10-13）落实到阶段 1–3 已完成的 core 与 state 代码。旧 UI 路径不动，应用仍运行旧实现。标签 `refactor-p3b`，报告 `docs/refactor/reports/phase-3b.md`，审查范围 `refactor-p3..refactor-p3b`。

**范围**

1. **注册表与属性**（design.md 3.1、4.1、4.3、4.4）
   - `PropertySpec`：删除 `struct_map` kind、`fields`、`active_key`；新增 `requires`、`sim`。
   - `NodeTypes`：
     - 对象类型登记表改为每个类型一条（parent 加完整属性列表），构建代码不按类型名分支；
     - terrain 的八个种类属性改为顶层属性，设 `requires = "kind"`；
     - 按 design.md 4.2、4.3 设置 `sim`；
     - 新增 `item_parent(type)`；`spec(type, name)` 不再解析路径。
   - `SceneNode`：删除 `value()`，新增 `freeze()`。`freeze()` 按属性的 kind 找到容器值，不用 `is Dictionary` 判断。
2. **事务、规则与操作**（design.md 3.3、4.5、5.1、5.3）
   - `SceneTransaction.set_value(id, name, value)` 不再解析路径；`commit()` 冻结进入编辑的节点。
   - `SceneDocument.create` 与 `NodeCodec.decode_scene` 返回前冻结全部节点。
   - `SceneRules`：删除 `MISSING_KIND` 和 struct_map 内的引用扫描；新增 `CELLS_RANGE`。
   - `SceneRules` 的占位检查与 `TerrainRules.occupancy_conflict` 直接读取节点的 `collision_layer`。
   - `SceneOps`：按 design.md 5.3 改写 `set_terrain_kind`、`edit_cells`、`resize_grid`；删除 `set_kind_attribute`。
3. **规范文本与读取**（design.md 6.1、6.3、6.5、7.3）
   - 新增 `NodeCodec.write`，`text()` 改用它。项目清单的写法不变。
   - `parse_node` 增加 `fill_missing` 与 `warnings`；`decode_scene` 以 `fill_missing = true` 解析并汇总 warnings。
   - `SceneSnapshot.warnings`，由 `ProjectStorage.load_project` 填写。
4. **状态层**（design.md 8.1、8.2、8.5）
   - `EditorContext.open_project` 不再改写各会话的 `saved_state`。
   - 修复损坏文档成功后，把解码的 warnings 写入 `load:<uid>`。
   - `mark_saved` 清除所有 `load:` 通道；`remove_document` 同时清除该文档的 `load:<uid>`。
   - 连续编辑合并：`SceneEdit.merge`，`CommandHistory.push` 的 `merge_key` 与 `seal()`，`EditorContext.edit` / `edit_in` 的 `merge_key` 参数及封口时机（design.md 5.2、8.1、8.3）。
   - 界面意图：`EditorContext` 新增 `reveal`、`source_requested`、`output_requested`、`project_saved`（design.md 8.1）。`output_requested` 的发出方是阶段 4 的 controller，本阶段只声明信号。
5. **阶段 3 验收的修复**（`docs/refactor/reviews/phase-3.md` 的 T1–T3）
   - T1：带草稿的节点不能被移除（design.md 8.1、8.3）。`CommandHistory` 新增 `next_undo` / `next_redo`；`EditorContext` 在提交编辑、撤销、重做之前检查，拒绝时报 `DRAFT_PENDING`。删除 `_draft_transaction` 中「草稿对应的节点已不存在」的分支。
   - T2：`BasemapCache.texture(doc)` 与 `load` 的缓存规则（design.md 8.6）。
   - T3：`SceneTransaction.replace_node` 拒绝修改 `readonly` 属性，报 `READONLY_PROPERTY`（design.md 4.1、5.1、6.1）。
6. **测试**：同步改写 `verify_strict_json`、`verify_scene_model`、`verify_node_codec`、`verify_project_storage`、`verify_editor_state`。

**不做**：不修改任何 UI、旧 controller 或旧模块；不实现导出（阶段 8）；`TerrainPresets.attributes()` 保留到阶段 4。

**验收标准**

- [ ] `grep -rnE 'struct_map|active_key|set_kind_attribute|MISSING_KIND|props\.kind_attributes|"kind_attributes' editor tests` 无结果。
- [ ] `grep -rn "ITEM_TYPES" editor tests` 只出现在 `node_types.gd`；注册表构建代码中没有按类型名的分支。
- [ ] 规范文本：
  - 坐标与颜色各占一行，例如 `[1, 1]`、`[0.5, 0.5, 0.5]`；空 `cells` 写成 `[]`；浮点数带小数点或指数；
  - 10,000 格 terrain 的文本行数不超过格子数加 50；
  - 包含所有节点类型的文档经「文本 → 解析」深度相等，重复编码逐字节一致。
- [ ] 补默认值：
  - 缺少登记属性的文本经 `decode_scene` 得到正常文档，缺失处为注册表默认值，每处一条 `PROPERTY_DEFAULTED`（severity 为 warning，带 `node_id`、`field`、`file`）；
  - 同样的文本经 `parse_node`（`fill_missing = false`）报 `MISSING_PROPERTY`；
  - 未知属性在两种模式下都是错误。
- [ ] `load_project`：含缺失属性的场景 `document` 非空、`diagnostics` 为空、`warnings` 非空；保存后重新读取，`warnings` 为空，磁盘文本等于规范文本。
- [ ] 冻结：
  - `create`、`decode_scene`、提交编辑之后，文档中每个节点的 `props` 及 terrain 的 `cells` 都是只读；
  - `clone()` 的副本与事务中的节点可写；
  - 撤销 / 重做之后，文档中的节点与编辑记录中的对象 `is_same`，并且仍是只读。
- [ ] `set_terrain_kind`：加载时写入预设值；切换时覆盖原值；卸载时保留属性值与格子；做 → 撤销 → 重做深度相等。
- [ ] `resize_grid`：缩小时删除所有 terrain 在范围外的格子，一次撤销同时恢复行列与格子。
- [ ] `CELLS_RANGE`：
  - `edit_cells` 传入范围外的格子时事务被拒绝，文档不变；
  - 只缩小 Grid 行列的文本草稿在有范围外格子时被拒绝，诊断归属到对应的 terrain 节点。
- [ ] `TERRAIN_OVERLAP` 的原有覆盖点保留：第 32 位、未加载种类不占位、Mask / Priority / 隐藏不影响、为两个节点各生成诊断。
- [ ] 状态层：
  - `open_project` 保留会话的 `saved_state`，`saved_state == -1` 的会话打开后 `is_dirty()` 为真；
  - 修复成功后 `load:<uid>` 含 warnings；
  - `mark_saved` 与 `remove_document` 清除 `load:` 通道；`mark_saved` 发出一次 `project_saved`；
  - `reveal` 依次激活文档、选择节点，并发出一次 `source_requested(line)`。
- [ ] 连续编辑合并：
  - 同一 `merge_key` 的 255 次连续编辑只占一个撤销步骤，一次撤销回到最初的值，此前的编辑仍然可以撤销，`document_edited` 发出 255 次；
  - `seal()`、`select`、`undo` 之后，同一 key 的编辑另起一步；
  - `mark_saved` 之后同一 key 的编辑也另起一步，撤销它回到保存点时修改标记消失。
- [ ] T1：
  - 节点带草稿时，撤销新建它的编辑被拒绝：文档、`history.state_id()`、草稿都不变，`edit_rejected` 与 `notice` 各发一次，诊断为 `DRAFT_PENDING`；
  - 放弃草稿后同一次撤销成功；
  - 用 `tx.remove_node` 删除带草稿的节点、以及会删除带草稿节点的重做，同样被拒绝。
- [ ] T2：两篇文档引用同一资产、其中一篇声明了错误的 `size` 时，无论加载顺序，正确的那篇 `texture(doc)` 非空，错误的那篇为 null 并得到 `IMAGE_SIZE`。
- [ ] T3：草稿修改 Basemap 的 `path` 或 `size` 时报 `READONLY_PROPERTY`，文档不变；`set_value` 仍可写入这两个属性（创建地图时使用）。
- [ ] 新代码中没有 design.md 1.1 节禁止的写法。
- [ ] 旧测试全部通过，检查数不变。

---

## 阶段 4：切换到新核心

**目标**：应用全面改用 `SceneDocument`、`ProjectStorage`、`EditorContext`，删除旧模块。这是最大的阶段，建议在分支上按下列顺序推进，阶段内可以多次提交。

**检查点 4a（竖切）**：新核心此前只被单元测试验证过，先用一条完整路径检验状态层接口，再铺开其余面板。

- 完成下面的第 1、2 步，以及让这条路径跑通所需的最少面板改动：打开项目 → 场景树显示节点 → 选择节点 → Inspector 修改一个属性 → 撤销 / 重做 → 保存 → 重新打开后深度相等。
- 用一个新的集成测试 `tests/verify_workspace_slice.gd` 固定这条路径，并加入 `verify.sh`。
- 提交并打标签 `refactor-p4a`，在阶段报告中写明状态层接口的缺口和为此做的改动。此时其余旧 UI 测试允许失败。
- 验收方审查通过后再继续其余步骤。最终验收仍以 `refactor-p4` 为准，竖切测试保留。

**范围**（建议顺序）

1. **Workspace 组装根**：放置 `EditorContext`、`EditorActions`、`ProjectController`、`ScriptController`；面板改为 `bind(context)`；删除 `mark_map_changed`、`maps`、`_map_states`、`_dirty`、`current_map_index`、`_grid_target`、`_delete_target`。
2. **ProjectController**：实现 design.md 9.1 节除 `export_scene` 以外的方法（导出在阶段 8）。`Application` 的未保存决定与 Revert 确认改用 `context.is_project_dirty()` 和 `ProjectController.save()`。
3. **ScriptController**（只针对正常文档）：按 design.md 9.2 节实现绑定、编辑、防抖调用 `validate_drafts`、`apply_drafts`、放弃。
4. **面板**：
   - SceneTreePanel、InspectorPanel（含注册表驱动的通用属性行与 terrain 分组，见 design.md 10.3）、TerrainPanel、ToolbarPanel、StatusBarPanel、MapOverviewPanel、OutputPanel、ViewportWorkspace 按 design.md 10.2 节改写；
   - `TerrainInspector` 的专用逻辑并入通用 Inspector；
   - 本阶段树的「删除地图」「修改行列」仍以信号交给 workspace 打开对话框，菜单与快捷键保持旧的连接方式。阶段 7 才统一改为触发动作。
5. **MapView / MapScene**：
   - 读取 `SceneDocument` 与 `BasemapCache`；几何缓存以节点 id 为键，`cells` 不变时复用（design.md 10.4）；
   - 现有 `TerrainCanvasTool` 改为预览后一次提交 `SceneOps.edit_cells`，包括刷子擦除（B3）；
   - 测量 / 偏移交互暂留在 MapView 内，结果交给校准窗口，由窗口通过草稿事务写入；同时加入 `grid_enabled` 与 `measurement_enabled` 两个显示开关（design.md 10.4、10.6）。
6. **损坏场景（临时形态）**：显示为页签；画布显示损坏提示；Script 以只读方式显示磁盘原文；禁止保存。完整的修复功能在阶段 5 完成。
7. **删除旧模块**：
   - 脚本：`SceneCodec`、`ProjectStore`、`SceneDocumentSession`、`SceneDocumentController`、`TerrainController`、`MapLayers`、`TerrainRegion`、`MapValidation`；
   - 函数：`TerrainPresets.attributes()`、`GridCalibration.make_draft()`；
   - 以及它们的 `.gd.uid`。
8. **开发入口与 fixture**：
   - `tests/scenes/workspace_preview.gd` 改为通过 `ProjectController` 创建地图；
   - 删除 `tests/fixtures/workspace/` 下的 v1 `project.sim.json`、`scenes/`、`assets/`，保留 `example.png` 与 README，并更新 README。
9. **测试**：
   - `verify_scene_codec.gd`、`verify_project_store.gd` 已在阶段 3b 验收后删除；
   - 改写其余 UI / 集成测试，使其只使用公共 API；
   - 每个套件覆盖的行为都要保留，只有与行为变化 B1–B19 冲突的断言按新行为修改；
   - 改写时按通用规则精简：同一行为在多个窗口尺寸或多组等价数据上的重复断言，合并为一个代表用例加一个边界用例；删除截图输出。被合并或删除的覆盖点在阶段报告中列出。

**验收标准**

- [ ] `grep -rnE "SceneCodec|ProjectStore\b|SceneDocumentSession|SceneDocumentController|TerrainController|MapLayers|TerrainRegion|MapValidation|mark_map_changed|make_draft" editor tests tools` 无结果。
- [ ] `grep -rnE "\b[a-z_]+\._[a-z]" tests/*.gd` 无结果，只允许套件访问自身成员。
- [ ] 检查点 `refactor-p4a` 已经过验收方审查；竖切测试保留在最终测试集中；`reviews/phase-4a.md` 的 W1–W6 已处理。
- [ ] `workspace.gd` ≤ 250 行，不持有文档状态。
- [ ] 面板之间没有相互引用；controller 只调用面板的公共方法；`state/` 不引用 `Control`。
- [ ] 每次画布编辑、Inspector 修改、文本应用都形成一个撤销步骤（测试中通过 `context.undo()` / `redo()` 验证），撤销后画布、树、Inspector、Script 文本与模型一致。
- [ ] 一次涂选拖动（多次鼠标移动）只产生一次 `document_edited`。
- [ ] 修改标记不通过序列化比较得出（审查代码确认）；页签 `(*)`、状态栏、Save 按钮与 `is_project_dirty()` 一致。
- [ ] 以下流程有集成测试：保存 → 关闭 → 重新打开后深度相等；Revert；外部修改（项目干净时自动重新读取，有修改时报 `EXTERNAL_CHANGE`）；未保存关闭的三个选项；保存失败时不继续关闭。
- [ ] 中心模式要求（design.md 10.7）的原有测试继续通过：常驻实例、后台 process、输入隔离、Script 中 resize、相机与纹理保留、删除最后一张地图或关闭项目后回到 2D。
- [ ] 两个文档之间选择、视图、撤销历史相互独立。
- [ ] 读取缺少属性的节点文件：文档正常打开并显示为已修改，Output 有 `PROPERTY_DEFAULTED` warning，树节点不标红；保存后 warning 消失，修改标记清除。
- [ ] 修改行列：缩小网格时范围外的格子被删除，一次撤销同时恢复行列与格子。
- [ ] terrain：加载或切换种类写入预设值；`kind == ""` 时 Inspector 禁用种类属性。
- [ ] 校准窗口不直接修改草稿节点，所有写入都经过事务（审查代码确认）；测量之前不显示测量线，预览之前不显示网格。
- [ ] 拖动一次颜色滑条只形成一个撤销步骤，一次撤销回到拖动前的颜色（原生输入测试）。
- [ ] 界面协调按 design.md 10.1、10.2 的归属实现：
  - Output 诊断、树的文本图标、Inspector 的「文本」按钮、FileSystem 中的节点文件都经 `context.reveal` 定位，面板之间没有为此互相引用；
  - 保存失败、应用文本失败、发现外部修改时显示 Output 页，输入过程中的防抖校验不切换页签；
  - 保存成功后 FileSystem 重新扫描；
  - Script 面板隐藏时，画布与 Inspector 的编辑不触发文本生成（审查代码确认）。
- [ ] `verify.sh` 与 `verify.sh --native` 全部通过。

---

## 阶段 5：损坏场景修复与诊断视图

**目标**：完成 D3（损坏场景作为纯文本文档）与 B8（Validation 页显示诊断）。

**范围**

- 阶段 4 验收的修复：`reviews/phase-4.md` 的 X1–X4，放在本阶段的第一个提交。
- SceneTreePanel：损坏文档的树来自 `NodeCodec.outline`。能解析的节点按自身 `parent` 归类；不能解析的挂在根下并标红；固定节点始终显示在固定位置。
- ScriptController：损坏文档可编辑；应用与放弃走阶段 3 已实现的 `apply_drafts` 与草稿规则。
- ValidationPanel：显示当前场景的诊断与项目级诊断，按节点分组，可点击定位。
- 底图加载失败时文档正常打开，`scene:<uid>` 通道有诊断，画布显示无底图状态。

**验收标准**

- [ ] `reviews/phase-4.md` 的 X1–X4 已处理，各有测试。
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

- 阶段 5 验收的修复：`reviews/phase-5.md` 的 Y1–Y6，放在本阶段的第一个提交，先于画布工具的改动。
- 新增 `editor/ui/canvas/tools/`：
  - `canvas_tool.gd`
  - `canvas_tools.gd`
  - `select_tool.gd`
  - `terrain_paint_tool.gd`
  - `measure_tool.gd`
  - `offset_tool.gd`
- 删除 `terrain_canvas_tool.gd`，以及 MapView 中的 `interaction` 字符串分支、测量 / 偏移字段与逻辑。
- 校准窗口改用 `MeasureTool` / `OffsetTool`：两个工具只把结果回调给窗口，不持有也不修改文档；显示开关沿用阶段 4 加入的 `grid_enabled` / `measurement_enabled`。
- `hover_changed` 只携带格子坐标。
- 工具栏按钮由 `CanvasTools.available_for` 决定；默认工具规则只在 `CanvasTools.default_for` 一处。

**验收标准**

- [ ] `reviews/phase-5.md` 的 Y1–Y6 已处理，Y1–Y5 各有测试。
- [ ] `map_view.gd` 中没有 terrain、测量、偏移的业务逻辑（只有相机、路由、提示栏、托管工具）。
- [ ] 新增一个工具只需新建一个 `CanvasTool` 子类并在 `CanvasTools` 登记；审查确认没有其他需要同步修改的地方。
- [ ] 原有地形绘制、形状、取消时机、相机优先、画布外释放、占位拒绝提示、校准测量 / 偏移 / 预览 / 确认的测试全部通过（原生输入）。
- [ ] `verify.sh` 与 `--native` 全部通过。

---

## 阶段 7：动作与快捷键、撤销 / 重做入口

**目标**：实现 design.md 8.7 节，开放 B9。

**范围**

- 阶段 6 验收的小项：`reviews/phase-6.md` 的 Z1–Z4，放在本阶段的第一个提交。
- Workspace 注册 design.md 8.7 表中的全部动作（`scene.export` 在阶段 8 注册）；Application 注册 `project.close`、`app.quit`。每个动作的 `enabled` / `checked` 按表中的可用条件实现。
- MenuBarPanel 由动作驱动，包括文字、可用状态、勾选状态和快捷键文本；`MenuBar.set_process_shortcut_input(false)`。
- 删除 `application.gd._input`、`workspace.gd._unhandled_key_input`、`NodeScriptPanel._on_editor_input` 中的快捷键处理，以及 `window_controller.gd._input` 中的 F10 / F11 处理（改为动作）；删除 `set_workspace_mode` 中增删 G / C accelerator 的代码。
- 启用 Edit → Undo / Redo；菜单项可用状态跟随 `can_undo` / `can_redo`。
- 工具栏的网格、坐标、适配按钮改为触发动作。

**验收标准**

- [ ] `reviews/phase-6.md` 的 Z1–Z4 已处理，Z1、Z2 各有测试。
- [ ] `grep -rnE "_unhandled_key_input|_shortcut_input|func _input" editor` 只剩 `editor_actions.gd`、`map_view.gd`（相机修饰键、Esc 取消手势与左键松开的转发）和 `window_controller.gd`（若仍需监听窗口事件，需在报告中说明）。
- [ ] 原生输入测试：
  - Script 中按 G / C / Home 不影响画布，Mod+Enter 应用，Mod+S 保存；
  - Script 中 Mod+Z 只撤销文本框内容，不撤销场景；
  - 2D 中 Mod+Z 撤销场景编辑；
  - 任一模态窗口打开时快捷键全部不生效；
  - 每次按键只触发一次（用计数断言）。
- [ ] Undo / Redo 菜单在无可撤销内容时禁用。
- [ ] 没有当前文档或当前文档损坏时，表中要求「当前文档正常」的动作都不可用，按对应的快捷键不报错。
- [ ] `verify.sh`、`--native` 与 `--display` 全部通过（本阶段修改了 F10 / F11 的处理）。

---

## 阶段 8：场景导出与 schema

**目标**：实现 design.md 第 15 节。导出文件是对外契约（D6）。

**范围**

- 阶段 7 验收的小项：`reviews/phase-7.md` 的 V1–V2，放在本阶段的第一个提交。
- 新增 `editor/core/scene/scene_export.gd`：`encode`、`text`、`save`、`schema`。
- `ProjectController.export_scene`；Workspace 注册 `scene.export` 并持有导出文件对话框；菜单 Scene → Export 由该动作驱动。
- 新增 `tools/export_scene.gd` 与 `tools/dump_schema.gd`。
- `PropertySpec.encode` 为 `vec2` 与 `color` 的分量写出最短十进制数（design.md 6.1）。节点文本与导出文件共用这个编码，所以放在定下对外格式的这个阶段做。
- 新增测试 `verify_scene_export.gd`，加入 `verify.sh`。命令行工具在测试中用 `OS.execute` 调用当前 Godot 可执行文件，针对临时项目运行。

**不做**：不实现仿真、端口或任何运行期接口（design.md 第 16 节）；不为它们建类。

**验收标准**

- [ ] `reviews/phase-7.md` 的 V1–V2 已处理（不要求新测试）。
- [ ] 导出包含所有对象类型的文档，结构与 design.md 15.1 一致：
  - 不出现任何 `sim == false` 的属性（`visible`、`opacity`、`color`、Basemap 的属性）；
  - 未加载种类的 terrain 只有 `name`、`kind`、`cells`；
  - 隐藏的对象照常输出；固定节点不出现在 `nodes` 中。
- [ ] `SceneExport.encode` 中没有按类型名的分支（审查代码确认）。测试按注册表逐类型核对：每个对象导出的属性集合，恰好等于该类型中 `sim == true` 且 `requires` 条件满足的属性。
- [ ] 同一文档两次导出逐字节一致；导出文本能被 `StrictJson` 解析。
- [ ] `vec2` 与 `color` 的分量：
  - 在 Script 中输入 `[0.1, -12.25]` 并应用，规范文本仍是 `[0.1, -12.25]`；
  - 任意 32 位分量写出再读回后相等（随机取值验证），第二次保存的文本逐字节一致。
- [ ] 编辑器内导出：
  - 不改变 `is_project_dirty()`、撤销历史和 `disk_texts`；
  - 有草稿时先应用，应用失败则不写文件；
  - 当前文档损坏时动作不可用。
- [ ] `save` 写入失败时返回消息，不留下临时文件，已有的目标文件保持原样。
- [ ] 命令行：
  - 列表模式输出每个场景的 uid、名称和是否可导出；
  - 导出模式写出的文件与编辑器内导出同一文档的结果逐字节一致；
  - 名称匹配多个场景、找不到场景、场景损坏时以非零退出码结束。
- [ ] `schema()` 覆盖全部固定节点类型与对象类型；每个属性的 `default` 能被对应的 `PropertySpec.decode` 解码回默认值；`dump_schema.gd` 的输出能被 `StrictJson` 解析。
- [ ] `scene_export.gd` 不引用 `state/` 或任何 `Control`。
- [ ] `verify.sh` 与 `--native` 全部通过。

---

## 阶段 9：文档改写与最终清理

**目标**：完成 design.md 第 14 节，并做一次全库清理检查。

**范围**

- 阶段 8 验收的小项：`reviews/phase-8.md` 的 S1–S3，放在本阶段的第一个提交。
- 改写：
  - `AGENTS.md`：删除阶段 0 插入的「重构进行中」段落；
  - `README.md`；
  - `docs/architecture.md`；
  - `docs/development.md`；
  - `docs/scene_format.md`（v2，含格式演进规则；导出文件格式单独成章，写给外部读取方，包括各 kind 的约束、schema 的用法和命令行工具的调用方式）；
  - `docs/roadmap.md`（移除已完成的撤销 / 重做与导出，补充基于注册表的对象类型扩展流程，写入 design.md 第 16 节的仿真方向）。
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

- [ ] `reviews/phase-8.md` 的 S1–S3 已处理，S1、S2 各有测试。
- [ ] `docs/scene_format.md` 的导出章节让外部读取方不读代码就能写出校验：每个 kind 的取值规则、坐标约定、版本规则、schema 与命令行工具的用法。
- [ ] 文档中不再出现已删除的类名、v1 字段名、像素级或计时级实现细节（例如「26 逻辑像素」「六秒」只能出现在代码常量中）。
- [ ] `AGENTS.md` 覆盖 design.md 第 14 节列出的全部要点，并能指导「新增一种对象类型」与「给类型加一个属性」：给出需要修改的文件清单、`sim` 的取舍、格式演进规则（design.md 6.5）与测试要求。
- [ ] 清理检查的剩余结果都有保留理由。
- [ ] `editor/` 下除 `node_codec.gd` 与 `strict_json.gd` 外，没有超过 400 行的脚本；超出的在报告中说明。
- [ ] `verify.sh` 与 `--native` 全部通过。

**返工**（`reviews/phase-9.md`，没有下一阶段，用一个返工提交完成，在报告末尾追加「返工」一节，重新打 `refactor-p9` 标签）

- [ ] R1：DockTabs 只在页面离开 Body（移除或释放）时更新缓存，不恢复生命周期守卫。测试：移出场景树再放回后，页数、页签标题和当前页不变。
- [ ] R2：`docs/scene_format.md` 的节点文本与导出示例换成实际的规范输出；名称规则写明首尾空白的字符范围、长度按码位计算、「换行或回车」指 U+000A 与 U+000D。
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
