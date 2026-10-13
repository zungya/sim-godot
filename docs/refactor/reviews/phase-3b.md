# 阶段 3b 验收

审查范围：`refactor-p3..refactor-p3b`（558c5f9）。验收方本地重跑 `verify.sh`（headless）：26 组全部 PASS，`scene_model` 502 项、`node_codec` 454 项、`project_storage` 510 项、`editor_state` 632 项，其余各组与报告一致。本阶段不修改 UI，原生检查采用实施方报告的结果；验收方之后调整了验证流程（见文末），调整后重跑了 headless 24 组与原生 13 组，全部 PASS。

## 结论：通过，附 1 项小修复

逐条核对了 `phases.md` 阶段 3b 的验收标准，全部满足：

- 废弃符号扫描无结果；`ITEM_TYPES` 只出现在 `node_types.gd`，注册表构建代码没有按类型名的分支。
- terrain 的种类属性已是顶层属性，带 `requires` 与 `sim`；`set_terrain_kind`、`edit_cells`、`resize_grid` 的行为与 design.md 5.3 一致。
- `create`、`decode_scene`、`commit` 交出的节点都已冻结；克隆与事务中的节点可写；撤销 / 重做换回的是原来的冻结对象。
- 规范文本由 `NodeCodec.write` 生成，10,000 格的 terrain 不超过行数上限，往返逐字节一致。
- 读取磁盘文本时缺失属性补默认值并报 `PROPERTY_DEFAULTED`；草稿缺失属性仍报 `MISSING_PROPERTY`；未知属性两种模式都拒绝。
- `CELLS_RANGE`、连续编辑合并、`reveal` 与三个界面意图信号、`load:` 通道的生命周期都按修订实现。
- 阶段 3 验收的 T1–T3 已修复：带草稿的节点不能被移除（三条路径都有测试）；共用资产的两种加载顺序互不影响；`readonly` 属性不能通过文本修改。
- 新代码没有 1.1 节禁止的写法；测试只使用公共 API。

### 已接受的偏差

- `CELLS_RANGE` 只在场景确有 Grid 类型的 `grid` 节点时计算。缺失或类型错误的 grid 已由结构诊断报告，这是解码边界上的依赖处理。
- 撤销 / 重做的封口放在 `CommandHistory` 内部（移出的记录和新的栈顶都封口），`EditorContext` 不再重复封口。
- `NodeCodec.write` 按 JSON 值类型区分对象、数组和标量。这些类型分支只用于输出文本，属于编码边界。
- `READONLY_PROPERTY` 记录错误后仍把节点放入事务。事务因已有错误不会提交，结果正确。

### 需要修复

放在阶段 4 的第一个提交中完成，验收方在检查点 4a 一并检查。

**U1　解码失败时仍然返回补默认值的 warning**

- **复现**：一个场景中，`map` 的文本缺少 `visible`，`grid` 的文本是损坏的 JSON。`decode_scene` 返回 `document == null`、1 条错误，同时还有 1 条 `PROPERTY_DEFAULTED`。验收方已用探针脚本确认。
- **影响**：`load_project` 把它放进 `SceneSnapshot.warnings`。阶段 4 的 controller 会按设计把 warnings 写入 `load:<uid>`，于是一个只有文本的损坏场景会显示「已补默认值」，而实际上没有任何值被补上。
- **修复**：`decode_scene` 有错误时清空 `warnings`。design.md 6.3 已注明。
- **测试**：上面的复现用例，断言 `warnings` 为空。

## 验证流程的调整

应项目负责人要求缩短每次验证的时间。耗时主要在运行方式，不在检查数量：全部 headless 检查顺序运行要 35 秒，原生检查约 2 分半，其中窗口模式切换一组占 1 分钟。

- `tools/verify.sh`：
  - headless 检查并行运行，全量从 35 秒降到约 8 秒；
  - 可以只运行指定的检查：`./tools/verify.sh scene_model editor_state`；
  - `--native` 不再包含窗口模式切换（全屏 / 最大化转场），这组检查改由 `--display` 单独触发；`--native` 全量约 73 秒。
- 删除 `verify_scene_codec.gd` 与 `verify_project_store.gd`。它们测试的旧模块已冻结并将在阶段 4 删除，对应行为由阶段 1、2 的新测试覆盖。
- `phases.md` 通用规则新增两条：验证按需运行；测试保持精简。阶段 4 改写 UI 测试时可以合并重复断言，被合并或删除的覆盖点在报告中列出。

验收方没有运行 `--display`：它与原来的原生 display 检查是同一条命令，只是换了触发开关。

## 下一步

开始阶段 4 的检查点 4a。本次验收对 `design.md`、`phases.md`、`docs/development.md`、`tools/verify.sh` 的修改，两个测试脚本的删除，以及本文件，随阶段 4 的第一个提交一起提交。
