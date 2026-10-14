# 阶段 1：场景核心（新旧并存）

## 完成内容

- `core/scene/diagnostic.gd`：八字段结构化诊断，不带旧兼容别名。
- `strict_json.gd`：一次递归解析生成值和路径行号；拒绝非标准语法、重复键、非法 Unicode 转义、int64 溢出与超过 64 层的容器。整数和浮点按 token 区分，不进行全篇第二次 JSON 解析。
- `property_spec.gd`：13 种属性的 JSON 解码、运行时检查和规范编码，包括 RGB、32 位掩码、保留网格外坐标的格子集合，以及全部地形种类属性副本。
- `node_types.gd`：9 个固定节点与 12 种对象类型的注册表，统一默认值、属性顺序、Inspector 分组元数据、引用目标及类型查询。
- `scene_node.gd` / `scene_document.gd`：节点深拷贝、稳定 UUID、节点顺序、父链显隐、校准推导值、版本分配与共享未修改节点的叠加视图。
- `scene_rules.gd`：节点规则、固定结构、身份、名称、引用及地形共同 Layer 占位。重叠按格子建立占用表，重复重叠格子不会重复报告同一节点对；双方均有诊断。
- `scene_transaction.gd` / `scene_edit.gd` / `scene_ops.gd`：修改克隆节点、整体校验和替换；无变化不生成编辑；撤销恢复原节点对象及删除前的位置。新增对象避开保留 id 和大小写冲突；常用操作均能撤销与重做。
- `node_codec.gd`：v2 节点文本、完整场景解码、不可静默丢弃的未知字段、基于解析路径的诊断定位，以及不推测类型的损坏文本 outline。
- `core/terrain/terrain_rules.gd`：占位预览查询、共同冲突信息、线段及两种矩形算法；形状查询接收 `Vector2i` 网格尺寸。
- `TerrainPresets` 仅追加 `kind_attributes(kind)`，旧 `attributes()` 保留，默认副本不含 `visible`。
- 新增 `verify_strict_json.gd`、`verify_scene_model.gd`、`verify_node_codec.gd`，加入 `tools/verify.sh`。所有新测试继承 `VerifySuite`，只调用公共 API。
- 应用继续使用旧模型、旧 codec 和旧 UI；没有提前接入阶段 2 的存储或阶段 3 的状态层。

## 偏差

- `SceneTransaction.set_value` 返回成功布尔值，替代设计中的 `void`；`SceneOps.set_terrain_kind` 使用这个结果决定是否创建属性副本，避免在调用方再次判断输入是否合法。原调用者可以忽略返回值。
- 增加少量被跨模块实际使用的公共接口：`PropertySpec.check_error` 保留结构化属性错误；`NodeTypes.is_registered_type` 查询注册类型；`SceneTransaction.remove_node` / `grid_size` 支持删除记录与格子操作；`NodeCodec.field_line` 统一最近父路径定位；`SceneEdit.positions` 记录删除位置。这些都是本阶段所需能力，不包含后续功能抽象。
- `StrictJsonResult`、`DecodeError`、`NodeParseResult`、`SceneDecodeResult` 为所属脚本中的小型 `RefCounted` 类，通过如 `NodeCodec.NodeParseResult` 的名称访问，未新增独立结果文件。
- 设计 3.2 要求固定节点按注册顺序，6.3 又提到按清单顺序插入。选择 3.2 的模型约定：固定节点始终按注册顺序，对象保持输入中的插入顺序；非规范输入的固定节点顺序被规范化。该情况有测试。
- `PropertySpec.check` / `check_error` 的类型判断属于编辑输入校验边界，必须严格区分运行时 `int` 和 `float`；因此类型判断并非仅出现在字面上的 `decode` 函数内。除此之外，类型判断只在 JSON 解码路径中，可信模型读取不重复检查类型或使用属性默认兜底。
- 与阶段 0 相同，资源扫描检查数会随新增脚本自然增长：`project` 为 **3107 → 3137（+30）**，对应 12 个新核心脚本与 3 个新检查脚本的加载和实例化检查。其余 20 组旧测试检查数不变；未修改任何旧测试断言。

