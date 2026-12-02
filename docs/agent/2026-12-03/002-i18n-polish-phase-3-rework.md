# i18n-polish：阶段 3 返工汇报（R5–R7）

- 任务 ID：i18n-polish
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：已完成，待 Claude Code 复审
- 依据：[返工计划](001-i18n-polish-phase-3-rework-plan.md)（c5de4a5）；[原计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92，阶段 3）；[阶段 3 执行汇报](../2026-12-02/006-i18n-polish-phase-3-execution.md)（be38677）。
- Git 基线：c5de4a583d4f8b75900a7c6772193a9f34840032（master）
- 实际范围：只修 R5–R7；本报告、实现、回归、正式文档与索引同一提交，由报告的引入提交解析实际 head。
- 下一接手者：Claude Code（R5–R7 复审）

## 按问题 ID 的修复与证据

| ID | 修复 | 验证 | 状态 |
| --- | --- | --- | --- |
| R5 | MapTab.Title 改用 OVERRUN_TRIM_ELLIPSIS_FORCE（5），保留原来的 200–96 等宽和固定状态位 | map_tabs 在两种窗口尺寸、96 宽度下逐项检查强制省略号；本轮截图中 example / Second floor west wing / Courtyard 显示 exa… / Sec… / Cou…，名称区仍为 38 | 已完成 |
| R6 | 中文说明中的 Simulation / Timeline / Analysis 页签改用「运行」「时间链」「分析」；两版语言说明及 i18n 分类明确固定英文名单与这三个本地化页签的区别；对照时另将文档的「新建地图」改为实际标题「创建新地图」 | 复用阶段 2 标签对照脚本，适配已落地的 msgctxt、Stl 和合并句；294 处引号引用全部分类，未分类 0，见下文 | 已完成 |
| R7 | 两个建图选项均为独立 SectionLabel 标题、说明 / 表单、有背景与边框的 CreateMapButton 操作按钮；复用已有主题，按钮对齐；导入标题新增英文源文与 PO 译文 | new_map 真实点击 Import 打开 Godot 文件选择器并取消返回，原黑底流程保留；i18n_ui 在两语言、两尺寸检查两个按钮的可视范围、背景、边框和独立标题；附截图 | 已完成 |

## R6 文档对照

运行 `.godot/i18n-polish-phase3-rework/check_usage_labels.py`。它由阶段 2 的 `.godot/i18n-polish-phase2-rework/check_usage_labels.py` 复制后适配本阶段上下文；登记名称通过同一个 catalog.gd 从当前代码重新导出，未使用旧页签英文白名单。结果保存在 `usage-label-audit.log` / `usage-label-audit.json`（均在本轮 .godot 目录）。

- 英文 133 处、中文 161 处，共 294 处引号引用，未分类 0。
- 113 处匹配目录、53 处匹配固定登记 / 术语、25 处匹配对应语言的页签、60 处匹配当前网页文字。
- 剩余例外全部有依据：8 处为菜单路径或多个标签的组合；14 处为当前模板格式化的消息 / 路线摘要；11 处为规范示例中的用户数据（目标、钥匙开门、到达目标）；2 处为「请开始分析」及英文的当前提示片段；7 处为文档概念 / 符号（从零到跑通、快、不被发现、指标、复核、—）；1 处为 analysis_panel.tscn 中实际的 ? 按钮符号。
- 英文说明的剩余汉字也通过原脚本的分类检查：语言自称、当前网页标签、示例用户数据和中文技术文档链接；没有把编辑器的中文页签当作英文版标签。
- 中文说明已没有「Simulation」「Timeline」「Analysis」作为操作页签的引用；Simulation port 仍是固定英文设置字段，语言说明中的三个英文名用于解释对应关系。

## 本轮截图

手工探针使用 UIFixture 的隔离项目和设置。截图保存在本地忽略目录 `.godot/i18n-polish-phase3-rework/`，自动套件不输出截图。

| 语言 / 窗口 | R5 页签截图 | R7 新建地图截图 |
| --- | --- | --- |
| English / 1440×900 | [页签](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/en-tabs-1440-strip.png) | [对话框](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/en-new-map-1440.png) |
| English / 960×600 | [页签](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/en-tabs-960-strip.png) | [对话框](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/en-new-map-960.png) |
| 简体中文 / 1440×900 | [页签](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/zh_CN-tabs-1440-strip.png) | [对话框](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/zh_CN-new-map-1440.png) |
| 简体中文 / 960×600 | [页签](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/zh_CN-tabs-960-strip.png) | [对话框](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/zh_CN-new-map-960.png) |

1440×900 的窄页签（English）：

![R5：96 宽页签仍显示省略号](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/en-tabs-1440-strip.png)

1440×900 的建图选项（English）：

![R7：统一标题与可见操作按钮](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/en-new-map-1440.png)

960×600 的建图选项（简体中文）：

![R7：中文小窗口的两个建图选项](/Users/zungya/Project/godotProject/sim-front/.godot/i18n-polish-phase3-rework/zh_CN-new-map-960.png)

## 验证与范围

局部检查已完成：

```sh
./tools/verify.sh --native map_tabs new_map i18n i18n_ui
/Applications/Godot.app/Contents/MacOS/Godot --path . -s res://tests/verify_i18n.gd
python3 .godot/i18n-polish-phase3-rework/check_usage_labels.py
```

- map_tabs：headless / native 各 28 checks；new_map：22 / 23；i18n_ui：116 / 120；i18n：headless 与单独 native 均 45 checks，全部 0 failures。日志在本轮目录的 `verify-local-native.log` / `native-i18n.log`。
- 首轮新增样式断言有一处局部类型推导编译错误，已为循环变量标明 Button 类型后重跑通过。
- 最终 `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native` 退出码 0：**129 个 PASS，0 个失败套件**；pysim 737 passed，172.94 秒，包含真实内核、面板和 gateway 对拍。最终日志为 `.godot/i18n-polish-phase3-rework/verify-native.log`，129 份单套件日志另存于同目录的 `verification-final/`。
- 原生检查前及运行中确认屏幕未锁定；最终运行开始时记录的 6 份非文档文件 SHA256 全部保持不变，见 `verified-source-hashes.json`。真实 settings.cfg 和 gateway.json 的存在性、SHA256、mtime 与原生检查前一致，见 `settings-before.json` / `settings-after.json`。
- `git diff --check` 通过；`git diff c5de4a5 -- pysim editor/core editor/controllers editor/state docs/scene_format.md` 为空。
- R6 只修改文档；未改仿真、场景模型、协议、schema、导出或 pysim。N5、N6、N9、N10 维持原状，阶段 4 未开始。

## 交接

以 `[Codex][rework] i18n-polish: 阶段 3 修复 R5–R7` 提交，请 Claude Code 复审三个 R 项和受影响范围。未推送。
