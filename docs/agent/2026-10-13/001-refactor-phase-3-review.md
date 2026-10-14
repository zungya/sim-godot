# 阶段 3 验收

审查范围：`refactor-p2..refactor-p3`（b7b1924），其中包括 `bea91cd`（阶段 2 follow-up）。验收方本地重跑 `verify.sh`（headless）：26 组全部 PASS，`editor_state` 316 项、`scene_model` 379 项、`project_storage` 479 项，其余各组与报告一致。本阶段不接入 UI，验收方没有重跑 `--native`。

## 结论：通过，附 3 项修复并入阶段 3b

状态层符合 design.md 第 8 节：

- `edit` 的三种结果（成功、拒绝、无变化）信号数量与顺序正确，拒绝后节点对象与历史不变。
- 修改标记由历史序号与保存点比较得出，撤销到保存点、分叉、新建、删除、重排的结果都正确。
- 多个草稿作为一个事务校验和应用，失败时什么都不应用，成功时是一个撤销步骤。
- 损坏文档只有文本，修复成功后整体替换，失败时磁盘原文与草稿都保留。
- `state/` 中只有 `EditorActions` 判断 `LineEdit` / `TextEdit`，没有其他 `Control` 引用，也没有 1.1 节禁止的写法。
- 测试只使用公共 API 与真实输入事件，覆盖了验收清单的每一条。

### 阶段 2 follow-up

S1–S3 已按要求完成，S4 也已处理：

| 项 | 结论 |
| --- | --- |
| S1 | `ProjectSnapshot.diagnostics` 只含目录与清单级诊断，有回归测试 |
| S2 | 清单提交失败时删除临时清单 |
| S3 | 节点 id 规则只在 `NodeTypes.is_valid_id` 实现，三处调用 |
| S4 | 节点文件读取失败时不再解码，只保留读取诊断 |

### 已接受的偏差

以下偏差已接受，design.md 已同步：

- `CommandHistory.state_id()`：历史被截断过时，栈空返回最早仍可达状态的序号；`clear()` 不重置已分配的序号（8.3）。
- 新增 `EditorContext.move_document`（8.1）。
- 损坏文档的 `validate_drafts` 写入 `scene:<uid>`，与修复失败共用通道（8.1）。
- `open_project` 不清理调用前写入的诊断与底图缓存。相应地，`ProjectController.open` 在读取前先清空全部诊断通道与底图缓存（9.1）。
- 输入测试实例化独立的 `LineEdit` / `TextEdit`。

### 需要修复

以下三项并入阶段 3b（`phases.md` 阶段 3b 范围第 5 条），随该阶段一起验收。

**T1　带草稿的节点被移除后，草稿无法处理，保存永久失败（正确性）**

- **复现**：新建 terrain → 为它写一份草稿 → 撤销新建 → 再做任意一次编辑。验收方已用探针脚本确认：
  - 撤销后节点消失，草稿仍在，选择回到 `map`；
  - 新编辑清空了重做栈，节点无法再恢复；
  - `apply_drafts` 始终返回 `IMMUTABLE_IDENTITY` 与 `SOURCE_CONFLICT`，文档一直是「已修改」，保存流程在应用草稿这一步中止；
  - 这个节点不在文档中，按 8.1 的选择规则选不中它，Script 面板无法绑定，也就无法放弃草稿。唯一的出路是 Revert。
- **原因**：设计没有规定带草稿的节点被移除时怎么办；实现选择了「保留为冲突」，但没有处理它的入口。
- **修复**：带草稿的节点不能被移除（design.md 8.1 已写入）。
  - 提交编辑、撤销、重做如果会让带草稿的节点消失，整个操作被拒绝，诊断为 `DRAFT_PENDING`，文档、历史、草稿都不变；
  - `CommandHistory` 新增 `next_undo()` / `next_redo()`，供 `EditorContext` 在执行前检查（8.3）；
  - 删除 `_draft_transaction` 中 `not session.document.has(id)` 的分支，它不再可达。
- **测试**：把现有的「Deleting a draft-bearing node preserves the draft as a conflict」与「Undo deletion restores the base」两项改为拒绝行为；验收标准见 `phases.md` 阶段 3b。

**T2　`BasemapCache.load` 会删掉其他文档共用的有效纹理**

- **复现**：两篇文档引用同一个资产，第二篇声明了错误的 `size`。先加载第一篇（成功），再加载第二篇：返回 `IMAGE_SIZE`，但缓存中该路径的纹理已被删除，第一篇也失去底图且没有任何诊断。验收方已用探针脚本确认。调换加载顺序则相反：错误的那篇反而拿到纹理。
- **原因**：缓存以资产路径为键，`load` 一开始就 `erase`；而尺寸是否匹配是每篇文档各自的事。
- **修复**（design.md 8.6 已更新）：
  - `texture(doc)` 取代 `texture(path)`：纹理尺寸不等于该文档的 `image.size` 时返回 null；
  - `load` 只在资产本身有问题时移除纹理；`IMAGE_SIZE` 时纹理照常缓存，只返回诊断。

**T3　Basemap 的 `path` / `size` 可以在文本中改成与实际资产不符的值（设计缺口）**

- 旧实现在应用文本时会加载新路径的图片并核对尺寸（`verify_document_edgecases` 有对应覆盖点）。新设计只在读取、修复和创建时调用 `BasemapCache.load`，文本应用不检查，修改后模型与纹理不一致且没有诊断。这是设计的遗漏，不是实现偏差。
- **修复**：`readonly` 属性不能通过节点文本修改。`SceneTransaction.replace_node` 在入口处检查，与身份字段的处理方式相同，报 `READONLY_PROPERTY`；`set_value` 不受限，供创建地图时写入 `path`。design.md 4.1、5.1、6.1 已更新，行为变化记为 B17。

### 不处理

- 损坏文档的磁盘文件读取失败时，首次 `validate_drafts` 会把 `scene:<uid>` 中的 `READ_NODE` 替换为对空文本的 `JSON_SYNTAX`。信息略有损失，但节点定位不变，补上文本即可修复，保持现状。

## 下一步

开始阶段 3b。它同时包含 2026-10-13 设计修订（design.md D6–D9）的返工和上面的 T1–T3；本次验收对 `design.md`、`phases.md` 的修改以及本文件，随阶段 3b 一起提交。
