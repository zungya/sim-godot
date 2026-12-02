# i18n-polish：阶段 2 修复 R3–R4

- 任务 ID：i18n-polish
- 日期：2026-12-02（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：返工完成，待 Claude Code 复审
- 依据：[阶段 2 返工单](003-i18n-polish-phase-2-rework-plan.md)（a7967af）；[原计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 2 执行汇报](002-i18n-polish-phase-2-execution.md)（79ac6c6）；用户只修 R3–R4 的本轮指令。
- Git 基线：a7967af2b088884a9df2208b7084f69455f46e00（开始时 master 工作区干净）。
- 实际范围：R3 诊断构造与回归；R4 使用说明和 AGENTS 的诊断字段说明；不改 N4–N6、不开始阶段 3 / 4、不改计划。
- Git 交付：代码、测试、文档、本报告与索引同一提交；不预填自身 SHA，由报告的引入提交确定实际 head。
- 下一接手者：Claude Code（R3–R4 复审）。

## R3：规范英文 message 与本地化 text 分离

| 入口 | 改动 | zh_CN 回归 |
| --- | --- | --- |
| EditorContext | DRAFT_PENDING 使用英文模板与 id 参数；IMMUTABLE_IDENTITY、SOURCE_CONFLICT、ANALYSIS_READ_ONLY、SIMULATION_RUNNING 使用英文 TextMessage | 通过公开编辑 / 草稿校验 / 只读拒绝入口，逐条断言 message 为精确英文，UiText.render(text) 为中文 |
| ProjectController | 外部变化诊断传英文 TextMessage，位置、文件与 code 不变 | 修改临时项目文件，触发未保存项目的 EXTERNAL_CHANGE，并核对英文 message / 中文 text |
| BasemapCache | 四处错误使用英文 TextMessage；内部转发函数接收 Variant，与 Diagnostic.create 的消息载体一致 | 缺失、哈希不符、逃逸符号链接、尺寸不符四种实际文件情形均覆盖；模型仍合法，IO 错误仍定位到原字段 |
| AnalysisWorker | 启动失败传 `TextMessage.make("Cannot start analysis thread: %s", [error_string(error)])`；目录新增同模板的中文条目 | 注入线程启动失败，核对英文原因和中文呈现；完成标记与线程回收逻辑不变 |

同一构造链排查还发现 6 个表单组件会先翻译、再通过 `input_rejected` / `reject_form` 生成诊断。已将这些拒绝文字保留为英文，到既有显示边界翻译：action_list_editor、behavior_tree_editor、cell_frames_editor、inspector_property_row、logic_parameter_editor、route_editor。不改变 String 信号接口、表单校验、模型提交或用户可见中文。i18n_ui 用真实输入在中文 character 的 Quota 中填写非法整数，核对收到英文 message，状态栏仍显示中文。

`i18n` 增加平衡括号扫描，检查 Diagnostic.create、AnalysisRules.issue 和上述表单拒绝参数（包括跨行 / 嵌套调用），不允许传入 UiText。新增回归后的 i18n 为 **45 checks**。未改语言选择、重启、布局、分析算法、仿真或协议。

## R4：使用说明与实际界面核对

- 英文版删除「Other UI sentences remain Chinese in this stage」及重复解释，明确引用英文编辑器、保留当前中文网页控件与用户数据。
- 两版同步固定登记名称：behaviorTree、Rule / rule、Signal / signalFormatOut、On enemy entry、Send signal、When / Conditions / Actions；设置路径统一为 Run → Simulation port。
- 英文分析参数改为 Risk cost、Response / tick、Time limit / tick、Search strength，强度 Low / Medium / High；中文版对应「风险代价」「响应时间 / tick」「时间上限 / tick」「搜索强度」「低档 / 中 / 高」。
- 按当前源码修正短标签：英文 Bal / Fast / Hide / Weak，中文折 / 快 / 隐藏 / 脆；合并短标签和状态示例也按实际模板与标点生成。
- 通过临时界面探针确认当前页签文字是 Simulation、Analysis、Timeline，播放图标的 tooltip 为 Run / Resume（中文「运行 / 继续」）。指南据此区分页签与操作；不修改 N4 所述的界面混排。
- 两版的带字段日志示例统一为 `Rule "得分" -> "目标": team=blue, score=10, note=`，名称明确作为用户数据；这是当前带字段日志的显示格式，未借文档返工改变日志实现。
- 常见问题按当前模板核对：未启动面板、busy、仿真端口变化的三条 Cannot run / 无法运行原因，以及面板端口占用。子进程 stderr 当前仍是英文，中文版示例保留中文失败前缀加英文 stderr；网页按钮仍按现有中文显示，不提前翻译网页。
- AGENTS.md 的诊断字段列表增加 text，明确 message 固定英文、text 保存消息 id 与参数，由 UiText.render 显示，不把译文写回 message。

