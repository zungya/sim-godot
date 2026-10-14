# object-placement：阶段 2 执行汇报

- 任务 ID：object-placement
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 实现与验证完成，待 Claude Code 验收
- 依据：用户授权执行[计划](../2026-10-14/018-object-placement-plan.md)阶段 2，并处理[阶段 1 验收单](001-object-placement-review.md)的后续注意事项；计划交接提交 `de7ba3deaf696048178c418dae328168a04d7f3c`，验收单提交 `9c7580cbbc3f00502be058e8cab54a7e1b9a95cd`
- Git 基线：收到指令时的 HEAD `9c7580cbbc3f00502be058e8cab54a7e1b9a95cd`
- 实际提交范围：上述基线之后、本报告所在提交。代码、测试、资源、正式文档、交接索引与本报告同提交；实际 head 从本报告引入提交解析，不预填自身 SHA
- 问题 ID：无返工单；对应 AC2.1–AC2.13 与阶段 1 验收单「后续阶段注意」1–3
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | terrain 登记 independent_occupy，默认 true，三种预设都写入 true；requires=kind，Collision 中位于 Priority 后。共用占位规则要求双方勾选且 Layer 位相交；重新勾选冲突会拒绝并恢复控件 | scene_model、node_codec、terrain_occupancy；真实 checkbox 的 headless / native 操作 | 已完成 |
| AC2.2 | 移除 laser 登记，创建菜单与 schema 自动同步；旧文件报 NODE_TYPE 并保留纯文本，把 type 改为 character 可修复；节点 / 导出版本保持 2 / 1 | node_codec 拒绝与修复、project_storage 的真实磁盘破损 / 修复、scene_context 全类型菜单、dump_schema | 已完成 |
| AC2.3 | detection 登记完整属性、默认值、Visibility / Collision 分组和 eventTrigger 引用；不含 Layer / IndependentOccupy，Mask=0，保留 Priority | scene_model、node_codec、project_storage、scene_export 与 object_placement 的默认值 / 控件检查 | 已完成 |
| AC2.4 | detection 复用六个选区工具和绘制登记；拖动只预览，松开一次提交，Esc 取消，隐藏禁用；选区可与 terrain 重叠，按自身颜色 / 不透明度填充并显示高亮 | object_placement 逐一操作六种工具、真实显隐、原生像素检查；原 terrain 套件继续通过 | 已完成 |
| AC2.5 | cell kind 使用两个整数与 Vector2i；jump 登记 start / end / cost，允许同格，范围和整型严格拒绝，网格约束定位到对应字段 | scene_model、node_codec 的分量 / 边界 / 字段行号、scene_export；cell 表单拒绝负数、小数、溢出、网格越界和非法文本 | 已完成 |
| AC2.6 | EditorContext 持有待创建类型、父节点和已点击格子；PlacementTool 接管画布。第一次只记录 S，第二次以一个事务创建并选中；Script 发起先回 2D，网格外忽略，取消无节点或历史 | editor_state；object_placement headless / native 走真实树菜单和两次画布点击，并覆盖 Esc、同工具按钮、选择、地图、Script、编辑、undo / redo、关闭 | 已完成 |
| AC2.7 | jump 使用选择 + 移动；只拖动命中的端点，松开更新一个属性；同格时命中 E，其他格无效果，Esc 和隐藏拒绝操作 | object_placement 的预览身份、单次撤销、同格、空白拖动、取消及父层显隐检查 | 已完成 |
| AC2.8 | CellMarkers 按类型登记 jump 的 S / E；MapScene 绘制标记及选中高亮，同格绘制 S/E；自身或父层隐藏时不提供绘制 / 点选数据 | object_placement 检查可观察的绘制数据、显隐与移动可用性；native 全套通过 | 已完成 |
| AC2.9 | resize_grid 同时裁剪 terrain / detection 的 cells；cell 不裁剪，jump 端点越界拒绝整次事务，失败保持身份和历史 | scene_model、editor_state 的裁剪 / 撤销及端点拒绝用例；node_codec 对端点字段的诊断定位 | 已完成 |
| AC2.10 | SelectTool 通过可见标记数据选择 jump，S / E 均可点选；区域填充不参与点选，其他位置保留既有行为 | object_placement 真实点击 S、E；既有 terrain_editing / terrain_shapes 检查继续通过 | 已完成 |
| AC2.11 | 对象菜单「删除」和非文本焦点的 Delete 共用 node.delete；一个撤销步骤。事务拒绝固定节点，草稿 / 引用拒绝不改模型或历史，并通过 Output 说明原因；引用拒绝日志指出引用它的对象名称 | editor_state、object_placement 的菜单、键盘、文本焦点、固定节点、草稿、引用、冻结对象身份和 Output 检查 | 已完成 |
| AC2.12 | README、scene_format、architecture、development 同步新属性、cell、占位、放置 / 移动 / 点选 / 删除、laser 修复和导出契约 | 文档链接检查、登记 / schema 对照与代码检查 | 已完成 |
| AC2.13 | 新增 object_placement 套件并登记 headless / native runner；含新属性的项目与导出往返完整，未变节点重复保存字节稳定，失败保留身份 / 历史 | 完整回归与最终补充验证通过；最新 47 个套件日志合计 6832 项检查、0 失败；git diff --check 通过 | 已完成 |

