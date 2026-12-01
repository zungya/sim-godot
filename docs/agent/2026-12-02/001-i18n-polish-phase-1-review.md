# i18n-polish：阶段 1 复审与验收

- 任务 ID：i18n-polish
- 日期：2026-12-02（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1）
- 依据：[计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 1 执行汇报](../2026-12-01/008-i18n-polish-phase-1-execution.md)（887f9c7）；[返工计划](../2026-12-01/009-i18n-polish-phase-1-rework-plan.md)（9a52456）；[返工汇报](../2026-12-01/010-i18n-polish-phase-1-rework.md)（521638d）
- Git 基线：ac47f92
- 审查目标：ac47f92..521638d
- 下一接手者：用户（决定何时把阶段 2 交给 Codex）

## 复审范围

只复审 R1–R2 及其影响范围；阶段 1 其余部分已在[返工计划](../2026-12-01/009-i18n-polish-phase-1-rework-plan.md)中审过，结论不变。

- **生产代码：** 逐行查看 521638d 的改动，全部是字符串修改：
  - 出局 / 掉落说明的「」改为 ASCII 双引号，Godot 的 capture_rule.gd、fps_rule.gd、simulation.gd 与 pysim 的 rules.py、kernel.py 一一对应；
  - pysim.rl 缺少 PyTorch 时的 ImportError 改为英文；
  - SceneError 的行号改为 ASCII 的 `(line N)`。
- **文档：** sim_protocol.md、python_sim.md 中两处「中文消息」改为「消息文字」。
- **重新扫描：** 扫描编辑器 core / state / controllers、tools 和 pysim/src 中的汉字与全角标点：
  - 固定英文范围内没有遗留；
  - 剩下的只有返工计划已列出、留给后续阶段的界面文字（N3），以及面板网页的显示投影（阶段 4）。
- **测试：** 两份英文契约测试新增了对 CJK 标点的拒绝；新的共用夹具 `tests/fixtures/i18n_messages.json` 让两种内核实际执行抓捕、击倒和掉落，四条说明都与同一份 ASCII 文本精确相等；用户数据（`地图「样例」（Ａ）😀`）仍按原样往返。夹具是提交到仓库的固定期望值，测试运行时不写入。
- **原始日志：**
  - `.godot/i18n-polish-phase1-rework/verify-native.log`：124 个 PASS，0 failed suites，pysim 737 passed；
  - 对拍统计：internal 157、panel-godot 56、panel-python 56，matched / complete 均为 true；
  - 本次提交的代码文件都改于 23:31 以前，完整验证在其后运行（pysim 阶段 23:37，日志结束于 23:42），覆盖最终代码。
- **我自己复跑的两项快速检查：**
  - `./tools/verify.sh i18n_contract`：13 checks，0 failures；
  - `uv run --project pysim --locked pytest pysim/tests/test_english_contract.py`：32 passed。

## 结论

| 项目 | 结论 |
| --- | --- |
| R1 固定英文中的中文与 CJK 标点 | 已修复，关闭 |
| R2 两处「中文消息」旧说法 | 已修复，关闭 |
| AC-E1 – AC-E5、AC-G1 | 全部通过 |

**阶段 1 验收通过。**

## 转入阶段 2 的事项

以下非阻塞事项属于阶段 2（界面 i18n）或阶段 3（界面细节）的自然范围，交给 Codex 时一并处理：

- **N1：** 文档中的阶段性措辞，阶段 2 完成后改为描述现状：
  - docs/i18n.md 开头「界面翻译设施尚未接入」；
  - formatinput-interface.en.md「remains Chinese in this stage」；
  - architecture.md「中文 message 供编辑器使用，协议不解析中文」。
- **N2：** 分析规则行的 Kind 选择框截断英文规则名（如「Increase on pa…」）。纳入 AC-I4（两种语言下的布局）和阶段 3 的字号统一。
- **N3：** 界面文字中的全角标点：kernel_review.gd:42、simulation.gd:416、simulation_session.gd:45。阶段 2 把这些文字改为英文源文字时一并处理。

## 交接

- 阶段 1 结束，未推送。
- 阶段 2 按[计划](../2026-12-01/007-i18n-polish-plan.md)执行，由用户交给 Codex；执行时把上面的 N1–N3 一并纳入。
