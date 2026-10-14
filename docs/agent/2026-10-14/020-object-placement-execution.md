# object-placement：阶段 1 画布能力通用化执行汇报

- 任务 ID：object-placement
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 实现与验证完成，待 Claude Code 验收
- 依据：用户指令「按 docs/agent/2026-10-14/018-object-placement-plan.md 执行 object-placement 阶段 1」；[已确认计划](018-object-placement-plan.md)，交接时的计划提交为 `de7ba3deaf696048178c418dae328168a04d7f3c`
- Git 基线：收到执行指令时的 HEAD `f7726472195b36b7afd8bf4cdd961b5ce230500f`
- 实际提交范围：上述基线之后、本报告所在提交；代码、测试、正式文档、交接索引与本报告同提交。实际 head 由本报告的引入提交解析，不预填自身 SHA
- 问题 ID：无返工单；本次对应 AC1.1–AC1.8
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1 | CellTarget 是节点 id + 属性名的地址，由登记的 cells kind 派生；EditorContext.cell_target() 提供当前目标。六个选区工具使用 SceneOps.edit_cell_target 提交事务；CanvasTools 根据目标 kind 决定可用性和默认工具，无 terrain 类型名单 | terrain_editing、terrain_shapes；scene_model 的非 terrain、多 cells 属性用例 | 已完成 |
| AC1.2 | 保留 terrain_* 工具 id、按钮组成、默认选择规则、提示文字、历史标签和已选格数。拖动只预览，松开一次提交；取消、隐藏、未加载种类和无变化操作沿用原行为 | 全部 terrain 相关 headless / native 套件通过，原断言仅更新公共接口和指定的诊断 code，未放宽 | 已完成 |
| AC1.3 | CellShapes、CellGeometry 位于 core/cells；形状与轮廓算法保持原实现。TerrainPaintTool 移动并改名为 CellPaintTool；三个移动脚本的 uid 均保留 | project 2771 项检查；旧类名、路径和旧诊断 code 在 editor / tests / tools / 正式 docs 中无残留；uid 与基线逐字节比较 | 已完成 |
| AC1.4 | CellRenderers 按节点类型登记格子集合及提示，terrain 为首个登记者；MapScene 通用绘制填充、选中高亮和轮廓，缓存键为节点 id + 属性名 | 原拓扑与 native 像素检查通过；新增相机、缩放、颜色、不透明度不重建及格子变化重建的对象身份检查 | 已完成 |
| AC1.5 | CellOccupancy 根据 collision_layer 登记及 requires 派生占位者；全场景校验和增量查询共用占位者枚举及位交集 / Layer 计算。诊断改为 OCCUPANCY_OVERLAP，保留 terrain 的原消息和画布拒绝提示 | scene_model、terrain_occupancy、terrain_shapes；新增多个占用者仍按文档顺序提示首个的用例 | 已完成 |
| AC1.6 | SceneRules 范围检查与 SceneOps.resize_grid 遍历全部登记的 cells 属性，裁剪仍在一个事务中完成 | 原 scene_model / editor_state 缩小网格用例通过；新增非 terrain、不同属性名、多属性裁剪 / 撤销及拒绝字段定位用例 | 已完成 |
| AC1.7 | NodeTypes、PropertySpec、NodeCodec、ProjectStorage、SceneExport 及格式版本未改；基线与最终代码生成的节点、项目、导出和 schema 比较无差异 | 22 个节点文本及其他输出共 27 个文件逐字节比较，0 差异；场景 UID 固定，保存 revision 的比较控制方式见下文 | 已完成，随机元数据的比较口径见下文 |
| AC1.8 | 最终代码的完整 headless / native 验证与 diff 检查通过 | `./tools/verify.sh --native`：28 个 headless + 17 个 native 套件，6570 项检查、0 失败；`git diff --check` 与暂存区检查通过 | 已完成 |

## 实现范围

- [core/cells](../../../editor/core/cells/)：CellTarget、CellShapes、CellGeometry、CellOccupancy。目标只保存地址，读取有效模型，不复制用户数据；占位和范围按登记属性识别。
- [SceneOps](../../../editor/core/scene/scene_ops.gd)：新增 edit_cell_target，现有 edit_cells 保留为 cells 地址的兼容入口；resize_grid 裁剪每个 cells 属性。[SceneRules](../../../editor/core/scene/scene_rules.gd) 复用通用规则并定位实际属性字段。
- [EditorContext](../../../editor/state/editor_context.gd)：派生当前格子目标；没有新增会话状态或持久化字段。
- [CellPaintTool](../../../editor/ui/canvas/tools/cell_paint_tool.gd) / [CanvasTools](../../../editor/ui/canvas/tools/canvas_tools.gd)：通过目标操作并按目标 kind 登记。Workspace 与 Toolbar 使用该公共接口；SelectTool 通过目标判断现有空白点击行为。
- [CellRenderers](../../../editor/ui/canvas/cell_renderers.gd) / [MapScene](../../../editor/ui/canvas/map_scene.gd) / [MapView](../../../editor/ui/canvas/map_view.gd)：按类型登记格子集合呈现，保留 terrain 的显示与提示；几何按节点和属性缓存。
- [architecture.md](../../architecture.md)、[development.md](../../development.md)：更新模块、目标派生、绘制登记、缓存与扩展说明；同步本次交接索引。

