# object-placement：阶段 1 验收

- 任务 ID：object-placement
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：[计划](../2026-10-14/018-object-placement-plan.md)（交接时的提交 de7ba3d）；[Codex 阶段 1 执行汇报](../2026-10-14/020-object-placement-execution.md)
- Git 基线：f7726472195b36b7afd8bf4cdd961b5ce230500f
- 审查目标：110c24b9ccae954f9562348a134dfae5b19c8ff0
- 下一接手者：用户（向 Codex 下达阶段 2 执行指令）

## 审查范围

f772647..110c24b 的 29 个文件：

- core/cells 的四个模块，其中三个由原 terrain 脚本移动改名。
- SceneOps、SceneRules、EditorContext。
- 画布与工具：CellRenderers、MapScene、MapView、CanvasTool、CanvasTools、CellPaintTool、SelectTool。
- 面板与组装：ToolbarPanel、Workspace。
- 三个测试套件。
- 文档：architecture.md、development.md、交接索引和执行汇报。

逐个文件阅读差异，并与基线行为逐条对照。

## 结论

通过。AC1.1–AC1.8 全部满足。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | CellTarget（节点 id + 属性名）由 cells kind 派生，EditorContext.cell_target() 提供当前目标；CanvasTools 按目标 kind 登记工具，代码中不再有 terrain 类型名单；选区工具经 SceneOps.edit_cell_target 提交 |
| AC1.2 | 与基线逐条对照：工具栏组成、默认工具规则、提示文字（空闲 / 隐藏 / 未加载）、历史标签「绘制地形」、「已选 N 格」、选择工具点击空白选中 grid 的条件都与原来等价；terrain 相关套件的断言只做改名和接口替换，未放宽 |
| AC1.3 | CellShapes、CellGeometry、CellPaintTool 由原脚本移动改名，三个 `.gd.uid` 原样保留；editor、tests、tools 和正式文档中没有旧类名、旧路径或 TERRAIN_OVERLAP |
| AC1.4 | CellRenderers 按类型登记，MapScene 通用绘制填充、选中高亮和轮廓；几何缓存键为节点 id + 属性名，只按格子内容失效；terrain_editing 新增检查：相机、缩放、颜色 / 不透明度变化不重建几何，格子变化时重建 |
| AC1.5 | CellOccupancy 的占位者枚举和位交集计算由 SceneRules 全场景校验与工具增量检查共用；诊断顺序和首个占用者的选择与基线一致；code 为 OCCUPANCY_OVERLAP，画布拒绝提示随之更新 |
| AC1.6 | SceneRules 的范围检查和 resize_grid 遍历所有 cells 属性；scene_model 临时扩展一个非 terrain 类型，验证多属性的冲突、范围拒绝的字段定位、编辑及裁剪的撤销 |
| AC1.7 | NodeTypes、PropertySpec、NodeCodec、ProjectStorage、SceneExport 和 tools 在本次提交中没有改动，格式不变由结构保证。另在基线副本和 head 分别运行 dump_schema，输出逐字节一致（SHA-256 `4a54dcc1…`），与汇报相同 |
| AC1.8 | 见「验收证据」 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 110c24b）：28 个 headless 套件 5501 项、17 个 native 套件 1069 项，共 6570 项检查全部通过；本次日志中没有 SCRIPT ERROR / ERROR。数字与汇报一致。
- dump_schema 的基线 / head 比较：见 AC1.7。
- 已查看汇报的格式比较证据 `.godot/object-placement/format-comparison.txt`：27 个文件 0 差异。比较口径是固定 UID、统一随机的保存 revision，合理。
- 本审查提交的 `git diff --check` 通过。

## 后续阶段注意（非阻塞）

1. 通用路径里仍有面向用户的「地形」字样：CELLS_RANGE 消息「%d 个地形格子超出当前网格范围」、OCCUPANCY_OVERLAP 消息「地形「…」与「…」…重叠」，以及选区工具提示「擦除 · 左键拖动移除当前 terrain 的单元格」。阶段 1 只有 terrain 用到这些路径，结果正确；阶段 2 加入 detection、阶段 3 加入 camera 后，这些文字要改成对应的对象类型或中性说法。
2. SceneOps.edit_cells 现在只被测试和 UIFixture 调用。阶段 2 可以让测试改用 edit_cell_target 后删除它，也可以保留为 cells 属性的简写，由执行者决定。
3. scene_model 的新用例临时向 object 类型的登记数组追加属性，依赖 NodeTypes.props() 返回登记表本身。用例结束时恢复，套件又是单独进程，不影响其他套件。阶段 2 有了真实的 detection 后，可以改用真实类型验证。
