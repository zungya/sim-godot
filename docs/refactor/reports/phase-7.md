# 阶段 7：动作与快捷键、撤销 / 重做入口

## 首个提交：阶段 6 验收小项 Z1–Z4

首个实施提交为 `1dd5e52`，先于动作与快捷键的改动，包含阶段 6 验收文件及其 design.md / phases.md 修订。

- Z1：数值 / vec2 仅对 is_editing() 为真的输入框提交。现有同帧撤销 / 保存用例保留焦点，并检查焦点确实仍在数值框；模型、历史、redo 和磁盘值不变。
- Z2：MeasureTool 只在进行中的测量被取消时发出 canceled，先结束手势再通知窗口；窗口重新计算尚未测量的提示，不恢复旧测量。Esc 回归核对草稿不变及提示恢复。
- Z3：工具登记增加 requires_visible，CanvasTools.is_enabled_for 统一查询可用范围与显隐；Toolbar 不再按工具 id 判断是否禁用。
- Z4：删除只被测试调用的 MapScene.terrain_selection_cell_count，三个套件直接使用 tool.selection_count。

## 首个提交验证

受影响的 terrain_inspector、grid_calibration、terrain_editing、terrain_shapes、terrain_occupancy 全部 headless / native 通过，检查数分别为 40/40、24/27、26/31、18/18、14/14。开发中的失败套件立即退出；一次原生预览失败后补充手势 / 草稿 / 像素定位信息，局部重跑通过。git diff --check 通过。

## 本阶段主体

- Workspace 注册 design.md 8.7 的项目、文档、视图、模式、Script 和工具动作，Application 注册 project.close / app.quit；共 29 个动作，其中 7 个工具动作由 CanvasTools 登记表生成。scene.export 留给阶段 8。
- 项目页保存 / 返回、项目管理页退出、MenuBar、Toolbar、Script 操作按钮、地图页签的新建 / 专注按钮和树的地图删除 / Grid 行列入口都触发同一动作。保存 / 放弃 / 取消流程及保存失败不关闭的约束保留。
- MenuBar 的场景节点 metadata/actions 只登记菜单项与动作 ID 的关系；文字、可用性、勾选和 Shortcut 资源来自动作。MenuBar 禁用 shortcut input，快捷键只由 EditorActions._input 处理；不再在 Script 模式增删 G / C accelerator。窗口模式和尺寸预设继续通过专用信号调用 WindowController。
- 删除 Application._input、Workspace._unhandled_key_input、NodeScriptPanel._on_editor_input 和 WindowController._input。WindowController 的最大化行为变为公共 toggle_maximize，由 view.maximize 动作调用。处理函数扫描只剩 EditorActions / MapView 的 _input，后者保留导航修饰键、Esc 和左键松开。
- Undo / Redo 菜单可用状态由当前文档历史决定；非文本焦点下 Mod+Z / Mod+Shift+Z 撤销 / 重做场景，CodeEdit / LineEdit 保留自己的文本撤销。Script 的 Mod+Enter / Mod+S 使用 text_safe 动作；Canvas 的 G / C / Home 受作用域限制。
- 文档、选择、工具和中心模式变化后刷新动作状态，面板只读取动作可用性与勾选；Workspace 为 178 行。EditorActions 节点常驻 process_mode ALWAYS，让 app.quit 与显示动作在项目管理页仍可用。
- WindowController 在原生切换完成后发出 transition_finished。display 验证等待这个公开事件及目标模式，避免把 macOS 提前报告的请求模式当作动画和恢复边界已经完成。
- 原生夹具在 macOS 通过 AppKit 按 PID 激活当前 Godot 测试进程；失焦检查等待真实焦点取得、转移与手势取消。使用系统 osascript 的 JavaScript / Objective-C 桥，不依赖 System Events / 辅助功能操作，不增加运行时产品依赖。

## 验证

Godot 4.7.2 / macOS / Forward+。最终 `./tools/verify.sh --native --display` **26 组 headless、16 组原生，以及 display 全部 PASS**，分别 **5423 / 1044 / 12 checks，0 failures**。导入加全部套件共 44 次调用，逐项检查本次日志，没有 SCRIPT ERROR / ERROR；git diff --check 通过。