## 验证

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
```

最终导入及 24 组检查全部 PASS，共 **5249 checks，0 failures**。最终统一验证日志没有 `SCRIPT ERROR:` / `ERROR:`。

| 组 | 阶段 0 | 阶段 1 | 结果 |
| --- | ---: | ---: | --- |
| headless | 38 | 38 | PASS |
| project | 3107 | 3137 | PASS（+30，新增脚本资源检查） |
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
| strict_json | — | 61 | PASS（新增） |
| scene_model | — | 372 | PASS（新增） |
| node_codec | — | 373 | PASS（新增） |

- `verify.sh --native`：未运行。本阶段不接入 UI，也不修改原生输入或布局；阶段 1 验收要求为纯数据及旧 headless 检查。
- `git diff --check` 通过；新增核心脚本均不超过 200 行。
- 静态检查：新核心没有 `.get` 默认值、`is_instance_valid`、`is_node_ready` 或 UI 依赖；`is Dictionary` / `is Array` 仅位于 `PropertySpec` 和 `NodeCodec` 的解码入口。数值转换仅用于 JSON 到运行时类型的边界转换。
- 新测试没有调用其他模块的私有成员；没有写入仓库 fixture。
- 日志：`.godot/refactor-phase-1.log`，各组最终日志位于 `.godot/verification/`。
- 非有限数 `1e999` 拒绝测试会产生 Godot 数字转换器的 `Exponent too high` 警告；结果仍为明确的 JSON 拒绝，无脚本错误或错误日志。

## 验收自查

- [x] 实现设计第 3–6 节的类与核心 API；新增接口及返回值差异已列出。
- [x] StrictJson 拒绝规则、int64 边界、整数类型、64/65 层与嵌套路径行号均覆盖。
- [x] 13 种 PropertySpec 均覆盖成功解码、编码往返、运行时类型检查、非法输入或范围、null；严格区分运行时整数与浮点。
- [x] 所有固定节点和对象类型的原生属性及编码结果深度往返相等，规范文本重复编码逐字节一致。
- [x] 缺失和未知字段、不支持的版本、未知类型、清单 id 不一致及文本身份修改均被拒绝。
- [x] 顶层、嵌套属性、重复字段名及 cells 数组元素的行号定位覆盖。
- [x] 设计 4.5 中全部规则 code 有触发和不触发覆盖；占位覆盖第 32 位、网格外保留坐标、卸载，以及显隐、透明度、Mask、Priority 不豁免占位。
- [x] 被拒绝的数值、结构、引用、占位及种类编辑保留原节点对象；无变化返回 null；预览、应用、撤销及重做深度相等。
- [x] 每个 SceneOps 操作覆盖做、撤销、重做；卸载及重新加载保留格子与已编辑副本；删除撤销恢复节点顺序。
- [x] 新 id / 名称跳过大小写冲突；保留 id 查询及生成规则覆盖。
- [x] 旧应用路径保持，旧测试全部通过。
- [ ] 旧检查数完全不变：资源扫描组因新增脚本增加 30，其余组不变，原因见「偏差」。

## 遗留问题

- 没有已知运行失败。需验收方确认列出的 API 补充、固定节点顺序解释和自然增加的资源检查数。
- 本阶段以 `refactor-p1` 标记，审查范围为 `git diff refactor-p0..refactor-p1`；下一阶段是项目存储 v2，尚未开始。

## 返工

依据 [阶段 0–1 验收意见](005-refactor-phase-0-1-review.md) 修复 R1–R5，并完成可选的 R6。本节更新前文对应结论，原实施记录保留。

- **R1：已修复。** `NodeTypes.has_prop` 仅精确匹配顶层属性名，嵌套路径仍由 `spec` 查询。新增回归验证：顶层 `kind_attributes/wall_preset/opacity` 被拒绝，节点为 null，诊断为 `UNKNOWN_PROPERTY`，包含该未知键的字段路径。
- **R2：已清理。** 明确 `tx.node` 的只读契约；删除 `validate` 中重复的身份和属性键检查，保留写入入口的验证。删除 3 项直接改写事务节点的测试。`SceneRules` 删除未注册类型和重复检查固定父节点缺失的不可达分支；`NODE_TYPE` 的场景测试改为已注册但不符合固定节点要求的类型，未知类型仍由 Codec 的原有测试覆盖。
- **R3：已完成。** `StrictJson`、`PropertySpec`、`NodeCodec`、`SceneRules`、`SceneTransaction` 的用户诊断消息均改为中文，code 保持英文常量。地形冲突消息包含双方名称、坐标和 Layer 序号；既有拒绝测试同时检查中文消息，冲突测试验证完整中文措辞。
- **R4：已修复。** `outline` 的 id 始终保留清单键。声明 id 不匹配时返回 `ok = false`，type / parent 为空；新增回归覆盖该结果。
- **R5：已修复。** `field_line` 在路径为空时结束查找，无匹配项返回 1。新增回归覆盖空行号表、无相关祖先或根条目、存在祖先但无根条目的情况。
- **R6：已完成。** `PropertySpec` 运行时类型表改为常量，节点引用与资产路径正则改为静态缓存，移除每次调用时的构造和编译。
- 验收方对 `design.md`、`phases.md` 的修订与 `reviews/phase-0-1.md` 随返工一并提交；没有修改阶段 0 的已接受实现，也没有开始阶段 2。

返工验证：

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
```

- 导入及 **24 组全部 PASS，共 5254 checks，0 failures**，最终统一验证日志没有 `SCRIPT ERROR:` / `ERROR:`。
- `strict_json`：61 → 61；`scene_model`：372 → 369（按 R2 删除 3 项检查）；`node_codec`：373 → 381（新增 8 项回归检查）。21 组旧测试全部通过，检查数与首次阶段 1 报告一致，`project` 为 3137。
- `git diff --check` 通过。静态复核确认 R2 指定分支与直接写事务节点的测试已删除，五个指定模块的诊断消息均已中文化。
- `verify.sh --native` 未运行：本次修改仍限于纯数据核心与测试，不涉及 UI 或原生输入。
- 最终日志：`.godot/refactor-phase-1-rework.log`；单组日志：`.godot/refactor-phase-1-rework-{strict,model,codec}.log`；统一验证的逐组日志位于 `.godot/verification/`。
- 返工提交后重新标记 `refactor-p1`；等待验收方复核，未遗留已知运行失败。
