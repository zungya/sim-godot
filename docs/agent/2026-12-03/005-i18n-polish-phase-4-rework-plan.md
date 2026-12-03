# i18n-polish：阶段 4 审查与返工计划

- 任务 ID：i18n-polish
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：返工（R8）
- 依据：[计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 3 验收](003-i18n-polish-phase-3-review.md)（4ecaa4b）；[阶段 4 执行汇报](004-i18n-polish-phase-4-execution.md)（427a639）
- Git 基线：4ecaa4b
- 审查目标：4ecaa4b..427a639（单个提交 427a639）
- 下一接手者：Codex（R8 返工）

## 审查范围与方法

按「不重跑长套件」的约定，读汇报和原始日志，自己复算和抽查；网页另用无头浏览器复核：

- **完整验证：**
  - `.godot/i18n-polish-phase4/verify-native.log`：129 个 PASS，0 failed suites，pysim 751 passed；
  - 129 份单套件日志中没有脚本错误；
  - 20 份文件哈希与 427a639 中的文件逐一相同，提交中所有非文档改动都在清单内；
  - 真实设置文件前后相同，gateway.json 仍不存在。
- **改动边界：**
  - pysim/src/pysim 中只有 gateway 有改动；editor/core、两份 schema 和 scene_format.md 都没有改动。
  - 没有改动记录事件或写记录的代码。Journal.export 不含显示投影（view），所以记录字节不受语言影响。
- **我自己复跑：** `pytest pysim/tests/test_gateway_i18n.py`：14 passed；Godot i18n：47 checks，0 failures。
- **语言来源与保存：**
  - 优先级为显式 --language > gateway.json 中保存的值 > en；显式参数不写设置文件。
  - 编辑器传入当前生效的语言（EditorLocale.current），不是尚待重启的设置。
  - /api/language 沿用其他接口的 Origin 检查、大小限制、JSON 对象和键集合检查；非法值拒绝。
  - 与端口共用设置锁；保存失败时语言和文件都不变。
  - gateway.json 登记了 language，未登记的键照旧报告。
- **网页：**
  - 所有 DOM 写入都用 textContent、Option 或 setAttribute，没有 innerHTML，用户名称填进翻译模板也不会注入标记。
  - 静态文字用 data-i18n，动态文字先翻模板再填参。
  - 协议原文和 JSON 不翻译：Codex 的页面检查中，内容恰好等于目录 id 的协议 message 仍显示原文。
- **翻译目录：**
  - **网页目录：** zh_CN.json 共 321 条。我扫描 index.html、panel.js 和 gateway Python 实际使用的 131 个界面 id（data-i18n、t()、text() 和各标签表），全部有中文条目；另有 99 条是上传场景校验诊断的匹配模板。
  - **编辑器目录：** 编辑器 PO 剩 962 条，没有 f-string 形式的条目；编辑器确实会显示的面板原因（已有仿真接入、Cannot run:、面板启动失败等）仍保留。
- **使用说明：**
  - 标签对照结果：英文版 126 处中未直接匹配的有 9 处，中文版 163 处中有 13 处，都与前几轮同类。
  - 英文版改为引用英文网页标签；剩下的汉字只有语言自称、中文技术文档的标题和锚点，以及示例用户数据。
- **截图：** Codex 的网页截图（两种语言，1440 和 960 宽）布局正常。
- **无头页面检查：** 我复用 Codex 的 Playwright 与无头 Chrome，使用临时设置和空闲端口，没有打开可见浏览器。结果见 R8。

## 结论

| 项目 | 结论 |
| --- | --- |
| AC-P1 监控网页中英文 | 语言来源、即时切换与保存，以及协议与记录不变均达标；选中消息后实时刷新会重置详情提示，见 R8 |
| N9 编辑器翻译目录清理 | 关闭 |
| AC-G1 | 通过 |
| 文档（AGENTS、i18n、python_sim、使用说明等） | 通过 |

阶段 4 需返工 R8 后复审。

## 问题与处置

| ID | 位置 | 证据 | 预期 | 验收方式 |
| --- | --- | --- | --- | --- |
| R8 | pysim/src/pysim/gateway/static/panel.js:83–89（render：I18n.apply() 之后只在未选中时调用 showDetails(null)）；index.html 的 #detail-hint（带 data-i18n） | ①render() 每次先调用 I18n.apply()，把所有带 data-i18n 的元素恢复成静态文字，再由各函数重写动态内容。②#detail-hint 带 data-i18n，但选中消息后，只有点击时 showDetails(row) 会写它。③因此一次实时更新（SSE → merge → render）后，提示就变回「Select a message to inspect its complete JSON and original record.」，而下方仍是选中消息的 JSON。④我的无头页面探针：点击后为 `Panel · 2026-12-03T05:13:51…`，切换一次模式触发刷新后变为 `Select a message to inspect its complete JSON and original record.`。⑤阶段 4 之前，这个元素没有 data-i18n，页面也没有 apply()，所以这是新引入的回退。⑥其余同时带 data-i18n 和动态内容的元素（sim-state、record-mode、transport、empty 等），每次 render 或切换页签时都会在 apply() 之后重写，目前正常，但依赖调用顺序 | 选中消息后，实时更新和语言切换都保留「会话 · 时间」提示，其中 Panel / 面板 按当前语言显示；不要为此在每次刷新时重新格式化 JSON 详情。从根上处理这一类问题：由脚本写入文字的元素不靠 apply() 之后的重写来恢复（例如不带 data-i18n，由 render 写入），并加一项静态检查防止回归 | test_gateway_i18n 增加这项静态检查；返工汇报附无头页面检查结果（选中 → 实时更新 → 切换语言，提示保持不变）；我复核 |

## 遗留（不在本任务内）

N5（英文界面分隔符）、N6（反向模板匹配开销）、N10（‹ / › 在两端、弹窗与对话框的空白）维持原状，留作以后。

## 交接

- Codex 只修 R8，按问题 ID 写返工汇报，用 `[Codex][rework] i18n-polish: 阶段 4 修复 R8` 提交，交 Claude Code 复审。
- 只改网页和 pysim 测试时，运行 `./tools/verify.sh pysim`（含 gateway 测试与对拍）和 `git diff --check`；如果改到编辑器文件，再运行 `./tools/verify.sh --native`。
- 不推送。R8 复审通过后，i18n-polish 全部完成。
