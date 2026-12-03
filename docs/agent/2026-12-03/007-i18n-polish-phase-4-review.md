# i18n-polish：阶段 4 复审与最终验收

- 任务 ID：i18n-polish
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 4；i18n-polish 全部完成）
- 依据：[计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92）；[阶段 4 执行汇报](004-i18n-polish-phase-4-execution.md)（427a639）；[返工计划](005-i18n-polish-phase-4-rework-plan.md)（ae40f31）；[返工汇报](006-i18n-polish-phase-4-rework.md)（552b493）
- Git 基线：ae40f31
- 审查目标：ae40f31..552b493（单个提交 552b493）；阶段 4 全部改动为 4ecaa4b..552b493；整个任务为 ac47f92..552b493
- 下一接手者：用户（任务结束；推送和本地产物清理由用户决定）

## 复审范围

只复审 R8 及其影响范围。阶段 4 其余部分已在[返工计划](005-i18n-polish-phase-4-rework-plan.md)中审过，结论不变。

- **代码：**
  - index.html 中由脚本写入文字的 13 处不再带 data-i18n，包括：
    - record-mode、sim-state、sim-port、external-state、external-port、mode-hint、pysim-filename、empty、detail-hint、transport；
    - 动态容器里初始占位的子项。
  - 新增 renderDetailHint()，每次刷新都按选中消息重写「会话 · 时间」，其中 Panel / 面板 按当前语言显示。
  - JSON 详情仍只在 showDetails 选择消息时格式化。
- **测试：**
  - test_gateway_i18n 新增静态检查：panel.js 用 textContent / replaceChildren（包括经局部变量）写入的元素，自身和子项都不能带 data-i18n。
  - Codex 的 static-baseline.log 显示，这项检查能找出修复前页面的全部 13 处冲突，修复后的页面能通过。
- **我的无头页面检查：** 沿用上一轮的隔离方式（临时设置、空闲端口、无头 Chrome，不打开可见浏览器）。
  - 依次进行：点击消息 → 实时更新 → 切换到中文 → 切回英文。提示依次为：
    - `Panel · <时间>`；
    - 实时更新后不变；
    - 切到中文后为 `面板 · <时间>`；
    - 切回英文后为 `Panel · <时间>`。
  - 下方 JSON 始终不变，没有页面错误。
  - 其他由脚本写入的文字在中文下也正常显示，例如「已接入 · Hint」「面板服务已连接 · 转发不依赖此页面」。
- **原始日志：**
  - `.godot/i18n-polish-phase4-rework/verify-pysim.log`：资源导入与 pysim 均为 PASS，0 failed suites，752 passed。
  - 3 份文件哈希与 552b493 中的文件逐一相同，覆盖提交中全部非文档改动。
  - 真实设置文件前后相同，gateway.json 仍不存在。
  - 本轮只改了网页和 pysim 测试，按返工计划只需运行 `./tools/verify.sh pysim`。
- **我自己复跑：** `pytest pysim/tests/test_gateway_i18n.py`：15 passed。

## 结论

| 项目 | 结论 |
| --- | --- |
| R8 选中消息后实时刷新会重置详情提示 | 已修复，关闭 |
| AC-P1、AC-G1、N9 | 全部通过 |

**阶段 4 验收通过，i18n-polish 全部完成。**

## 任务总结

| 阶段 | 内容 | 验收记录（验收时的 head） |
| --- | --- | --- |
| 1 | 对外文字改为固定英文：协议 message、schema 与登记标签、命令行与 pysim 库输出 | [阶段 1 验收](../2026-12-02/001-i18n-polish-phase-1-review.md)（521638d） |
| 2 | 编辑器界面中英文：默认英文，Settings → Interface → Language，重启生效；英文源文加 zh_CN.po；工作线程不翻译 | [阶段 2 验收](../2026-12-02/005-i18n-polish-phase-2-review.md)（2c1a695） |
| 3 | 浏览器式地图页签、主题统一字号、纯黑底图、搜索强度「?」说明 | [阶段 3 验收](003-i18n-polish-phase-3-review.md)（ec30d5f） |
| 4 | 监控网页中英文：编辑器启动时跟随编辑器语言，命令行默认英文，网页上切换并保存；清理编辑器翻译目录 | 本验收单（552b493） |

各阶段都没有改变格式版本：协议 v5、导出 v8、节点 v9、项目 v10、记录 v2 保持不变。仿真语义和 pysim 的仿真部分没有改动。

## 留作以后（本任务未实现）

- **N5：** 英文界面的分隔符不统一（` - ` 与 ` · `，`x` 与 `×`）。
- **N6：** 诊断非常多时，UiText.core 反向模板匹配的开销，需要时再测。
- **N10：**
  - 地图页签滚到两端时，‹ / › 仍可点击；
  - 强度说明弹窗和新建地图对话框下方有空白。

## 交接

- i18n-polish 完成，未推送。
- 本地探针、截图和日志（`.godot/probe/`、`.godot/i18n-polish-*`）是否删除，由用户决定。
