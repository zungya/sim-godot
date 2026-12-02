# i18n-polish：阶段 2 复审与验收

- 任务 ID：i18n-polish
- 日期：2026-12-02（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2）
- 依据：[计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 2 执行汇报](002-i18n-polish-phase-2-execution.md)（79ac6c6）；[返工计划](003-i18n-polish-phase-2-rework-plan.md)（a7967af）；[返工汇报](004-i18n-polish-phase-2-rework.md)（2c1a695）
- Git 基线：a7967af
- 审查目标：a7967af..2c1a695（单个提交 2c1a695）；阶段 2 全部改动为 382c370..2c1a695
- 下一接手者：用户（决定何时把阶段 3 交给 Codex）

## 复审范围

只复审 R3–R4 及其影响范围。阶段 2 其余部分已在[返工计划](003-i18n-polish-phase-2-rework-plan.md)中审过，结论不变；复审中另发现首次审查遗漏的中文界面回退，记为 N7，见下文。

- **R3 生产代码：** 逐行查看 2c1a695 的改动。
  - 返工计划列出的入口已全部改为传英文模板：
    - EditorContext 的 DRAFT_PENDING（节点 id 作为参数）、IMMUTABLE_IDENTITY、SOURCE_CONFLICT、ANALYSIS_READ_ONLY、SIMULATION_RUNNING；
    - ProjectController 的 EXTERNAL_CHANGE；
    - BasemapCache 的 UNSAFE_PATH、ASSET_MISSING、ASSET_HASH、IMAGE_SIZE（内部包装函数的 message 参数改为 Variant）；
    - AnalysisWorker 的线程启动失败，改用新模板 `Cannot start analysis thread: %s`，目录补了对应条目。
  - Codex 另外发现 6 个表单组件先翻译、再经 input_rejected / reject_form 生成诊断，也改为英文。这些诊断在已有的显示边界翻译：EditorContext._reject 发出的 notice、Validation 和 Output 都使用 `UiText.render(issue.text)`。
  - 这 8 条改为英文的拒绝文字和新的线程模板，在 zh_CN.po 中都有条目。
- **我自己的扫描：** 用括号配对扫描 editor 下的全部 .gd，范围包括 Diagnostic.create、AnalysisRules.issue、input_rejected.emit、reject_form 和 4 个包装函数（_issue、_asset_issue、issue、_diagnostic）的参数，以及「先用 UiText 生成变量、再传给诊断」和「对 .message 赋译文」两种写法。结果为 0。
- **测试：**
  - i18n 新增同类的源码扫描，并在 zh_CN 下逐条触发 R3 的 11 种诊断：
    - 编辑草稿时的 3 种（DRAFT_PENDING、IMMUTABLE_IDENTITY、SOURCE_CONFLICT）；
    - 只读和运行锁定 2 种；
    - 外部改动 1 种；
    - 底图 4 种（含逃逸的符号链接）；
    - 注入的线程启动失败 1 种。
    每条都断言 message 为英文原文、渲染出的 text 为中文。
  - i18n_ui 在中文界面用真实输入，向 character 的 Quota 填入非法整数，核对诊断 message 为英文、状态栏显示中文。
  - 我复跑 `./tools/verify.sh i18n`：45 checks，0 failures。
- **R4 文档：**
  - ①usage.en.md 的阶段性措辞已删除。
  - ②英文版的编辑器标签已改为英文；运行日志示例改为实际格式；重复的注释已删除。
  - ③中文版的设置路径、规则类型名和常见问题提示已按当前界面更新。
  - ④AGENTS.md 的诊断字段说明已补上 text 及其用途。
- **我自己的标签对照：** 把两份说明中引号内的标签，与 zh_CN.po、编辑器源码、网页文字和示例场景对照。
  - 中文版 156 处、英文版 94 处引用中，未直接匹配的分别为 13 处和 9 处，全部是以下三类，没有过时标签：
    - 多个标签的组合（Run → Simulation port、When / Conditions / Actions、上一个 / 下一个、短标签串）；
    - 按模板填参的消息：4 条运行失败提示逐条核对过当前模板（`Cannot run: ` 加 `Monitoring panel did not start; cannot attach to %s:%d.`、`A simulation is already attached to the panel.`、`The editor's monitoring panel is still waiting on simulation port %d. …`，以及 `Monitoring panel failed to start: ` 加子进程的英文 stderr）；
    - 文档用语（从零到跑通、不被发现）。
  - 英文版剩下的汉字只有四类：语言自称和「中文」链接、所链接的中文技术文档标题、监控网页标签（阶段 4 处理），以及示例中的用户数据（目标、得分、到达目标、钥匙开门、目标=目标点）。
