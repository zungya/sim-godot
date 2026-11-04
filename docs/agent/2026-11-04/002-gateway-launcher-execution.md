# gateway-launcher：设置窗口与一键启动监控面板执行汇报

- 任务 ID：gateway-launcher
- 日期：2026-11-04（Asia/Singapore）
- 内容作者：Claude Code（执行会话）
- 当前角色：执行者（用户 2026-11-04 指定由 Claude Code 代替 Codex 执行）
- 状态：实现与验证完成，待 Claude Code 审查会话独立验收
- 依据：用户 2026-11-04 的执行指令；[计划](001-gateway-launcher-plan.md)（计划提交 34f779a，按其「执行者须知」执行，计划未修改）。
- Git 基线：34f779aada5ba5f53f45f68b09ccec6456455566
- 审查目标：代码、测试、正式文档、代理索引与本汇报同一提交；实际 head 由本文件的引入提交解析（`git log -1 --format=%H -- docs/agent/2026-11-04/002-gateway-launcher-execution.md`），审查范围为基线到该提交。
- 下一接手者：Claude Code 审查会话，验收 AC1–AC7，并按计划「交接 · 审查」做真实操作。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | 菜单栏「结束」后新增「监控面板」按钮，Run 菜单新增同名项，两者触发 `gateway.open`。[GatewayController](../../../editor/controllers/gateway_controller.gd) 空闲时以 `<uv> run --project <仓库>/pysim python -m pysim.gateway --godot <外部端口> --listen 5578 --panel 8765` 启动；stdout 就绪行经 StrictJson 校验（type=ready、整数 port、`http://127.0.0.1:` 开头的 panel）后用系统浏览器打开 panel，Output 记录「监控面板已启动：外部程序连 127.0.0.1:5578，面板 http://127.0.0.1:8765/」。已就绪时再点只打开浏览器 | gateway_launcher_ui：替身下核对完整命令、STARTING 时按钮禁用、就绪后只打开一次面板地址、再点不再启动、Run 菜单项触发同一动作；真实 uv 在空闲端口启动并就绪，浏览器替身收到就绪行中的地址 | 已完成，待审查者真实操作 |
| AC2 | 未设置 uv、路径失效（启动前用同一 `check_program` 复查）时 Output 报原因并经 `settings_requested` 打开设置的「运行」分类；就绪前退出时 Output 显示中间件 stderr（含端口）与退出码；就绪行无法识别或 panel 不是本机地址时停止该进程。都不打开浏览器，按钮回到可用 | gateway_launcher_ui：未设置、已消失的路径、外部端口 / 面板端口被占（stderr 原文）、无输出退出、非 JSON 就绪行、`file://` 地址，逐项核对 Output 原因、Output 页签显示、无浏览器调用、按钮可用、设置窗口只在 uv 问题时打开 | 已完成，待审查者占用端口实测 |
| AC3 | 「停止监控面板」向 uv 发送 SIGTERM（[ChildProcess](../../../editor/core/process/child_process.gd).terminate），uv 转给 Python 后以 0 退出；Workspace 在项目关闭时停止；控制器离开场景树（退出编辑器）时停止并最多等待 3 秒；就绪后意外退出时 Output 显示 stderr 与退出码、运行页签提示清除、按钮恢复 | gateway_launcher_ui：替身覆盖停止、停止中两个动作都不可用、关闭项目停止、意外退出提示；真实 uv：停止后 `pgrep -f "pysim.gateway --godot … --listen … --panel …"` 为空且两个端口可重新监听；重新启动后释放整个应用（与退出相同的离开场景树），同样没有残留进程和端口 | 已完成，待审查者用进程列表核对 |
| AC4 | 中间件就绪后「运行」页签显示同一提示（SimulationPanel 新增 Gateway 标签，由 Workspace 转发）；直连 5577 的流程未改 | gateway_launcher_ui：运行中页签可见提示；真实 uv：编辑器以 formatInput 场景运行，TCP 客户端连中间件外部端口收到与 `SceneExport.encode` 一致的 hello，编辑器显示已连接，面板 `/api/state` 出现 source 为 Godot 该端口、协议版本一致的会话。sim_interface_ui 等直连套件全部通过 | 自动部分已完成，待审查者按演示剧本真实操作 |
| AC5 | 新建 [SettingsWindow](../../../editor/ui/settings/settings_window.gd)（Application 静态持有一个实例）：Project 菜单「设置…」、Mod+,（`app.settings`，文本框焦点下也可用）、项目管理页「设置」打开同一窗口。左侧分类、右侧设置行；Enter、失焦、关闭窗口或文件选择即保存到 `user://settings.cfg`（按分类分节），非法输入拒绝、恢复原值并在行下说明；运行中外部端口只读并显示原因，context 同样拒绝写入；uv 路径可输入或用文件选择器，保存前运行 `--version` 校验 | settings_ui：三个入口与同一实例、端口六种非法输入与合法 / 失焦 / 关闭窗口保存、uv 路径相对 / 不存在 / 文件夹 / 不可执行 / 非 uv / 非零退出 / 无输出 / 超时八种拒绝、真实 uv 输入与文件选择器保存、清空为未设置、重开读取、项目文件与导出不含设置、运行锁定与结束解锁、无项目时修改、两种窗口尺寸、测试前后真实 `user://settings.cfg` 不变 | 已完成，待审查者实测 |
| AC6 | 分类与设置项只登记在 [LocalSettings](../../../editor/core/settings/local_settings.gd).CATEGORIES（[SettingSpec](../../../editor/core/settings/setting_spec.gd) 描述 kind / 默认值 / 标签 / 说明 / 运行锁定），窗口和行按登记生成。Run 菜单「外部端口设置…」改为「运行设置…」并定位「运行」分类。删除 `simulation_port_dialog.gd/.tscn`、`simulation_preferences.gd` 及其 uid，不再读取 `user://simulation.cfg`；README 写明之前改过的端口需重填 | settings_ui：窗口分类 / 行与登记一致；测试中临时登记第二个分类，新窗口无需改动即出现该分类与行，真实点击切换分类；Run 菜单「运行设置…」打开「运行」分类；工作区不再有端口对话框、资源已删除。代码中已无 SimulationPreferences / SimulationPortDialog / simulation.cfg 引用 | 已完成 |
| AC7 | `tools/verify.sh` 登记 settings_ui、gateway_launcher_ui（含 native）；README、python_sim、development、architecture、sim_protocol、roadmap 同步；不涉及仿真语义、导出、schema、协议或观测，pysim 未改 | `./tools/verify.sh --native` 结果见下节；`git diff --check` 通过 | 已完成 |

