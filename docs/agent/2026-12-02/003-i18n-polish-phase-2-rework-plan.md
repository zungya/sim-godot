# i18n-polish：阶段 2 审查与返工计划

- 任务 ID：i18n-polish
- 日期：2026-12-02（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：返工（R3–R4）
- 依据：[计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 1 验收](001-i18n-polish-phase-1-review.md)（382c370）；[阶段 2 执行汇报](002-i18n-polish-phase-2-execution.md)（79ac6c6）
- Git 基线：382c370
- 审查目标：382c370..79ac6c6（单个提交 79ac6c6）
- 下一接手者：Codex（R3–R4 返工）

## 审查范围与方法

按「不重跑长套件」的约定，读汇报和原始日志，自己复算或抽查：

- **完整验证：**
  - `.godot/i18n-polish-phase2/verify-native-final.log`：128 个 PASS，0 failed suites，pysim 737 passed。
  - 最终运行开始时记录的 159 份源码哈希，我逐一与提交 79ac6c6 中的文件比对，全部相同。没进入哈希清单的只有 6 个 `.uid` 文件和 tools/verify.sh，所以最终运行覆盖的就是提交的代码。
- **改动边界：** 提交没有改动 pysim、tests/fixtures 或 tests/pysim_parity。
- **自己复跑：** `./tools/verify.sh i18n i18n_contract`：21 + 13 checks，0 failures。在系统语言为 zh_CN（`--language zh_CN`）时运行 export_scene，输出仍是英文。
- **源码扫描：** 扫描 editor、tools 和 tests/scenes 中的汉字与全角标点，只剩语言选项的自称「简体中文」。core 中没有 tr / TranslationServer / UiText 调用；分析内核用 TextMessage 传「id + 参数」。
- **翻译目录：** 解析 editor/i18n/zh_CN.po，共 1073 条。
  - 登记表标签和固定术语（Faction、Vision range、Interaction rule、Increase on pass、Patrol guard、Simulation port、Maximum runs 等）都不在目录中，符合 D1 的调整；菜单命令、按钮、提示和说明有中文。
  - 随机抽查 45 条，译文准确，句中的术语保持英文。
- **实现：**
  - EditorLocale 在构建界面之前，按设置确定语言，缺省为 en。
  - Interface / Language 用 option 类的设置项实现。设置与当前语言不同时才显示「立即重启」；它走 Application 正常的保存 / 放弃 / 取消流程，测试用替身代替真实重启。
  - Diagnostic 新增 text 字段。UiText 只在主线程使用，并用断言检查。
  - 内核日志和共享诊断在展示边界按英文模板反向匹配后翻译，用户名称作为参数原样保留。
- **截图：** 用临时项目和临时设置，截取两种语言下的工作区、设置、Analyse（含 960×600）、新建地图和项目管理页，文件在 `.godot/probe/p2/`。英文版没有中文，中文版的标签保持英文、说明为中文，布局没有截断。

## 结论

| AC | 结论 |
| --- | --- |
| AC-I1 默认英文，不随系统语言 | 通过 |
| AC-I2 设置、重启与双语切换 | 通过 |
| AC-I3 英文版无中文，中文版符合分类 | 通过（界面层面）。代码层面有一处与新约定不一致，见 R3 |
| AC-I4 两种语言、两种尺寸的布局 | 通过（N2 已关闭：Kind 移到单独一行） |
| AC-I5 机器输出与语言无关 | 通过 |
| AC-I6 工作线程不翻译 | 通过 |
| AC-I7 文档 | **未完全达到**，见 R4 |
| AC-G1 | 通过 |
| N1 阶段性措辞 | i18n.md、formatinput-interface.en.md、architecture.md 已关闭；usage.en.md 第 9 行仍有同类说法，并入 R4 |
| N3 全角标点 | 关闭 |

阶段 2 需返工 R3–R4 后复审。

## 问题与处置

