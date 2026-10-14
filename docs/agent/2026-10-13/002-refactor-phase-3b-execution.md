# 阶段 3b：设计修订返工（核心与状态层）

## 完成内容

- 阅读并归档 `reviews/phase-3.md`，连同验收方修改的 `design.md`、`phases.md` 一起提交。阶段 3 评审的 T1–T3 全部落实，本阶段同时对齐 D6–D9 在 core / state 中的要求。
- 注册表与属性：对象登记表的每条记录包含 parent 和完整属性列表；共用 name / visible 由辅助函数生成，构建代码没有按类型名分支。新增 `item_parent`，其他模块只调用查询 API。删除属性路径语法，terrain 的八个种类属性改为顶层字段；添加 `requires` / `sim`，按设计登记依赖、显示属性和模拟属性。
- 节点冻结：删除 `SceneNode.value`，新增 `freeze`，按属性 kind 冻结容器。create、整场景 decode 和事务 commit 的节点都冻结 props / cells；clone 和未提交事务中的副本可写。编辑与撤销记录共享这些冻结节点，撤销 / 重做恢复原对象。
- 事务与规则：set_value 按顶层名称查属性；replace_node 在入口拒绝身份与 readonly 属性变化。去掉种类副本及其规则 / 引用遍历；添加每个 terrain 一条的 `CELLS_RANGE`，消息含越界格子数。占位检查直接读取顶层 collision_layer，原有第 32 位、隐藏、Mask、Priority、不透明度及未加载种类的覆盖保留。
- 地形操作：加载 / 切换种类写入全部预设值，卸载保留属性与格子；删除种类属性专用 setter。edit_cells 按集合操作增删坐标，由候选文档的场景规则拒绝越界格子。resize_grid 在同一事务中裁掉所有 terrain 的范围外格子，包括未加载种类；一次撤销恢复网格尺寸和全部格子。
- 文本与存储：新增 `NodeCodec.write`，数字数组一行、其他数组逐元素一行、空容器紧凑、tab 缩进、末尾一个换行，标量保留浮点类型。decode_scene 使用 fill_missing 模式，缺失属性补注册表默认值，每处独立 `PROPERTY_DEFAULTED` warning；正常草稿仍拒绝缺失字段。warnings 独立汇总到 `SceneSnapshot.warnings`，不混入错误。项目清单的输出与存储布局保持原实现。
- 状态层：open_project 保留调用方的 saved_state；修复写入 `load:<uid>` warnings；mark_saved 清除全部 load 通道并最后发出一次 project_saved；删除文档也清除它的 load 通道。新增 reveal 和 source_requested / output_requested / project_saved 意图接口。output_requested 按范围只声明，发出方留给阶段 4 controller。
- 连续编辑合并：SceneEdit 保留最早 before 和最新 after；CommandHistory 支持 merge_key、每次合并仍分配新序号、seal、next_undo / next_redo。状态层提供 merge_key 参数，并在选择、激活、工具、历史旅行、草稿应用和保存边界封口；每次实际编辑仍通知观察者。
- T1：提交前在叠加视图检查带草稿节点的删除；撤销 / 重做前检查下一条记录。拒绝时返回 `DRAFT_PENDING`，rejection / notice 各一次，文档、历史和草稿不变。检查在 commit 前完成，不消耗文档 revision；去掉不再可达的「草稿节点已经不存在」分支。
- T2：缓存入口改为 texture(doc)，按该文档的声明尺寸决定是否返回纹理。IMAGE_SIZE 保留实际纹理，只有资产本身的 IO / 哈希 / 解码问题才清缓存；正确与错误尺寸文档共用资产时互不串扰。
- T3：正常文本不能修改 Basemap path / size，返回 READONLY_PROPERTY；set_value 仍允许创建流程写入它们。
- 改写并补充五组 core / state 测试；没有改 UI、旧 controller、旧 codec / store、静态场景或 TerrainPresets.attributes，也没有实现导出。

## 偏差

- 没有新增兼容路径、迁移框架或阶段外功能。v2 的尚未接入应用实现按本次修订对齐；运行中的旧 UI 仍使用原来的 v1 实现。
- 新增范围规则只在场景确有 Grid 类型节点时计算尺寸；缺失 / 错误类型的 grid 已产生结构诊断，不能继续访问不存在的维度。这是场景校验边界的依赖处理，不是给模型补值，已有回归覆盖。
- undo / redo 的封口放在 CommandHistory 内执行，既封住移出的记录，也封住新的栈顶，状态层不再重复封口。被 DRAFT_PENDING 拒绝时不会进入该操作，历史保持原状。
- NodeCodec 输出器按 JSON 值类型区分对象、数组和标量，并识别纯数字数组；这些类型分支只用于文本格式输出，没有重新检查运行时模型字段。