## 实现说明

- **分层：** core 新增 `settings/`（登记、表单 / 文件边界校验、ConfigFile 读写）与 `process/`（非阻塞管道子进程、SIGTERM 停止、带超时的一次性运行）。state 的 EditorContext 持有 `settings`，提供 `load_settings` / `set_setting` / `setting_lock` 与 `settings_changed`；`simulation_port` 仍是下一次运行的监听端口，跟随设置，其他套件沿用设为 0 取临时端口的做法。controllers 新增 GatewayController，只依赖 context 与 core，不引用面板。UI 的设置窗口不复制设置值。
- **为什么用 SIGTERM：** 探针确认 Godot 的 `OS.kill` 对 uv 发 SIGKILL，Python 子进程会被留下并继续监听外部端口；`kill -TERM` 由 uv 转给 Python，约 0.5 秒以 0 退出且端口释放。同一探针确认编辑器的 5577 监听套接字不会被子进程继承。Windows 上 terminate 退回 `OS.kill`，本机未验证。
- **常驻处理：** 项目管理页会把整个项目区域设为 PROCESS_MODE_DISABLED。GatewayController 节点设为 ALWAYS，关闭项目时发出的停止才能在管理页完成并回收进程（测试曾因此停在 STOPPING）。
- **测试替身：** `spawn` 与 `open_url` 是可替换的 Callable；`tests/helpers/fake_child_process.gd` 由测试写入 stdout / stderr、决定退出。自动测试不打开真实浏览器。

## 验证与偏差