### 脚本对照与剩余例外

对照脚本、当前登记表导出与明细均在 `.godot/i18n-polish-phase2-rework/`，不入库（R4 只修改正式文档）：

1. `catalog.gd` 通过当前 NodeTypes、LogicTypes、BehaviorTreePresentation / BehaviorTemplates、AnalysisRules、LocalSettings 的公开登记接口生成 `live-catalog.json`。
2. `check_usage_labels.py` 解析 zh_CN.po、当前登记表、网页 HTML / JS / Python 投影文字，同时检查两份说明的「」与 “”，并核对英文正文剩余汉字。
3. `usage-label-audit.json` 保存每次引用的文件语言、行号、原文、类别及依据，`usage-label-audit.log` 保存结果。

实际结果：**289 处引用，0 项未分类**。111 处为目录文字、54 处为固定登记名 / 术语、8 处为多标签或路径组合、14 处为格式化示例、22 处为当前保留英文的页签、60 处为网页文字、11 处为用户数据、2 处为状态提示片段、7 处为文档用语或空值符号。

| 保留例外 | 内容 | 原因与证据 |
| --- | --- | --- |
| 用户 / 示例数据 | 目标、钥匙开门、到达目标；日志中的得分、字段中的目标点 | 三个引用名称实际存在于提交的 key_door.simscene.json；其他名称是自定义日志 / 字段示例，不能随语言翻译 |
| 当前网页标签 | 开始、附带世界状态（world_state）、结束、重置、关闭、外部程序、提交动作、保存当前记录、打开记录、返回实时、未转发、已过期、转发给外部程序、当前待回复、应用端口、预计被拒 | 共 16 个不同引用，对照当前 gateway/static 与 recording.py；「预计被拒」是投影摘要的固定前缀；网页 i18n 属于阶段 4，本轮不改 |
| 当前页签 | Simulation、Analysis、Timeline | 实际临时界面输出，见 `probe-labels.log`；即使 PO 中有译文，当前页签也仍显示英文，不通过本轮修改 N4 |
| 文档用语 / 标题 / 符号 | 从零到跑通、快、不被发现、指标、复核、— | 分别是阅读顺序、目标概念、小节标题、内核重跑简称与空值符号，不是遗留的编辑器标签 |
| 提示片段 | Please start an analysis / 请开始分析 | 是实际状态模板中的片段，脚本记录对应模板；并非假设存在同名独立按钮 |
| 语言自称与链接标题 | 简体中文、文首语言切换链接「中文」；视野计算、仿真外部协议、角色与行动模型、规则与通道、行为树、地图交互规则、Python 仿真、面板中间件、协议·外部程序与面板、传输性能、场景导出、场景格式等链接标题 | 对应语言自称或被链接的中文技术文档，保留名称不代表英文界面遗留中文 |
| 格式化消息 | 路线合并状态、带端口的失败原因、带字段日志 | 用实际模板与固定示例参数构造；保留当前分隔符，端口和名称为示例值，不修改 N5 |

复现对照：在仓库根目录运行 `python3 .godot/i18n-polish-phase2-rework/check_usage_labels.py`。该脚本同时检查未分类引用和英文正文中的未解释汉字，两项均通过。

## 验证与环境

- 定向：`./tools/verify.sh i18n i18n_ui editor_state document_edgecases analysis_thread_ui basemap_loader` 通过；另复跑新增的中文真实表单回归，i18n_ui 通过。
- 初版新增表单回归误选了只读的 Grid.columns，不能触发输入拒绝；已改为可编辑的 character.Quota，未放宽断言。最终完整验证覆盖修正后的测试。
- 完整：`./tools/verify.sh --native`，日志 `.godot/i18n-polish-phase2-rework/verify-native.log`；pysim **737 passed in 171.95s**，全部 Godot / 原生套件通过，汇总 **127 个 PASS、0 failed suites**，命令退出码 0。
- 运行前确认屏幕未锁定并记录 `screen-session.txt`；不关闭用户的 Godot 编辑器，不打开真实浏览器，不写真实设置。UIFixture 使用临时配置，网关与重启使用替身；网络沿用空闲端口夹具。
- 完整验证开始时记录 13 份已修改源码（含 PO 和测试）的哈希；期间只继续修改 R4 文档与本报告，源码不再改动。真实设置的 SHA256 / mtime 存于 settings-before.json，与 settings-after.json 完全相同。13 份源码哈希也全部相同。
- 未改 pysim、仿真内核、场景模型、协议、Schema、导出或正式测试夹具；不涉及 Python 仿真同步。
- `git diff --check` 通过；不推送。

## 交接

本报告与 R3–R4 改动同提交。请 Claude Code 按 a7967af..报告引入提交复审 R3 的 canonical message / 本地化 text 与 R4 的引用核对。N4–N6 和阶段 3 / 4 不在交付范围；本报告不宣称复审已通过。