## 阶段 1 后续注意事项

| 注意项 | 处理 |
| --- | --- |
| 1：通用路径中的「地形」文案 | CELLS_RANGE 改为「格子」，OCCUPANCY_OVERLAP 改为「对象」，擦除提示改为「当前选区」；terrain 自身登记中的专用提示保留，detection 使用独立的中性提示 |
| 2：edit_cells 简写入口 | 保留 SceneOps.edit_cells 作为固定 cells 属性地址的简写，内部调用 edit_cell_target；实际画布工具使用当前目标。测试 / UIFixture 的现有简写调用无需重复构造地址 |
| 3：测试临时追加 object 登记 | 移除这段登记修改，用真实 terrain / detection 验证重叠、范围、事务裁剪和撤销；追加真实 jump 验证单格边界及拒绝，不再依赖 NodeTypes.props() 返回可写登记表 |

## 实现与范围

- **登记与核心**：NodeTypes 新增 terrain 的 IndependentOccupy、detection 与 jump 的完整属性；TerrainPresets 写入默认占位开关；PropertySpec 增加 cell。CellTarget 根据 cells / cell 派生地址；CellOccupancy 共用登记、requires 和位交集规则。SceneRules 给出 CELL_RANGE / CELLS_RANGE / OCCUPANCY_OVERLAP；SceneOps 提供 place_node、delete_node，SceneTransaction 明确拒绝固定节点删除。
- **状态**：EditorContext.placement 是待创建状态的唯一持有者，canvas_requested / placement_changed 只传递视图意图和变更通知；创建前不分配节点或历史。编辑、撤销 / 重做、选择 / 工具 / 地图变化、关闭等入口取消待创建。新增表单拒绝入口和删除对象组合命令。
- **画布**：新增 PlacementTool、CellMoveTool、CellMarkers 及 move.svg / EIcons 登记；CanvasTools 按目标 kind 提供工具。MapScene 复用区域填充 / 轮廓并绘制 S / E，SelectTool 读取可见标记。现有地图、相机、纹理与常驻工作区生命周期不变。
- **表单与菜单**：InspectorPropertyRow 增加静态 cell 控件，使用两个整数文本框，经 StrictJson / PropertySpec 检查后提交，不截断小数或夹取越界值，另一分量取模型。Inspector 在切换 / 关闭前清除旧绑定，避免焦点退出回调引用旧对象。树中含 cell 属性的类型发起待创建，删除菜单与 Delete 键共用 EditorActions。
- **序列化**：NodeCodec / ProjectStorage / SceneExport 继续按登记自动接入；模拟字段按 sim / requires 导出。未复制类型名单或新增序列化分支；版本保持不变。