| 套件 | 阶段 6 headless | 阶段 7 headless | 阶段 7 native |
| --- | ---: | ---: | ---: |
| project | 2759 | 2761 | — |
| editor_actions_ui | — | 37 | 37 |
| display | 4 | 4 | 12（--display） |
| editor_state | 633 | 633 | 633 |
| workspace_slice | 45 | 45 | 45 |
| grid_calibration | 24 | 24 | 27 |
| terrain_editing | 26 | 26 | 31 |
| terrain_inspector | 40 | 40 | 40 |

其他套件检查数保持阶段 6 的值。project 的 +2 来自新检查脚本的加载 / 编译；资源扫描未缩小。新增 editor_actions_ui 已加入 headless 与 native 列表，使用公共 API 和真实按键 / 菜单 / 按钮输入。

新增动作检查覆盖：完整动作表；无文档和损坏文档的禁用动作；空历史菜单；真实 Mod+Z / Mod+Shift+Z 和 Undo / Redo 菜单；G / C / Home 及工具栏入口的逐次分派计数；非文本焦点的 Tab；Script 有无文本焦点下的隐藏画布隔离；CodeEdit 文本撤销 / 重做不触发场景历史；Mod+Enter 应用、Mod+S 保存各一次；New Map、Grid Size、Delete Map、Info、Unsaved、Revert、Calibration 及项目创建窗口的模态阻断；项目管理页的全局动作可用性。display 保留原有全屏 / 最大化 / 快速切换 / 边界恢复，新增有文本焦点下的 F10 和项目管理页 F11，均检查分派计数。

开发中的失败套件均立即自行退出。原生等待现在同步实际系统焦点和窗口切换完成事件，没有增加盲等时间或读取私有成员。最终日志 `.godot/phase7/final-native-display.log`，逐组日志 `.godot/verification/`；自动测试未输出截图，临时项目统一清理。

## 偏差

- design.md 8.7 没有给出动作文字的存储接口，但阶段要求菜单文字由动作驱动：add 增加可选 title，并提供 title(id)、shortcut_for(id) 与 key_shortcut 工厂。两个保存菜单统一显示 Save Project，准确反映项目级保存；Script 按钮仍保留原有中文文字。
- has(id) 用于菜单绑定时区分尚未由 Application 注册的关闭 / 退出，以及阶段 8 才加入的导出。查询已注册动作仍直接读取，不增加未知动作的静默默认值或兜底执行。
- triggered(id) 是动作执行的公开分派通知，真实输入测试据此核对“一次按键只执行一次”；不访问动作表私有成员，不靠状态翻转推测分派次数。
- PopupMenu 的单个 item metadata 不属于可保存的场景属性，绑定关系放在 PopupMenu 节点的 metadata/actions，ready 时写入对应菜单项。静态菜单布局与禁用的未实现项保持原有场景定义。
- 确认对话框内部的保存 / 重新读取继续直接调用 controller：全局动作在模态期间被阻断，而且“保存并继续”必须读取实际保存结果。没有用 trigger 的“已分派”布尔值代替保存成功。
- 模态判断保留对 Popup 的排除，让菜单点击能触发动作；所有实际对话框及独立校准窗口均阻断快捷键。阶段 8 导出和最终文档重写未提前实施。

## 验收自查

- [x] 首个提交完成 Z1–Z4，Z1 / Z2 各有回归。
- [x] 表中阶段 7 动作全部注册，条件与 checked 按当前模型 / 会话 / 视图读取。
- [x] 菜单与工具栏由动作驱动，未实现菜单项仍禁用；Undo / Redo 状态随历史更新。
- [x] 唯一快捷键入口为 EditorActions；MapView 只保留画布手势路由。
- [x] Script 隔离、文本撤销、应用 / 保存、模态阻断与逐次计数通过原生输入。
- [x] 没有文档 / 损坏文档的禁用快捷键不执行、不报错。
- [x] 所有 headless / native / display 通过；没有跨模块私有访问，工作区与面板不保存模型副本。

## 遗留问题

没有已知阶段 7 阻塞项。提交并标记 refactor-p7，等待验收后进入阶段 8。
