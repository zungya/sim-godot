# 阶段 6：画布工具插件化

## 首个提交：阶段 5 验收修复 Y1–Y6

首个实施提交为 `e914cbf`，先于所有画布工具改动，单独供验收。阶段 5 验收文档及设计修订已在 `7b366e6` 提交。

- Y1：属性行只提交当前有焦点的输入框，vec2 只提交有焦点的分量。真实输入回归覆盖专注模式、Node 页签隐藏 Inspector 后撤销 / 保存，以及可见 Inspector 同帧撤销 / 保存；核对模型对象、历史序号、redo 与磁盘数值不变。
- Y2：float / vec2 步长 0.0001，编辑分量取 `round(v * 10000) / 10000`；percent 步长 1，提交 `round(v) / 100`。保留 X1 的兄弟分量精度检查，新增 2.3 文本、三次箭头后的 1.3 模型 / 编码、未编辑全精度浮点及百分比、7% 提交检查。
- Y3：`EditorContext.reveal` 检查正常文档节点 / 损坏文档原文是否存在，再激活与选择。真实 FileSystem 点击保存后撤销新建的节点文件，选择保持不变；不存在的诊断目标也不激活其他文档。
- Y4：Validation Tree 开启 allow_reselect；真实输入在选择别的树节点后再次点击同一诊断，仍定位节点与行号。
- Y5：保存先检查清单，应用全部草稿，再检查剩余损坏文档。测试覆盖防抖通过但尚未 Apply 的损坏场景，直接点击 Save 整体修复并引用新 revision；原有修复前 / 部分修复失败检查保留。
- Y6：删除 set_document 未使用的 editable 参数；Output / Validation 汇总统计各自范围的全部诊断，列表仍按 severity 过滤；VerifySuite._abort 交给 _finalize 清理临时项目，防止同帧后续写入重新创建目录。

## 首个提交验证

`./tools/verify.sh --native terrain_inspector document_edgecases editor_state` 的受影响套件全部通过；数值用例修正后单独重跑 `terrain_inspector --native`，最终 40 / 40 checks。document_edgecases 48 / 48、editor_state 633 / 633，均 0 failures；`git diff --check` 通过。开发中的失败套件均自行立即退出，未等待 runner 超时。

## 本阶段主体

- 新增 CanvasTool、CanvasTools、SelectTool、TerrainPaintTool、MeasureTool、OffsetTool 六个类及 UID。旧 TerrainCanvasTool 与 UID 一并删除，不保留兼容入口。
- CanvasTools 的单张登记表提供工厂、节点类型范围、默认标记、按钮图标 / 提示和名称。Toolbar 从登记表实例化静态按钮模板，状态栏也读取登记名称；Workspace 只调用 CanvasTools.default_for。新增工具只需子类和登记项，MapView / Toolbar / StatusBar 无需增加分支。
- TerrainPaintTool 持有本次手势的起点、末点、待提交格子和派生预览。六种模式沿用 TerrainRules 的形状计算、增量占位检查；松开时一次 context.edit + SceneOps.edit_cells。冲突取消整笔并提示，空选区擦除预览与“没有预览”分别表达。
- MapView 从 426 行降为 355 行，只保留相机、坐标转换、文档绑定、输入路由、提示和工具托管。没有按工具 ID / terrain 类型分支，没有测量端点、测量 / 偏移手势字段和修改事务。鼠标释放由 _input 在 GUI 路由之前统一转发一次，包括画布外释放；导航先取消工具，Esc、窗口失焦和进入 Script 统一取消。两个显示开关保留，hover_changed 仍只携带格子坐标。
- MapScene 从模型读取已提交测量线；工具预览格子仅用来生成派生几何缓存，叠加绘制调用 tool.draw(scene)。缓存以实际 cells 比较，改名 / 颜色不重建几何；移除独立的预览输入入口。
- 校准窗口持有 MeasureTool / OffsetTool 并绑定结果信号。工具只读 view 的坐标 / 图像范围，不持有文档或写模型；窗口继续通过私有草稿事务写端点 / 偏移，显示开关和表单流程保持原有规则。开发截图工具迁移到工具的结果信号。
- 静态布局保留，工具按钮使用新的 canvas_tool_button.tscn 模板和每个 Toolbar 自己的 ButtonGroup；画布与 Script 的常驻实例、后台 process、BottomDock 独立性未改变。development.md 只同步阶段状态和工具路径。