| ID | 位置 | 证据 | 预期 | 验收方式 |
| --- | --- | --- | --- | --- |
| R3 | editor/state/editor_context.gd:156、361、368、468；editor/controllers/project_controller.gd:171；editor/state/basemap_cache.gd:15、17、24、30；editor/controllers/analysis_worker.gd:79 | 这些入口用 `Diagnostic.create(code, UiText.t(...))` 或 `AnalysisRules.issue(..., UiText.t(...))` 创建诊断，在中文界面下 Diagnostic.message 会变成中文。这与本阶段写入 AGENTS.md 的约定「Diagnostic.message 和机器输出始终英文，text 只供界面」不一致，同类诊断有的是英文 message、有的是中文 message | 这些诊断改为传英文模板，例如 `TextMessage.make("Node \"%s\" has unapplied drafts…", [id])`：message 保持英文，text 供界面翻译显示，界面看到的效果不变 | i18n（或 i18n_ui）测试在 zh_CN 下覆盖每个文件中的这类入口，断言 message 为英文、渲染出的 text 为中文；扫描源码，确认 Diagnostic.create / issue 的参数中不再出现 UiText |
| R4 | docs/instruction/usage.en.md、docs/instruction/usage.zh.md、AGENTS.md:78 | 计划 AC-I7 要求使用说明按新界面更新引用的标签，但仍有过时或错误的引用：①usage.en.md:9「Other UI sentences remain Chinese in this stage …“Run” (Run)」与默认英文的现状不符；②usage.en.md 中编辑器标签仍写中文：第 49 行「行为树」、第 122–123 行「规则」「对外信号」、第 319–322 行分析参数「风险代价 / 响应时间 / 时间上限 / 搜索强度」及「低 / 中 / 高」、第 351–353 行强度表，第 597 行面板启动失败的提示（编辑器现在显示英文）；第 243 行运行日志示例混写成「规则「得分」→“Target”：…」，实际英文格式是 `Rule "得分" -> "目标": team=blue, …`；第 39 行「Run → Simulation port」(Run → Simulation port) 重复；③usage.zh.md 第 37 行仍写「运行 → 仿真端口」（设置项现为 Run → Simulation port），规则示例仍用旧的中文类型名「敌人进入时」「发送信号」「新建 对外信号」（现为 On enemy entry、Send signal 等英文登记名），常见问题中的「无法运行：…」三条提示需与当前中文界面的文字核对；④AGENTS.md:78 的诊断字段列表没有包含新增的 text | 两份使用说明中引用的编辑器标签与对应语言界面上实际显示的文字一致：英文版引用英文界面，中文版引用中文界面（登记标签为英文，其余为中文）。监控网页的标签在阶段 4 之前保持现状。删除阶段性措辞。AGENTS.md 的诊断字段说明补上 text 及其用途 | 用脚本把两份说明中「」内的标签与 zh_CN.po 的译文、登记表英文名和网页文字对照，在返工汇报中列出剩余的例外及原因（用户数据、示例数据、文档标题、网页标签）；审查 |

## 非阻塞（本轮不改，留给阶段 3 统一界面时酌情处理）

- **N4：英文与中文混排的少数位置。** 同一个英文词既是登记标签又是普通界面文字时，为保持登记标签不翻译，目录中没有它，所以中文界面在这些位置显示英文。例如 Analyse 中「Route」按钮和结果表的「Route」列，与旁边的「选起点」「选终点」「步」混排；左侧页签名为「Timeline」，面板内的标题却是「时间链」。需要时可用 msgctxt 区分。
- **N5：英文界面的分隔符与乘号不统一。** 英文源文把原来的「 · 」改为「 - 」（如 `Attached to panel - Waiting for start`、`32 x 24 cells - 10.0 m per cell`），而场景树仍写 `Grid (32 × 24)`。「·」「×」不属于 CJK 标点，可以统一回去。
- **N6：反向模板匹配的开销。** 中文界面下，UiText.core 逐条用正则匹配英文模板；诊断很多时可能变慢。目前的规模没有问题，阶段 3 如有大批量诊断的场景，再测一下。

## 交接

- Codex 只修 R3–R4，按问题 ID 写返工汇报，用 `[Codex][rework] i18n-polish: 阶段 2 修复 R3–R4` 提交，交 Claude Code 复审。
- R3 改动的是界面诊断的构造方式，需要运行 i18n、i18n_ui 和涉及这些诊断的套件（editor_state、document_edgecases、analysis_thread_ui、basemap_loader 等），最后运行一次 `./tools/verify.sh --native`。R4 只改文档。
- 不推送；阶段 3 在阶段 2 复审通过后开始。