camera 的位置、碰撞、帧列表、摄像头绘制和点选仍属于阶段 3。本次未开始阶段 3，也未实现仿真执行语义或帧播放。

## 验证与偏差

环境：macOS，Godot `4.7.2.stable.official.ed1daf0bf`。

最终完整回归命令 `./tools/verify.sh --native` 通过：29 个 headless 套件 5690 项、18 个 native 套件 1140 项，共 6830 项检查、0 失败。随后仅改进删除引用失败的日志文案，加入命名引用者的检查；受影响的 editor_state 与 object_placement 重新验证通过。object_placement 最新为 headless 53 项、native 54 项；按同名套件最新日志汇总为 **47 个套件、6832 项检查、0 失败**。

| 套件 | headless | native | 结果 |
| --- | --- | --- | --- |
| scene_model | 541 | — | 通过 |
| node_codec | 504 | — | 通过 |
| project_storage | 500 | — | 通过 |
| scene_export | 35 | — | 通过 |
| editor_state | 649 | 649 | 通过 |
| object_placement | 53 | 54 | 通过 |
| terrain_occupancy | 16 | 16 | 通过 |
| terrain_editing / terrain_shapes / terrain_inspector | 29 / 18 / 40 | 34 / 18 / 40 | 通过 |
| project | 2820 | — | 通过 |

原套件只按本期实际格式 / 接口变化更新断言；检查数变化包括移除 laser 后对象循环变少，以及移除临时登记测试、增加真实类型和新资源检查。没有通过放宽断言掩盖失败。

以下本地证据位于 `.godot/`，不纳入 Git：

- [最终完整回归输出](../../../.godot/object-placement-phase2/verification.log)
- [删除日志补充验证](../../../.godot/object-placement-phase2/delete-message-final.log)
- [同名套件最新汇总](../../../.godot/object-placement-phase2/verification-summary.txt)
- [套件日志](../../../.godot/verification/)
- [实际 dump_schema 输出](../../../.godot/object-placement-phase2/schema.json)

dump_schema 已核对 node_version=2、export_version=1，jump 使用 cell，terrain 的 IndependentOccupy 默认 true，detection 共 8 项属性且无 laser。project_storage 使用真实非默认 detection / jump 字段、掩码和引用验证往返；不变保存复用全部节点文件并比较字节哈希。清单每次保存生成新 revision 是既有行为，不宣称原始清单跨保存字节不变。

开发中的失败已修复：首次导入暴露生成编辑的语法 / 缩进错误；首次 checkbox 操作用例补齐选择后的布局等待；后补的 Output 断言改用 RichTextLabel.get_parsed_text 读取实际追加内容。报错套件均立即停止，修复后复跑相关检查。原始日志分别保存在 `.godot/phase2-initial.log`、`.godot/phase2-ui-first.log`、`.godot/object-placement-phase2/delete-message-verification.log`。

`git diff --check` 及提交前暂存区检查通过；修改的正式文档链接全部可解析。未运行额外 `--display`，本次没有窗口控制或显示设置变更。

无未解决实现问题或范围偏差。删除 laser 不升版本的授权依据是原计划 P1；本次遵循该已确认决策。

## 交接

请 Claude Code 验收本报告引入提交相对 `9c7580cbbc3f00502be058e8cab54a7e1b9a95cd` 的完整差异，逐项核对 AC2.1–AC2.13 和后续注意事项 1–3。重点检查待创建状态所有权 / 取消路径、同格端点命中、草稿与引用删除拒绝、cell 表单边界、重复保存、schema / 导出及原 terrain 行为。

本报告为实现完成、待独立验收；阶段 2 验收通过后，再按用户授权进入阶段 3。
