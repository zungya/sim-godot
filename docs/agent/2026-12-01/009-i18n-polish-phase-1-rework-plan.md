# i18n-polish：阶段 1 审查与返工计划

- 任务 ID：i18n-polish
- 日期：2026-12-01（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：返工（R1–R2）
- 依据：[计划](007-i18n-polish-plan.md)（ac47f92）；[阶段 1 执行汇报](008-i18n-polish-phase-1-execution.md)（887f9c7）
- Git 基线：ac47f92
- 审查目标：ac47f92..887f9c7（单个提交 887f9c7）
- 下一接手者：Codex（R1–R2 返工）

## 审查范围与方法

按「不重跑长套件」的约定，读汇报和原始日志，自己复算或抽查关键结论：

- **完整验证日志**（`.godot/i18n-polish-phase1/verify-native.log`，写于 23:01，提交于 23:02）：124 个 PASS，0 failed suites；pysim 734 passed。
  - 最后修改的代码是 analysis_rule_row.gd 的 tooltip 一行（22:53）。它晚于 headless 阶段，但早于 native 阶段，最终的 native analysis 套件已覆盖。
- **对拍统计：** parity-summary-full、gateway-parity-summary-full 的 matched / complete 均为 true；协议覆盖 internal 157 / panel-godot 56 / panel-python 56，complete 为 true。
- **schema：**
  - 重新运行 dump_schema，输出与 pysim/schema.json 逐字节相同，SHA-256 与汇报一致；把系统语言环境设为 zh_CN 后再运行，输出仍相同。
  - 与 ac47f92 的 schema 对比：去掉 label 后结构完全相同，131 个 label 全部为英文。
- **协议消息：** 逐条比较 Godot（SimulationProtocol、SimulationLink）与 pysim（protocol、link）中 error 消息的字面量，两边一致且都是英文；文档中的 busy / link / invalid_action 示例与代码一致。
- **改动性质：** 剥离字符串字面量后比较提交前后的代码，除以下几处外都只改了字符串：
  - analysis_rule_row 加了 tooltip 和 clip_text；
  - server.py 去掉了 MODE_LABELS 的导入；
  - verify.sh 登记了新套件。
- **命令行抽查：** export_scene、run_sim 的用法与参数错误，pysim check / run，面板的端口参数错误，都输出英文。
- **扫描遗留：** 扫描编辑器 core / state / controllers、tools 和 pysim/src 中的汉字与全角标点，见 R1 和下文「非阻塞」。
- **截图：** Inspector、分析规则、设置窗口的截图符合 AC-E2。登记表标签为英文，句子级文字仍是中文，按计划留给阶段 2。

## 结论

| AC | 结论 |
| --- | --- |
| AC-E1 协议消息英文、两边一致、v5 不变 | 通过 |
| AC-E2 schema 与登记表标签英文、副本一致 | 通过 |
| AC-E3 命令行、pysim 库与面板命令行输出英文 | **未完全达到**，见 R1 |
| AC-E4 协议相关文档与 docs/i18n.md、AGENTS.md | **未完全达到**，见 R2 |
| AC-E5 / AC-G1 全量验证与 diff 检查 | 通过（`git diff --check ac47f92 887f9c7` 为空） |

阶段 1 需返工 R1–R2 后复审。两项都很小，不需要重做其他部分。

## 问题与处置

| ID | 位置 | 证据 | 预期 | 验收方式 |
| --- | --- | --- | --- | --- |
| R1 | pysim/src/pysim/rl/\_\_init\_\_.py:7；pysim/src/pysim/scene.py:413；Godot 的 capture_rule.gd:26、28，fps_rule.gd:54，simulation.gd:125，与 pysim 的 rules.py:26、28、67，kernel.py:93 | 固定英文输出里仍有中文或中文标点：①pysim.rl 缺少 torch 时的 ImportError 消息仍是中文；②`python -m pysim check` 的输出写成 `…closing brace（line 2）`，用的是全角括号；③出局与掉落的英文说明用「」包住名称（如 `「%s」 was captured by 「%s」`），这些说明在汇报中归为 pysim 的库输出 | 固定英文中只用 ASCII 标点：名称改用英文引号（如 `"%s" was captured by "%s"`），行号写成 `(line N)`；ImportError 改为英文。Godot 与 pysim 的出局 / 掉落说明保持逐字节相同。两份英文契约测试（verify_i18n_contract.gd、test_english_contract.py）在检查汉字之外，再拒绝 CJK 标点（U+3000–U+303F、U+FF00–U+FFEF），并覆盖 rl 的 ImportError 和 check 的出错输出 | 新增的契约断言通过；`./tools/verify.sh --native` 全部通过（出局说明会出现在界面与对拍相关的测试中） |
| R2 | docs/sim_protocol.md:9；docs/python_sim.md:584 | 计划 AC-E4 要求同步更新这两份文档中「中文 message」一类的说法，但仍有两处：sim_protocol.md 开头说 pysim「它的错误代码、中文消息和全部服务端字段」都与 Godot 逐字节比较过；python_sim.md 的 GPU 可行性一节写「JSON 字符串、中文消息和 Grisu2 编码仍需在 CPU 端处理」 | 改为与现状一致的说法，例如「错误代码、消息文字和全部服务端字段」「JSON 字符串、消息文字和 Grisu2 编码」 | 审查 |

## 非阻塞（留给后续阶段，本轮不改）

- **N1：阶段性措辞，阶段 2 接入界面翻译时一并改为现状描述。**
  - docs/i18n.md 开头「当前已完成对外文字……界面翻译设施尚未接入」；
  - formatinput-interface.en.md 第 11 行「Other editor UI text remains Chinese in this stage」；
  - architecture.md「中文 message 供编辑器使用，协议不解析中文」。
- **N2：分析规则行的 Kind 选择框被截断。** 英文规则名较长，现在显示为「Increase on pa…」；完整名称在 tooltip 和展开的菜单里可以看到。阶段 2 的 AC-I4 和阶段 3 统一字号时一并解决布局。
- **N3：剩余全角标点。** kernel_review.gd:42（分析失败说明）、simulation.gd:416（信号日志）、simulation_session.gd:45（等待回复的角色名）中的全角标点属于界面文字，在阶段 2 改为英文源文字时一并处理。

## 交接

- Codex 只修 R1–R2，按问题 ID 写返工汇报，用 `[Codex][rework] i18n-polish: 阶段 1 修复 R1–R2` 提交，交 Claude Code 复审。
- 改动是字符串和测试断言，需要同步 Godot 与 pysim 两边的出局 / 掉落说明，并运行 `./tools/verify.sh --native`。
- 不推送；阶段 2 在阶段 1 复审通过后开始。
