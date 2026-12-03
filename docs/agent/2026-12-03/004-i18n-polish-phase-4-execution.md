# i18n-polish：阶段 4 执行汇报（监控网页与 N9）

- 任务 ID：i18n-polish
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：已完成，待 Claude Code 验收
- 依据：[原计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92，阶段 4）；[阶段 3 验收单](003-i18n-polish-phase-3-review.md)（4ecaa4b，含转入的 N9）；用户的阶段 4 执行指令。
- Git 基线：4ecaa4bf4bfddb56d18ceba4899bdc06495822b8（master，开始时工作区干净）
- 实际范围：阶段 4 与 N9；实现、测试、正式文档、本报告及索引同一提交。实际 head 由本报告的引入提交解析，不改写已交接提交。
- 下一接手者：Claude Code（验收）

## 完成与证据

| ID | 实现与证据 | 状态 |
| --- | --- | --- |
| AC-P1：启动语言 | GatewayController 追加当前 EditorLocale.current；尚待重启的设置不影响新面板。CLI 新配置默认 en，不读取系统或浏览器语言；已有保存值时沿用，显式 --language 覆盖本次运行且启动时不写设置。Godot i18n_ui / gateway_launcher_ui 与 Python CLI 测试覆盖 | 已完成，全量通过 |
| AC-P1：即时切换与保存 | 页面右上角 English / 简体中文；静态标签、状态、按钮说明、人工表单原因和 Python 展示消息按当前语言渲染。gateway.json 登记 language；端口 / 语言共用设置锁，原子替换并保留未知键。非法值拒绝；保存失败保留原语言与原文件 | 已完成，全量通过 |
| AC-P1：数据不变 | 控制与路由不读取语言。UI 的 id / args 只进显示投影；原始协议、code、动作 id、JSON 详情、记录原文、用户名称和信号字段 / 值不翻译；语言切换不追加记录事件。测试验证 wire 原始行、Journal.export、回放一致，协议 message 即使恰与译文 id 相同也保持原样 | 已完成，全量通过 |
| N9：翻译目录清理 | 编辑器 PO 从 1102 条减到 962 条，移除 140 条，其中全部 29 条 Python f-string 条目；网页相关文字和上传校验诊断归网页目录，CLI 文字不翻译。保留编辑器实际引用及 Godot 内建文件对话框隐式译文。i18n 增加 f-string 禁入与 Open / OK 保留断言 | 已完成，全量通过 |
| AC-G1 | 完整 verify.sh --native、资源导入、pysim、真实对拍、native 和 diff 检查见下文 | 已完成，全量通过 |

## 实现边界与文字分类

- 新增 gateway/i18n.py、static/i18n.js 与 static/zh_CN.json（321 条）。Python 保存英文消息 id 与参数并保留可读的英文显示字段；浏览器只渲染显式 UI 消息，参数中的普通字符串不再查词典。输入边界的英文诊断用已知模板生成 UI 消息，不按译文判断错误。
- hub、recording、server 的状态、来源、摘要包装和人工拒绝说明改为英文源文。协议 error 的原始 code / message 在时间线摘要和 JSON 中保持原样；预检原文、OS / 子进程的原始诊断数据同样保留，外围说明可以翻译。
- 静态 HTML 用 data-i18n；动态消息先翻模板再填参数。固定动作、协议 type、world_state、tick / quota、通道字段及用户数据保持原样。文件选择使用自己的可翻译按钮，文件名仍为原名。
- 切换保留筛选、选中行、人工动作、未应用端口和离线 File；搜索使用当前语言的显示摘要，缓存按投影与语言失效；JSON 缩进仍只在查看详情时生成。离线下载直接使用原 File，空白与 CRLF 不变。
- 语言优先级明确为显式参数 > 保存值 > en。编辑器每次新启动都显式传当前有效语言；重新打开已运行面板不重置它。未传 config 的库级 Gateway 只改变本次语言，CLI 和编辑器正式启动仍有独立设置文件。
- N9 的 140 条按归属为：29 条无效 Python f-string；96 条在网页目录有直接对应的诊断 / gateway 展示文字；15 条只属于 CLI 或已无引用（含 Breaks、旧网格 tooltip、argparse 帮助）。网页保留有实际展示路径的英文模板，未把 argparse 帮助和无效 f-string 搬进新目录。移除清单在 .godot/i18n-polish-phase4/catalog-cleanup.json。
- 不涉及仿真语义、观测、导出、schema、分析算法或 sim-rl；N5、N6、N10 仍按前序验收留待以后处理。

## 验证与产物

全部本轮临时脚本、日志与人工页面自查产物在 `.godot/i18n-polish-phase4/`，不入库；自动套件仍不输出截图。

- 局部 gateway / updates / transport 回归：83 passed（25.26 秒；补并发保存和搜索缓存回归前）；新增 i18n 套件最终局部运行 14 passed（7.62 秒）。
- 局部 Godot：i18n 47、i18n_ui 119、gateway_launcher_ui 54 checks，均 0 failures。
- 无头 Chrome 页面自查：en ↔ zh_CN，人工原因、角色观测 / 世界事件 / 信号页、人工选择和未应用端口保留、协议原文不翻译、离线切换与逐字节下载、1440×900 和 960×600 两语言页面可视宽度，均通过；无 pageerror。使用临时配置与空闲端口，关闭的仅为自查启动的无头进程。日志 browser-final4.log；脚本 browser_probe.py / browser.cjs。
- 使用说明标签核对：英文 133、中文 163，共 296 处引号引用，未分类 0；含 59 处匹配网页源文 / 中文目录，其他属于编辑器目录、登记名称、模板组合、用户示例数据或文档用语。英文余留汉字仅语言自称、技术文档标题、链接与实际示例数据。见 usage-label-audit.log / .json。
- 完整命令：`SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native`。运行前确认本机在控制台且未锁屏，见 screen-before-native.log；使用真实设置文件前置指纹 real-settings-before.json，前后 SHA-256 与 mtime 完全相同（gateway.json 始终不存在），见 real-settings-after.json。
- 代码冻结清单 verified-sources.json（20 个非文档任务文件），完整验证开始后仅修改正式文档与汇报；最终逐文件 SHA-256 全部一致，清单也覆盖本提交的全部非文档改动。
- 完整验证：129 个 PASS，0 failed suites；pysim 751 passed（180.83 秒）。其中 native_i18n_ui 123、native_gateway_launcher_ui 54 checks，均 0 failures。总日志 verify-native.log，129 份套件日志已复制到本轮 verification/，均无 SCRIPT ERROR / ERROR；汇总 verification-summary.json。
- git diff --check 通过；基线至交付的 editor/core/、pysim/src/pysim/schema.json、docs/sim_protocol.schema.json、docs/scene_format.md 差异为空；pysim/src/pysim/ 除 gateway 外的差异也为空。未改仿真、场景模型、格式或协议。

## 文档同步

| 文件 | 改动 / 核对 |
| --- | --- |
| docs/i18n.md | 网页独立目录、id / args、文字边界、启动优先级、保存与 N9 目录归属；删除尚待网页阶段的旧说明 |
| docs/python_sim.md | --language、gateway.json.language、错误与保存策略、启动参数、网页接口 /api/language；协议 v5 与记录 v2 不变 |
| docs/instruction/usage.en.md | 英文网页实际标签、按钮、模式、记录 / 转发术语、启动参数与即时切换说明；去掉原来的中文网页标签和重复英文解释 |
| docs/instruction/usage.zh.md | 当前中文「语言」选择、启动 / 保存行为、参数；现有中文网页按钮与中文目录对照 |
| docs/architecture.md | GatewayController 的语言参数、设置锁、显示投影与 Journal 边界、网页状态保留；原有启动说明同步 |
| docs/development.md | 正式启动参数、目录与新文字流程、i18n 测试与隔离环境；原有只传 --sim-port 的说明同步 |
| AGENTS.md | 区分编辑器 PO 与网页 JSON 目录，约定 CLI 固定英文和面板测试 / 保存边界 |
| docs/agent/README.md | 更新阶段 4 交接与 N9 状态；保留此前各阶段链接 |

## 交接

完整验证通过，与本报告同提交交付，等待 Claude Code 按 AC-P1、AC-G1 与 N9 独立验收。未修改计划或既有验收单；未推送。