- **原始日志：**
  - `.godot/i18n-polish-phase2-rework/verify-native.log`：127 个 PASS，0 failed suites，pysim 737 passed。返工计划只要求 `--native`，阶段 2 首次的 128 个 PASS 多了 display 套件。
  - 最终运行开始时记录了 13 份源码哈希，与 2c1a695 中的文件逐一相同；提交中所有非文档改动都在这份清单内。
  - 真实设置文件前后的 SHA256 和 mtime 相同。

## 结论

| 项目 | 结论 |
| --- | --- |
| R3 界面诊断的 message 被翻译 | 已修复，关闭 |
| R4 使用说明的标签引用与 AGENTS 诊断字段 | 已修复，关闭 |
| AC-I1 – AC-I7、AC-G1 | 全部通过；AC-I3 另有中文界面回退 N7，转入阶段 3 |
| N1 – N3 | 关闭 |

**阶段 2 验收通过。**

## 复审中新发现的问题

**N7：分析面板的中文界面回退。** 这是 79ac6c6 引入的，首次审查时漏掉了：当时的中文 Analyse 截图没有分析结果，翻译目录也只做了抽查。

- **a. 「最隐蔽」的短标签。**
  - analysis_panel.gd:13 把它的英文短标签定为 `Hide`，与 scene_tree_panel.gd:148 显隐按钮 tooltip 的 `Hide` 共用同一条目，于是中文显示为「隐藏」，合并标签为「折隐藏脆」（阶段 2 以前是「隐」和「折隐脆」）。
  - 英文的 `Hide` 本身也像一个操作按钮。
- **b. 搜索强度的选项。**
  - `Low` 译为「低档」，而 `Medium` / `High` 译为「中」「高」，下拉框显示「低档 / 中 / 高」，与强度说明里的「低：」也不一致。
  - `Low` 同时用于 analysis_panel.gd:46、analysis_controller.gd:132 和 task.gd:298 的走廊警告。
- **c. 路线合并的状态句。**
  - analysis_panel.gd:254–256 用固定的 `, ` `: ` `; ` `.` 拼接已翻译的片段，中文显示为「4 类得到 2 条路线: 折中, 最隐蔽, 最脆弱 相同.」，阶段 2 以前是中文标点「：、；。」。
- **说明书现状：** 两份使用说明目前如实记录了这些显示（「折 / 快 / 隐藏 / 脆」、「低档」、BalHideWeak、带英文标点的合并句），修正界面时要一起更新。
- **共用条目的排查：** 目录共 1073 条，都没有 msgctxt。我排查了不超过两个词、在两个以上文件中出现的 55 条短条目，只有 `Hide` 和 `Low` 的译文不适合其中某处用法；其余条目（Add、Cancel、Clear、Remove、Select、none 等）各处通用。`none` 在交互规则中只是 id，Inspector 选项的显示不经过翻译。

N7 只影响中文显示，不涉及数据、协议或测试结果；而且阶段 3 本来就要重做同一位置（强度旁的问号说明），所以转入阶段 3，作为必须处理的事项，在阶段 3 验收时检查。

**N8：零碎清理。**
- a. R3 换用新模板后，zh_CN.po 中旧的 `Cannot start analysis thread: ` 已无代码引用。
- b. usage.en.md:100 用全角「＋」指代地图页签的新建按钮，界面上是 ASCII 的 `+`。
- c. 返工提交更新索引时，任务行丢了「阶段 1 验收」链接，已在本次提交中补回。

## 转入阶段 3 的事项

- **N7（必须处理）：**
  - 中文短标签恢复为 折 / 快 / 隐 / 脆 / 自，强度选项恢复为 低 / 中 / 高。
  - 英文短标签不再使用像操作的词，例如改为 Stl。
  - 用 msgctxt 或不同的英文 id 消除共用条目，走廊警告保留自己的措辞。
  - 路线合并句按整句或可翻译的分隔符生成：中文使用「：、；。」，英文不变。
  - 在 i18n_ui（或 i18n）中补充中文检查，覆盖短标签、强度选项和合并句，并同步两份使用说明。
- **N8 a、b：** 阶段 3 改写地图页签和说明书时顺带处理。
- **N4 – N6：** 按[返工计划](003-i18n-polish-phase-2-rework-plan.md)酌情处理。
  - N4（登记标签与普通界面文字同词导致的中英混排，如 Route 按钮 / 列名、Timeline 页签与「时间链」标题）可以与 N7 一起用 msgctxt 解决。
  - N5（英文界面的 ` - ` 与 ` · `、`x` 与 `×` 不统一）在阶段 3 统一视觉时处理。
  - N6（反向模板匹配的开销）只在阶段 3 出现大批量诊断的场景时再测。

## 交接

- 阶段 2 结束，未推送。
- 阶段 3 按[计划](../2026-12-01/007-i18n-polish-plan.md)执行，由用户交给 Codex；执行时纳入 N7、N8 a–b，并按上面的说明处理 N4–N6。
