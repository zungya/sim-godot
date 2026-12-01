# i18n-polish：阶段 1 对外英文与登记名称执行汇报

- 任务 ID：i18n-polish
- 日期：2026-12-01（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待验收（实现与验证完成）
- 依据：[阶段计划](007-i18n-polish-plan.md)，交接提交 `ac47f92316a8219c93823201344d2e7430e26e3f`；用户仅授权阶段 1。
- Git 基线：`ac47f92316a8219c93823201344d2e7430e26e3f`，`master`，开始时工作区干净。
- 审查目标：代码、测试、正式文档、索引和本报告同一次提交；实际 head 由本报告的引入提交确定，不预填自身 SHA。
- 下一接手者：Claude Code。

## 完成与证据

| AC ID | 实现及可观察结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC-E1 | SimulationProtocol / StrictJson / SimulationLink 与 pysim protocol / json_text / link 的固定消息改英文；gateway 的 link、busy、预检和记录中的固定事件文字同步。错误 code、字段、顺序及协议 v5 不变 | 原协议、link、gateway 与三链路对拍；新增 20 种 StrictJson 错误通过真实 Godot / Python TCP 链路逐字节比较；Unicode 原输入仍按原样回显 | 已完成 |
| AC-E2 | PropertySpec / NodeTypes、LogicTypes、InteractionRules、BehaviorTreePresentation / BehaviorTemplates、AnalysisRules、LocalSettings 的名称与标签固定英文。schema 由 dump_schema 重新生成 | 新增 i18n_contract，递归扫描 schema 与各登记表；schema 与生成文件逐字节相同；原生截图抽查 Inspector、行为树节点和模板、逻辑规则、交互规则、分析规则、设置项 | 已完成 |
| AC-E3 | export_scene / run_sim 自身输出、pysim SceneError 与 check / run / connect、gateway CLI 和公开异常的固定说明改英文；共同调用的文件 / 项目 / 节点诊断同步固定英文 | 新增 test_english_contract：CLI 帮助 / 非法参数、SceneError、JSON 错误、版本及 Unicode 用户数据；原 runner、link、gateway CLI 用例继续检查退出码、stdout / stderr、错误 code 与字段定位 | 已完成 |
| AC-E4 | sim_protocol、formatinput-interface 中英两版与 python_sim 的消息示例 / 文字约定同步；新增 docs/i18n.md 完整分类和术语；导航及 AGENTS 规则更新；行为树 / 交互规则技术文档和中英文使用说明的登记名称同步 | test_protocol_schema 的文档 JSON / JSONC 校验；对照实际登记表生成术语表后人工审读 | 已完成 |
| AC-E5 / AC-G1 | 完整运行 `./tools/verify.sh --native`，包含 pysim、真实对拍、gateway 对拍与原生 UI；检查差异空白 | 124 个 PASS 条目（含导入、77 个 Godot headless 套件、pysim、45 个 native 套件），0 failed suites；pysim 734 passed in 173.32s | 已完成 |

完整协议覆盖：internal `157/157`，panel-godot 与 panel-python 各 `56/56`，无缺失或额外用例，见 `protocol-coverage-full.json`。原三链路总结的 `matched` / `complete` 均为 true；内部主用例为 120 随机 + 35 固定场景，经面板 Godot / Python 各为 20 随机 + 35 固定场景，见 `parity-summary-full.json` 和 `gateway-parity-summary-full.json`。

## 实现与文字归类

### 固定英文与用户数据

1. 协议固定模板全英文，包括非法 JSON / UTF-8、顺序错误、角色 / 动作错误、暂停提示、link / busy；程序继续按 code 与稳定字段判断。没有引入 tr() 或翻译目录。
2. 地图 / 对象名称、信号键和值、未知消息 type 等原输入不翻译。新增测试用 `地图😀`、`角色中文😀`、`用户数据😀` 检查导出、hello 与错误回显；既有中文信号与用户名称测试保留。
3. 节点、项目、导出及协议版本分别仍为 9、10、8、5；gateway 记录仍为 v2。没有新增语言设置或迁移，不修改字段与枚举标识。
4. 本阶段只改变固定文字和标签；仿真调度、动作、事件、观测与导出结构不变，`pysim.rl` 未修改，torch 适配不受影响。

### 两用文字的处理

按计划「机器读取或外部处理的 → 英文」的原则，以下边界文字统一为英文，并记录归类依据：

- StrictJson 同时用于协议与 UI：在来源处保持固定英文。后续界面翻译只能在展示边界处理。
- PropertySpec、NodeCodec、SceneRules、SignalFields、BehaviorTreeData、ProjectStorage、SceneExport，以及其调用的 AnalysisSettings、BasemapLoader / GridCalibration 诊断，会由导出 / 运行工具打印；固定诊断因此一并英文，不让 CLI 混入中文。
- gateway 的公开 HubError / GatewayError / recording 异常、设置读取 / 保存诊断、会进入 JSONL 的事件模板归为对外输出；模式和控制动作参数直接使用稳定的 `manual / external / start / …`，不再插入中文 UI 标签。
- gateway 纯网页显示投影、MODE_LABELS / CONTROL_LABELS、会话状态和接入中的 UI 说明仍保留现状，属于阶段 4。共享给 API / stderr / 记录的文字先固定英文，网页翻译设施本阶段不做。
- pysim 公开的 elimination / drop 可读说明归为库输出，对应的 Godot 来源模板同步英文；用户对象名称及引用不变。分析失败说明仍保留原有步号 / tick / 对象定位，只引用的这部分内核说明变英文，其余分析 UI 文字留待阶段 2。