## 验证

Godot 4.7.2 / macOS / Forward+。最终 `./tools/verify.sh --native` 导入、**25 组 headless、15 组原生全部 PASS**，分别 **5384 / 1007 checks，0 failures**。按这次 runner 的 41 次调用核对日志，无 SCRIPT ERROR / ERROR；`git diff --check` 通过。没有修改窗口控制或显示设置，未运行 --display。

| 套件 | 阶段 5 headless | 阶段 6 headless | 阶段 6 native |
| --- | ---: | ---: | ---: |
| project | 2823 | 2759 | — |
| grid_calibration | 21 | 24 | 27 |
| terrain_editing | 20 | 26 | 31 |
| terrain_shapes | 17 | 18 | 18 |
| terrain_inspector | 35 | 40 | 40 |
| document_edgecases | 42 | 48 | 48 |
| terrain_occupancy | 14 | 14 | 14 |
| node_document_ui | 25 | 25 | 25 |
| editor_state | 633 | 633 | 633 |

其余套件检查数保持阶段 5 的值。project 的减少来自工具栏静态按钮改为登记表生成，原资源扫描未缩小；按钮互斥组的实例隔离、真实按钮输入和大小窗口布局仍验证。

新增工具回归：注册表可用范围与默认 / 保持规则；擦除最后一格的空预览、一次提交与精确撤销；模型编辑与撤销时取消绘制；节点 / 工具 / 文档切换及原生窗口失焦取消且不提交；测量时完整草稿不变、原生叠加层像素、Esc 不写端点、画布外释放夹取到图片范围。原有六种绘制模式、导航优先、占位拒绝、隐藏输入、相机 / 纹理保留和校准测量 / 偏移 / 预览 / 确认检查均保留，以公共 API 和真实输入执行。

最终 runner 日志 `.godot/phase6/final-native.log`，逐组日志 `.godot/verification/`。自动验证没有新增截图；临时项目由 VerifySuite 清理。

## 偏差

- CanvasTool 在设计的基础接口上增加 id、active、preview_active、selection_count 和 leave_canvas。id 由工厂填入；active 供宿主判断手势；preview_active 区分擦空与没有预览；selection_count 让提示栏不读取 terrain 数据；leave_canvas 保留刷子离开 / 重入时不连接外部路径的原有行为。均为工具身份或暂态 / 派生接口，不存用户数据。
- 校准工具共用 contains_image_point 与 MapView 的 image_to_canvas 坐标转换；OffsetTool 通过 preserve_camera 保持原有拖动后手动视图规则。工具不调用 MapView 私有成员。
- 工具按钮保留静态模板与静态容器，按登记表实例化；避免在 tscn、工具名称表与工具工厂三处登记。没有引入运行时加载插件或兼容旧工具的框架。
- 阶段 7 动作 / 快捷键统一、阶段 8 vec2 / color 最短编码和导出、阶段 9 最终文档整理未提前实施。

## 验收自查

- [x] Y1–Y6 先独立提交；Y1–Y5 均有回归，X1 的精度检查保留。
- [x] 六个工具类与注册表实现，旧脚本和 UID 删除；代码 / 场景 / 开发工具中无旧引用。
- [x] MapView 没有 terrain、测量或偏移的业务逻辑；只通过工具接收编辑意图。
- [x] 可用工具、按钮与名称来自注册表，默认工具规则只在 CanvasTools.default_for。
- [x] 工具新增仅需子类及登记项，宿主、按钮和状态栏按接口运行。
- [x] 手势取消、相机优先、画布外释放、整次占位拒绝及校准完整流程通过原生输入。
- [x] 所有 headless / native 套件通过；新增代码与测试无跨模块私有访问，没有模型兜底分支。

## 遗留问题

没有已知阶段 6 阻塞项。提交并标记 `refactor-p6`，等待验收后再进入阶段 7。
