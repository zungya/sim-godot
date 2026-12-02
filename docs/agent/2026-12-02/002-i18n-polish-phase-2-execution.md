# i18n-polish：阶段 2 界面 i18n 执行汇报

- 任务 ID：i18n-polish
- 日期：2026-12-02（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：执行完成，待 Claude Code 验收
- 依据：[计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 1 验收](001-i18n-polish-phase-1-review.md)（382c370）；用户本轮阶段 2 与 N1–N3 执行指令。
- Git 基线：382c370be686af2ac2633a3fc055afb50997f3dc（master，开始时工作区干净）。
- 交付范围：基线至引入本报告的同一次提交，代码、测试、正式文档、报告与索引一起提交；不预填自身 SHA。
- 下一接手者：Claude Code（独立验收阶段 2、N1–N3）。

## 完成与证据

| AC / N ID | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC-I1 | Application._enter_tree 在子控件启动前读取本机设置并显式选择 en / zh_CN；缺少文件或语言项为 en，不写配置 | i18n 模拟启动前 zh_CN，检查缺失文件与缺失项、原文件字节不变 | 已完成 |
| AC-I2 | Settings 增加固定英文 Interface / Language，两个自称选项立即保存；本进程语言不变，Restart now 复用保存 / 放弃 / 取消流程 | i18n_ui 用真实输入选择语言，重启替身核对 Save / Discard / Cancel；双语覆盖对话框、菜单、Output、Validation、分析、时间链和运行界面 | 已完成 |
| AC-I3 | 英文源文与唯一 zh_CN.po；固定术语和登记标签不翻译，模型值和名称不翻译 | editor 源文件汉字 / CJK 标点扫描，仅 Language 简体中文自称豁免；目录条目非空与格式占位符次序检查；用户名称 Cancel 原样显示 | 已完成 |
| AC-I4 | 双语布局检查；Kind 移至独占整行，英文规则名完整；校准窗口最小尺寸允许 960×600，保留原默认尺寸与内容缩放策略 | i18n_ui 在 1440×900 / 960×600 验证 Settings、新地图、校准、Inspector、分析、运行与项目管理；Kind 的文字实测宽度检查；原有大小窗口套件 | 已完成 |
| AC-I5 | UiText 只在展示边界工作，机器输出保持固定英文；没有修改 pysim、schema 或正式夹具数据 | i18n 逐字节比较 schema、导出、节点、项目指纹、协议、分析结果；真实 Journal 固定时钟比较记录 v2；Godot --language zh_CN 的 CLI 输出；完整真实对拍 | 已完成 |
| AC-I6 | TextMessage 的 id / args 在核心构造，复核失败、warning、时间链交给主线程格式化；Diagnostic 保留规范英文 message 与展示 text | i18n 双语下按步 / 工作线程完整结果字节比较；analysis_thread、analysis_thread_ui 与 analysis_dynamic 回归；核心禁止翻译调用的扫描 | 已完成 |
| AC-I7 | 已同步 i18n、development、architecture、AGENTS、中英文使用说明及英文接口规范 | 正式文档核对，详见下节 | 已完成 |
| AC-G1 | 完整 native / display 验证与 diff 检查 | 128 个 PASS、0 failed suites，git diff --check 通过 | 已完成 |
| N1 | 删除界面翻译尚未接入、remains Chinese、中文 message 供编辑器使用等阶段性说法 | i18n.md、formatinput-interface.en.md、architecture.md 已描述现状 | 已处理 |
| N2 | Kind 从拥挤的 Header 移到单独一行，不截断；目标选项仍使用稳定 id | 双语、两种尺寸，按最长英文规则名实测控件宽度 | 已处理 |
| N3 | kernel_review、Simulation 的界面说明与信号日志、SimulationSession 的等待提示采用英文源文与 ASCII 标点 | 源文件扫描；模拟、信号日志、分析失败说明与对拍测试 | 已处理 |

## 实现边界

- `UiText` 是主线程的 TranslationServer.translate 入口，等价于模板 tr 后格式化；动态参数保持原样。共享 StrictJson / IO / 属性诊断按已有英文模板在显示边界匹配，外部原文不改。正则模板缓存只在主线程使用。
- `TextMessage` 不访问 locale，承载英文 id 与参数，也支持嵌套消息、串接和内核固定英文说明。分析算法、代价、计算顺序、阶段、checkpoint 和线程发布顺序未改；结果增加展示消息数据，保留规范英文原因。
- Application 根关闭自动翻译；静态文字控件显式开启，动态名称、引用、树条目和输入值保留原样。静态登记表先保存英文 id，到呈现时再翻译，避免启动前的系统 locale 污染缓存。
- 链路失败按 SimulationLink 状态选择本地化原因，busy / closed 不直接显示远端任意 message；协议与 CLI 不调用 UiText。Simulation 中改的是界面日志、动作说明与不可用原因的文字，调度、动作、事件数据和对外编码不变。
- 设置只写本机设置文件；重启通过注入的 restart_application 连接正常未保存决定，测试不会实际重启或退出用户编辑器。
- 分析七列继续使用原宽度，破坏列采用短表头 Brk / 破；完整指标与原 tooltip 保留。未执行阶段 3 的页签、主题字号、纯黑底图和强度问号弹窗，也未执行阶段 4 网页 i18n。

