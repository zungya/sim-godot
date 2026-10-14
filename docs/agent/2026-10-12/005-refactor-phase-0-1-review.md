# 阶段 0、阶段 1 验收

审查范围：`refactor-base..refactor-p0`、`refactor-p0..refactor-p1`。验收方本地重跑 `verify.sh`：24 组全部 PASS，检查数与报告一致。

## 阶段 0：通过

- 基线提交内容完整，`editor/` 无改动；20 组旧检查数一致。
- `project` 组检查数增加，原因是该组扫描全部资源。已接受，并在 `phases.md` 基线说明中注明该组不参与检查数比较。
- `AGENTS.md` 插入的段落缺少引用符号 `>`，文字一致，不需要处理。

## 阶段 1：有条件通过，需返工

新核心整体符合设计：模型、注册表、事务、规则、codec 职责清晰，测试覆盖扎实，没有引入 UI 依赖。以下问题修复后即通过。

### 必须修复

**R1　未知属性键含 `/` 时被静默丢弃（正确性）**

- **复现**：在 terrain 节点的 `properties` 中加入键 `"kind_attributes/wall_preset/opacity": 0.5`。`NodeCodec.parse_node` 返回节点、诊断为 0 条，该键被丢弃。验收方已用探针脚本确认。这违反「未知字段必须拒绝、不得静默丢失」。
- **原因**：`NodeTypes.has_prop` 内部调用 `spec(type, path)`，带有路径语义。
- **修复**：`has_prop(type, name)` 只按顶层属性名精确匹配，路径查询只保留在 `spec()` 中。
- **测试**：顶层未知键含 `/` 时报 `UNKNOWN_PROPERTY`，节点为 null。

**R2　事务写入契约与 `validate()` 的冗余检查（清理）**

- design.md 5.1 已更新：`tx.node(id)` 只读；写入只能通过 `set_value` / `add_node` / `replace_node` / `remove_node`。
- 删除 `SceneTransaction.validate()` 中重复的 id / type / parent 检查，以及 UNKNOWN / MISSING 属性键检查（当前第 84–92 行）。这些条件已分别由 `replace_node` 入口和 `set_value` 保证。
- 删除 `verify_scene_model.gd` 中依赖直接改写克隆体的三项检查：「Writable clone cannot add unregistered property」「Writable clone cannot omit registered property」「Writable clone cannot change identity」。
- `SceneRules.check_scene` 中删除两处不可达分支：
  - 「未注册类型 + `continue`」分支：未注册类型在解析阶段就被拒绝，无法进入文档；
  - 对象 parent 检查中的 `or not doc.has(node.parent)`：缺失的固定节点已由 `MISSING_NODE` 报告。

**R3　面向用户的诊断消息改为中文**

- 范围：`StrictJson`、`PropertySpec`、`NodeCodec`、`SceneRules`、`SceneTransaction` 中所有 `message`。`code` 不变。规则见 design.md 6.4 新增段落。
- `TERRAIN_OVERLAP` 的消息继续包含坐标、Layer 序号和对方名称，措辞参照旧消息：「地形「A」与「B」在坐标 [x,y] 的 Layer n 重叠。」
- 测试中依赖英文消息的断言（例如 `"Layer 32"`）改为对应的中文措辞，或改为检查 code / field。

**R4　`NodeCodec.outline` 的 id 必须是清单键**

- 当前实现用文本中声明的 id 覆盖清单键。损坏文档的草稿、文件路径和选择都按清单键索引，用文本 id 会导致树节点对不上文件。
- 修复：`id` 始终取 `sources` 的键；文本声明的 id 与键不一致时 `ok = false`，`type` / `parent` 置空。design.md 6.3 已更新。
- 测试：声明 id 不一致的文本，outline 返回清单键且 `ok == false`。

**R5　`NodeCodec.field_line` 可能死循环**

- 行号表缺少根路径 `""` 时，循环无法结束。
- 修复：循环条件加入 `not path.is_empty()`，找不到时返回 1。design.md 6.3 已注明。
- 测试：`field_line({}, "properties.x")` 返回 1。

### 可选

**R6**　`PropertySpec._runtime_error` 每次调用都构建类型表，`node_ref` / `asset_path` 检查每次都编译正则。可以改为常量或静态缓存。不影响验收。

### 已接受的偏差

以下偏差已接受，design.md 已同步更新：

- `set_value` 返回 bool。
- 新增 `remove_node`、`grid_size`、`field_line`、`check_error`、`is_registered_type`、`SceneEdit.positions`。
- 结果类作为内部类实现。
- 固定节点按注册顺序，对象按清单顺序。
- `PropertySpec.check` 属于编辑边界上的类型检查，不算禁止的防御写法。

## 返工后验收方式

1. 修复 R1–R5，按 `phases.md` 协作流程在 `docs/refactor/reports/phase-1.md` 末尾追加「返工」一节，并重新打标签 `refactor-p1`。
2. 本次验收对 `design.md`、`phases.md` 的修改以及本文件，随返工一起提交。
3. 验收方复核通过后，再开始阶段 2。

## 复核（`refactor-p1` = 3a5516a）：阶段 1 通过

验收方本地重跑 `verify.sh`：24 组全部 PASS，`strict_json` 61、`scene_model` 369、`node_codec` 381，与返工报告一致。

| 项 | 结论 |
| --- | --- |
| R1 | `has_prop` 只做顶层精确匹配；含 `/` 的未知键报 `UNKNOWN_PROPERTY`，回归测试覆盖 |
| R2 | `validate()` 只剩已记录错误、节点规则和场景规则；两处不可达分支与三项改写克隆体的测试均已删除 |
| R3 | 新核心的用户消息全部为中文（扫描确认），测试断言中文措辞 |
| R4 | `outline` 保留清单键；声明 id 不一致时 `ok = false`，元数据清空 |
| R5 | `field_line` 必然终止，无匹配时返回 1，三种边界有测试 |
| R6 | 类型表改为常量，正则改为静态缓存 |

可以开始阶段 2。