## 验证

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh --native
```

导入、**26 组 headless、14 组原生全部 PASS**。headless **6632 checks**，原生 **1407 checks**，均为 **0 failures**；本轮逐组日志无 `SCRIPT ERROR:` / `ERROR:`。

| headless 组 | 阶段 3 | 阶段 3b | 结果 |
| --- | ---: | ---: | --- |
| headless | 38 | 38 | PASS |
| project | 3167 | 3167 | PASS |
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
| scene_model | 379 | 502 | PASS |
| node_codec | 381 | 454 | PASS |
| project_storage | 479 | 510 | PASS |
| editor_state | 316 | 632 | PASS |

| 原生组 | 阶段 3 | 阶段 3b | 结果 |
| --- | ---: | ---: | --- |
| grid_calibration | 92 | 92 | PASS |
| grid_window_layout | 46 | 46 | PASS |
| map_tabs | 39 | 39 | PASS |
| scene_layers | 48 | 48 | PASS |
| scene_context | 181 | 181 | PASS |
| terrain_panel | 37 | 37 | PASS |
| terrain_editing | 64 | 64 | PASS |
| terrain_shapes | 39 | 39 | PASS |
| terrain_inspector | 75 | 75 | PASS |
| terrain_occupancy | 44 | 44 | PASS |
| node_document_ui | 56 | 56 | PASS |
| scene_documents | 38 | 38 | PASS |
| display | 16 | 16 | PASS |
| editor_state | 316 | 632 | PASS |

- 原有 21 组 UI / 集成检查及 13 组旧原生检查的数量和覆盖不变。五组 core / state 检查按 B12–B18 改写旧断言，并增加本阶段要求；StrictJson 的嵌套路径样例改用普通 metadata，61 项数量不变。project 资源检查仍为 3167。
- 新覆盖：逐属性默认值与注册表依赖 / sim、冻结与克隆隔离、精确对象恢复、加载 / 切换 / 卸载种类的深度往返、多地形同时裁剪、网格缺失时结构诊断、越界计数及边界格子。
- 规范文本：嵌套值与转义往返、数值数组 / 空容器 / 浮点格式、10,000 格行数上限、重复编码字节一致；所有节点类型的深度往返继续覆盖。
- 默认值读取：严格草稿缺失错误、fill 模式 warning、默认容器不共享、未知属性两模式都拒绝、文件 / 节点 / 字段 / 行号定位；实际存储读取 → 保存 → 重新读取，验证 warning 消失、文本规范化、只为规范化节点创建新文件。
- 状态：-1 保存点保留、load warning 的读取 / 修复 / 保存 / 删除生命周期、project_saved 时机、reveal 的激活 / 选择 / 行定位顺序。255 次连续编辑一条撤销记录、序号仍递增、每次信号都发；旧历史没有被挤掉，所有封口边界及保存后撤销回到干净保存点均验证。
- T1 回归：撤销新建、直接删除、删除重做被草稿阻断，拒绝后节点、两个历史栈、草稿和选择不变；放弃后同一次操作可完成。T2 覆盖正确 / 错误尺寸两种加载顺序；T3 覆盖 path / size 草稿拒绝，以及创建用 set_value 的可写与撤销。
- `git diff --check` 通过。要求的废弃符号扫描无结果；ITEM_TYPES 只在 node_types.gd 中出现。新 core / state 没有跨模块私有调用、模型 `.get` 默认值、UI 生命周期守卫或 UI 类型引用；属性 / JSON 类型检查限于相应边界，序列化分支理由如上。
- 总日志：`.godot/refactor-phase-3b.log`；单组开发检查：`.godot/refactor-phase-3b-*.log`；最终各组日志：`.godot/verification/`。测试项目与资产由 VerifySuite 的临时目录统一清理。

## 验收自查

- [x] 废弃符号清理、登记表唯一入口、无按类型名的构建分支。
- [x] 数字数组一行、空容器紧凑、浮点类型保留、10,000 格行数上限、全类型文本深度往返及字节稳定。
- [x] 读取缺失属性补默认值并分别定位 warning；严格草稿仍报缺失；未知属性始终拒绝。
- [x] load_project 正常文档与独立 warnings；保存重读 warning 消失，磁盘文本等于规范文本。
- [x] create / decode / commit 冻结 props / cells；clone / 事务可写；撤销 / 重做恢复同一冻结对象。
- [x] 种类加载 / 切换覆盖预设，卸载保留原值与格子，撤销 / 重做深度相等。
- [x] 缩小网格裁剪所有 terrain，单次撤销同时恢复维度和格子；非法候选格子、仅缩小 Grid 的草稿报 CELLS_RANGE。
- [x] TERRAIN_OVERLAP 的第 32 位、未加载种类、Mask / Priority / 隐藏、不透明度及双节点诊断覆盖保留。
- [x] 保存点保留、load 通道生命周期、project_saved 与 reveal 顺序符合修订。
- [x] 连续 255 次编辑合并一步且每次发信号，前序历史保留，封口与保存点行为正确。
- [x] T1：所有移除路径保护草稿；拒绝不修改；放弃后相同操作成功。
- [x] T2：共用资产的两种加载顺序中，正确尺寸文档有纹理，错误尺寸文档无纹理并报 IMAGE_SIZE。
- [x] T3：readonly 文本修改拒绝，创建入口 set_value 可写。
- [x] 新代码符合边界校验 / 内部信任；旧 UI 与旧测试保持运行，全部验证通过。

## 遗留问题

- 没有已知验证失败。应用接入仍属于阶段 4，导出属于阶段 8。
- 标签 `refactor-p3b`；审查范围 `git diff refactor-p3..refactor-p3b`。本提交包含验收方的设计修订和阶段 3 审查记录；阶段 3b 通过后再进入检查点 4a。

## 阶段 4 首次提交：U1 返工

- `decode_scene` 的解析失败与场景约束失败两条路径均清空 warnings，损坏场景不会提示“已补默认值”。
- 增加缺少 map.visible 与损坏 Grid JSON / 错误 Grid 类型组合的回归，覆盖两个错误返回位置。
- `./tools/verify.sh node_codec`：456 checks，0 failures；`git diff --check` 通过。