- **完整验证：** 最终代码上运行 `./tools/verify.sh --native`，退出 0，0 个失败套件。63 个 headless 套件共 9,275 项检查，39 个 native 套件共 2,077 项检查，671 项 Python 测试（335.01 秒）。真实内核对拍 120 个随机 + 35 个定点会话、310 回合、13,970 条消息；网关 Godot / Python 来源各 20 + 35 个会话、110 回合、4,150 条消息，全部完整且字节一致。在此之前另有一次完整 `--native` 运行也全部通过；之后只改了设置行 / 窗口的焦点提交、控制器的单实例守卫与退出等待写法，以及测试与文档，所以重跑了全套。
- **新增与改写套件：** settings_ui 47 项、gateway_launcher_ui 32 项、sim_interface_ui 42 项，headless 与 native 都通过。gateway_launcher_ui 的真实启动部分在本机实际运行 `/opt/homebrew/bin/uv`（uv 0.11.5）；运行结束后 `pgrep -fl pysim.gateway` 没有残留进程。
- **探针（`.godot/probes/`，不入库）：**
  - `OS.kill` 会留下仍在监听外部端口的 Python 子进程；`kill -TERM` 约 524 ms 后 uv 以 0 退出，没有残留，端口释放。
  - 编辑器监听中的 5577 套接字不会被子进程继承。
  - 端口被占时中间件以 1 退出，stderr 为中文原因。
- **人工截图（`.godot/previews/`，不入库）：** 设置窗口的拒绝与保存状态、菜单栏按钮与「运行」页签提示、项目管理页「设置」按钮，均按预期显示。
- **其他检查：** `git diff --check` 通过；变更 Markdown 中 254 处本地链接与锚点有效。
- **未运行：**
  - `--display`：没有窗口模式 / 显示设置改动。
  - torch 测试：不涉及策略输入。
  - 真实浏览器与 5578 / 8765 默认端口的手工联动：留给审查者按计划实测。自动测试与截图都用浏览器替身，不弹出浏览器。

### 与计划的差异（均未改变需求或格式契约）

1. **退出时的停止位置：** 计划写「Workspace 在关闭项目或退出时停止中间件」。关闭项目由 Workspace 的 `_project_changed` 调用 stop；退出由 GatewayController 自身的 `_exit_tree` 发出停止并最多等待 3 秒（同时覆盖 quit 与释放应用）。
2. **外部端口改动提示（计划未写的小补充）：** 中间件运行中修改外部端口时，Output 给出 warning：中间件仍转发到原端口，重新启动后改用新端口。没有锁定或自动重启。是否改为锁定 / 自动重启由 PM 决定。
3. **uv 校验细节：** `--version` 设 5 秒超时，超时的程序被结束并拒绝（避免误选会挂起的程序卡住编辑器）。清空 uv 路径视为「未设置」并保存。
4. **设置文件的边界处理：** 读取时只查类型与范围，无效或未登记的项逐条在 Output 报告并使用默认值；写入只改一项、保留文件中其他项；文件无法解析时拒绝写入，不覆盖。最后一条没有自动测试：ConfigFile 解析失败时引擎会打印 ERROR，会让套件和 verify.sh 判失败。
5. **窗口形式：** 设置窗口为非模态独立窗口（不阻断全局动作），打开时居中、保留尺寸。

## 交接

- Git 基线 34f779a；代码、测试、文档、代理索引与本汇报同一提交，不预填自身 SHA。
- 新增：`editor/core/settings/`、`editor/core/process/`、`editor/controllers/gateway_controller.gd`、`editor/ui/settings/`、`tests/verify_settings_ui.gd`、`tests/verify_gateway_launcher_ui.gd`、`tests/helpers/fake_child_process.gd`（及 uid）。删除：`editor/core/sim/simulation_preferences.gd`、`editor/ui/workspace/simulation_port_dialog.gd/.tscn`（及 uid）。修改：Application / Workspace / EditorContext / 菜单栏 / 运行页签 / 项目管理页、`tests/verify_sim_interface_ui.gd`、`tools/verify.sh` 与文档。
- 请审查会话验收 AC1–AC7，并按计划「交接 · 审查」用真实点击打开设置、选择 uv 路径、启动中间件，确认浏览器打开、面板显示经 5578 的会话，停止后用进程列表核对；另请对差异 2 给出保留或交 PM 的意见。
- 未推送。