### 登记表与 UI 适配

- `docs/i18n.md` 列出全部节点属性标签、选项、逻辑规则 / 快速模板、行为树类型 / 分组 / 目标 / 模板、分析规则 / 目标和本机设置项。现有 `destory / canBeDestoryed` 标识保持原拼写。
- 行为树分组名同时用于静态 PopupMenu 节点路径，因此同步 `.tscn` 子菜单名称和 wrap 分组引用；不改变菜单内容与操作语义。
- 英文分析规则名使 Kind 选择框撑宽侧栏，导致原有时间链测试中画布宽度变化。只给该按钮开启 `clip_text`，在选择框 tooltip 与展开菜单保留完整英文；三种选择框的 tooltip 跟随当前选择。时间链原有相机 / 纹理 / 画布尺寸保留断言未放宽。
- 旧测试仅按新固定模板 / 标签更新文字断言和模板名称查找；错误 code、字段路径、版本、回合 / 事件 / 数据内容、历史及对象身份检查保留。特别保留中文用户数据 `目标`、`队伍`、`红方`、`开门通知` 等。

## 验证与产物

全部本地日志 / 探针 / 截图在 `.godot/i18n-polish-phase1/`，不入库。

| 检查 | 实际结果 |
| --- | --- |
| 最终 `SIM_FRONT_NODE=… ./tools/verify.sh --native` | 退出 0；124 个 PASS 条目，0 failed suites；pysim `734 passed in 173.32s (0:02:53)`，见 `verify-native.log` |
| 新增固定英文 JSON 真实链路、gateway、link、协议文档联合检查 | `53 passed in 23.32s`，见 `real-english-parity.log` |
| i18n_contract / strict_json / scene_model / node_codec | 分别 9 / 64 / 791 / 736 checks，0 failures，见 `english-core.log` |
| 动态分析原有回归 | 15,746 checks，0 failures，见 `headless-recheck.log`；除 capture 可读模板关键字外不改算法断言 |
| schema | `dump_schema.gd` 输出与入库副本逐字节相同；SHA-256：`08467960619eb486a36e1f45d1da3ccd43a1f6cba0c4aca4ce51967cdbb2291f` |
| schema 结构核对 | 对照 ac47f92，去掉 label / option_labels / group / suffix 后结构、默认值、范围、引用、模拟标志等完全相同 |
| 截图抽查 | `inspector-1440.png`、`inspector-960.png`、`behavior-templates.png`、`behavior-nodes.png`、`logic-types.png`、`interaction-rules.png`、`analysis-types.png`、`settings.png`；实际标签均来自登记表，其他中文 UI 句子留在后续阶段 |
| 最后一次文档 JSON 复查 | `uv run --project pysim --locked pytest --noconftest pysim/tests/test_protocol_schema.py::test_all_documented_json_blocks_and_inline_messages`：1 passed in 0.09s；无 fixture 的独立文档检查，不改写完整对拍覆盖统计，见 `docs-final.log` |
| `git diff --check` | 通过（空输出） |

环境：Godot 4.7.2 stable（`ed1daf0bf`）、Python 3.12.13，Node.js 用 `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node` 指定。运行 native 前通过 CGSession 确认未锁屏，用进程范围的 `caffeinate -di` 防止验证期间空闲休眠。测试使用隔离项目 / 设置和空闲端口，网页检查使用 Node，不打开真实浏览器。

补充同步 `behavior_tree.md`、`interaction_rules.md` 和中英两版使用说明中实际引用的字段、选项、模板、节点路径和名称；不提前引入界面翻译或改变其他菜单命令。

开发验证期间先发现旧中文断言和行为树静态子菜单引用未同步，逐项修正；另发现长分析标签撑宽侧栏，按上面的最小 UI 适配修复。首轮完整验证在发现 gateway busy 等旧文字断言后停止本次验证进程组，修正测试后重新完整运行；未关闭用户编辑器。最终验证结果与这些调试日志分开保留。没有隐藏失败或删除语义断言。

真实本机 `user://settings.cfg` 在测试前后 SHA-256 与纳秒修改时间核对；`~/.config/sim-front/gateway.json` 未创建。用户原有 Godot 编辑器进程保留，没有关闭。最终再次核对通过；编辑器 PID 76132 保留。

## 交接

仅交付阶段 1。阶段 2 的界面语言、阶段 3 的页签 / 字体 / 黑底图 / 强度帮助、阶段 4 的网页语言均未开始；计划文件未修改，不推送。

请 Claude Code 按 AC-E1–AC-E5、AC-G1 独立验收，重点核对真实消息流的英文模板、schema 副本、用户数据保留、两用诊断的归类与英文标签的 UI 引用。