## 测试调整

新增 `i18n`、`i18n_ui`，登记默认与原生验证；Journal 探针只放在 tests/helpers，不改变 pysim 包。UIFixture 在实例入树前注入临时 settings_path，可指定语言；滚动定位等待换行布局稳定后再发送真实输入。AnalysisResultWriter 的 Diagnostic 编码补入 text，保证完整比较也覆盖新增展示消息。既有套件只把文字期望切到默认英文，保留行为、数据、对象身份、失败原子性、指标和对拍断言。Settings 的登记断言增加 Interface，不移除原 Run 检查；用户名称和信号数据仍保留中文夹具。

首次完整验证发现批量文字转换误改了 key_door 测试生成器中用户字段的 key，导致两条对拍失败；已恢复整个生成器到基线，并核对 tests/fixtures、tests/pysim_parity 和 pysim 无差异。另把既有断言中的中文 UI 片段和大小写改为实际英文文案。最终验证在所有修复之后重新完整运行，不用首次失败日志作为通过依据。

## 文档核对

- docs/i18n.md：当前语言行为、源文 / PO、模板插值、用户数据保护、共享诊断、线程消息、扩展步骤与测试。
- docs/development.md：界面文字入口、设置 / 重启替身、双语与布局测试，登记标签的英文措辞。
- docs/architecture.md：语言初始化、主线程展示边界、消息载体、自动翻译隔离；删除过时中文登记与中文协议说明。
- AGENTS.md：新增界面 i18n、唯一目录、模板、用户数据和工作线程约定。
- docs/instruction/usage.en.md / usage.zh.md：切换语言、重启保存决定、固定英文标签、分析目标和设置字段；英文版更新编辑器标签引用。网页按钮沿用当前网页显示口径。
- docs/instruction/formatinput-interface.en.md：两种语言与固定英文协议说明，关闭 N1。
- 开发预览使用同一 Application 初始化语言，失败说明也使用英文源文与翻译目录。
- docs/scene_format.md、协议 / 导出 Schema、Python 仿真说明不涉及格式或语义变化，核对后不修改。

## 验证与环境

完整最终运行：`./tools/verify.sh --native --display`，日志 `.godot/i18n-polish-phase2/verify-native-final.log`。Godot headless 套件已通过；pysim **737 passed in 172.70s**，包含真实内部与经面板的对拍；全部原生与 display 套件通过，汇总 **128 个 PASS、0 failed suites**（退出码 0）。`git diff --check` 通过。

对拍摘要：内部生成集 120 张随机 + 35 张固定，经面板的 Godot / Python 各 20 张随机 + 35 张固定，matched / complete 全为 true。摘要位于 `.godot/pysim-parity/results/generated-ykp31f5c/summary.json` 与 `.godot/pysim-gateway-parity/summary.json`；独立的 key_door 导出及最优动作对拍也通过。

新增 i18n 为 21 checks；双语 UI 为 74 checks（headless）/ 66 checks（native，按帧等待的检查次数随驱动不同）。唯一目录包含 1072 条中文翻译。最终验证开始时记录 159 份源码哈希，运行期间只编辑报告和正式文档，源码没有变化。

- Godot 4.7.2.stable.official.ed1daf0bf，macOS / Apple M5；不新增运行依赖。
- 测试前检查 CGSession 已登录、位于控制台且无锁屏标记；未关闭用户 Godot 编辑器（PID 76132）。测试不打开真实浏览器，网关 / 重启使用替身或既有 --no-browser 夹具，网络使用空闲端口。
- `.godot/i18n-polish-phase2/settings-before.json` 与 `settings-after.json` 记录真实设置 SHA256 和 mtime，两者相同；真实 gateway.json 原先不存在，仍不存在。
- pysim/schema.json SHA256：`08467960619eb486a36e1f45d1da3ccd43a1f6cba0c4aca4ce51967cdbb2291f`，与阶段 1 相同。
- 最终复核：159 份源码哈希全部与最终验证开始时相同；pysim、正式夹具、对拍生成器和 Schema 无差异，真实设置及用户编辑器保持不变。
- 本地中间探针、失败及最终日志均放 `.godot/i18n-polish-phase2/`，不入库；没有临时 worktree，没有推送。

## 交接

请 Claude Code 验收 AC-I1–AC-I7、AC-G1 和转入的 N1–N3，重点核对中文分类、动态参数 / 用户数据隔离、线程消息、语言重启流程和紧凑布局。本提交不表示验收已通过；阶段 3、4 未开始。
