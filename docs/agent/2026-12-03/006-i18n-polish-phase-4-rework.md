# i18n-polish：阶段 4 R8 返工汇报

- 任务 ID：i18n-polish
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：已完成，待 Claude Code 复审
- 依据：[阶段 4 返工计划](005-i18n-polish-phase-4-rework-plan.md)（ae40f31，仅 R8）；[阶段 4 执行汇报](004-i18n-polish-phase-4-execution.md)（427a639）；[原计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）。
- Git 基线：ae40f3150c59285433103f47ea35457c6f5b07c3（master，开始时工作区干净）。
- 实际范围：只修 R8；网页、测试、本报告与索引同一提交。实际 head 从本报告的引入提交解析，不改写前序交接。
- 下一接手者：Claude Code（R8 复审）。

## 按问题 ID 的修复

| ID | 改动 | 验证 | 状态 |
| --- | --- | --- | --- |
| R8 | 从 HTML 的 13 处脚本管理文本中移除 data-i18n，包括详情提示、状态和动态容器的初始占位子项。renderDetailHint 独立刷新选中消息的「会话 · 时间」；Panel / 面板按当前语言显示。JSON 仍只在 showDetails 选择消息时格式化 | 新增静态所有权检查；无头页面实际选中 → SSE 更新 → 中英文切换，提示保留，JSON 内容不变，额外格式化次数为 0 | 已完成，验证通过 |

脚本管理的文本与静态翻译不再共同写同一元素或动态容器的子项；保留静态按钮 / 说明和 aria-label / placeholder 的翻译。其他状态、语言保存、协议、记录和控制行为不变。N5、N6、N10 未处理；未修改编辑器文件、Python 仿真或前序计划 / 汇报。

## 回归与无头页面证据

产物均在 `.godot/i18n-polish-phase4-rework/`，不入库。

- `test_gateway_i18n.py` 新增静态检查：从 panel.js 中的 textContent / replaceChildren（含局部容器别名）识别脚本管理的文本，检查 HTML 自身及其子项不带 data-i18n。把基线 HTML 喂给同一检查可检出全部 13 处冲突；修复后的 HTML 通过。见 static-baseline.log。
- 局部命令 `uv run --project pysim --locked pytest pysim/tests/test_gateway_i18n.py -q`：15 passed，7.70 秒，见 pytest-i18n.log。
- 无头 Chrome 自查使用临时配置和空闲端口，不打开可见浏览器，不写真实设置；关闭的仅为探针启动的进程。脚本 hint_probe.py / hint.cjs，结果 browser.log。
- 为避免把本地 POST 刷新当成 SSE 验证，探针通过 page.request 修改模式，等待页面仅经 EventSource 更新模式按钮，然后检查选中提示。Panel 事件的实际序列为：
  - 选中：`Panel · 2026-12-03T05:20:38.773212+00:00`；
  - SSE 更新后：同上；
  - 切换 zh_CN：`面板 · 2026-12-03T05:20:38.773212+00:00`；
  - 切回 en：恢复 Panel，同一时间戳。
- 另选中实际会话的 hello 消息，同样的 SSE / 双语流程保留会话 id 与时间戳；每一步 JSON 都与选中时完全一致，JsonView.format 在刷新和语言切换中的额外调用为 0；无 pageerror。额外直接调用 I18n.apply 也不覆盖动态提示。

## 完整验证与边界

- 按返工单只运行 `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh pysim`（包括 gateway 测试、真实 gateway / 内核对拍和资源导入）；未改编辑器，无需重跑 native。资源导入与 pysim 均 PASS，0 failed suites；752 passed，178.93 秒。见 verify-pysim.log、import.log、pysim.log。
- verified-sources.json 记录完整验证开始时的三个源码 / 测试文件哈希；运行期间只编辑报告和索引。最终三个文件的 SHA-256 全部一致，清单覆盖交付的全部非文档改动。
- 真实设置的前置指纹见 real-settings-before.json；前后 SHA-256 与 mtime 一致，gateway.json 始终不存在，见 real-settings-after.json。
- git diff --check 通过；非文档差异恰为 index.html、panel.js 和 test_gateway_i18n.py。editor/ 与 pysim/src/pysim/ 除 gateway/static 外差异为空。

## 交接

验证通过，以 `[Codex][rework] i18n-polish: 阶段 4 修复 R8` 提交，交 Claude Code 复审 R8。未推送。