阶段 1 只提供 cells 目标；单格标记、放置、移动、IndependentOccupy、删除 laser、detection / jump / camera 专用属性与帧选择均留在计划后续阶段。本次未改节点登记、节点文本、项目、导出或 schema 契约，静态场景布局与常驻工作区生命周期保持原样。

### 移动资源

| 原脚本 | 新脚本 | 保留的 uid |
| --- | --- | --- |
| core/terrain/terrain_rules.gd | core/cells/cell_shapes.gd | uid://blih0vd87olcy |
| core/terrain/terrain_geometry.gd | core/cells/cell_geometry.gd | uid://iqkfnn16a42x |
| ui/canvas/tools/terrain_paint_tool.gd | ui/canvas/tools/cell_paint_tool.gd | uid://cc58lqr5ey0pv |

原类名和路径仅保留在冻结的历史计划 / 汇报中；实现、测试、工具和正式文档无旧引用。

## 验证与偏差

运行环境为 macOS，Godot `4.7.2.stable.official.ed1daf0bf`。最终完整命令为：

```sh
./tools/verify.sh --native
git diff --check
git diff --cached --check
```

资源导入通过；28 个 headless 套件全部通过（5501 项），17 个 native 套件全部通过（1069 项），合计 6570 项检查，0 失败。原生验证覆盖真实输入、大小窗口、Script 中 resize、隐藏输入、相机 / 纹理保持和绘制像素；不输出自动截图。未运行额外的 `--display`，本次未改窗口控制或显示设置。

| 重点套件 | headless 检查数 | native 检查数 | 结果 |
| --- | --- | --- | --- |
| scene_model | 513 | — | 通过 |
| editor_state | 633 | 633 | 通过 |
| terrain_editing | 29 | 34 | 通过 |
| terrain_shapes | 18 | 18 | 通过 |
| terrain_occupancy | 14 | 14 | 通过 |
| terrain_panel | 19 | 20 | 通过 |
| terrain_inspector | 40 | 40 | 通过 |
| project | 2771 | — | 通过 |
| node_codec / project_storage / scene_export | 456 / 510 / 32 | — | 通过 |

本地证据（位于 .godot，不纳入 Git）：

- [最终完整命令输出](../../../.godot/object-placement/final-verification.log)
- [45 个套件检查数汇总](../../../.godot/object-placement/verification-summary.txt)
- [套件日志目录](../../../.godot/verification/)
- [格式比较与逐文件 SHA-256](../../../.godot/object-placement/format-comparison.txt)

局部验证中，新增缓存测试首次调用了不存在的 MapView.zoom_by，套件在脚本错误后立即结束；已改用公开的 zoom_step。修复后局部和两次完整 native 验证通过；[首次失败日志](../../../.godot/object-placement/terrain_editing-initial-failure.log) 保留为处理记录。最后一轮完整验证发生在全部代码修改之后。

### 格式比较口径

在改代码前，以 Git 基线生成一次；最终代码再生成一次。探针建立相同场景，含全部现有对象类型、已加载和未加载 terrain、32 位掩码、eventTrigger 引用、显隐、颜色、不透明度及底图偏移，走真实 ProjectStorage 保存 / 读取、SceneExport.save 和 tools/dump_schema.gd。

比较场景使用固定 UID `a13fa4e4-e7d3-4cab-9845-84fb12b186d1`。ProjectStorage 在基线中每次保存也会生成含时间、进程号与计时值的 revision，因此不同进程的原始清单天然不同；仅在比较产物中将清单及目录引用的这一随机 revision 统一为 `format-probe`。正式保存逻辑未修改；节点文本、资产、导出、schema 的字节未经归一化。

22 个节点文件、1 个清单、1 个底图资产、1 个探针源图、1 个导出文件和 1 个 schema 文件，共 27 个文件均相同。关键 SHA-256：

| 输出 | SHA-256 |
| --- | --- |
| 项目清单（统一 revision 后） | d9b9db742b7cb70e492010100199ab5a383ad12e53636f3a4a1d23da99fb2f7d |
| 导出 | 191bec1d9794d0129c62406b993a5c6373bcd4545076def3a559b82c86f0ef16 |
| dump_schema | 4a54dcc1de615e804e088ae0a262a81260917a06019f344b2cee052d8113fc58 |

探针及 baseline / final 产物保存在 `.godot/object-placement/`。AC1.7 的结论是控制既有随机元数据后格式逐字节一致，不宣称两个独立保存进程的原始 revision 相同。

除上述格式比较控制外，无范围偏差或未解决实现问题；未新增 / 删除验证套件，verify.sh 无需调整。

## 交接

请 Claude Code 验收本报告引入提交相对 `f7726472195b36b7afd8bf4cdd961b5ce230500f` 的完整差异，逐项核对 AC1.1–AC1.8，重点检查目标派生、登记边界、多个 cells 属性、占位提示顺序、几何缓存、terrain 行为保持和格式比较口径。

正式结论由 Claude Code 的独立验收单给出。本报告状态为实现完成、待验收；阶段 1 验收通过后，按原计划和用户授权进入后续阶段。
