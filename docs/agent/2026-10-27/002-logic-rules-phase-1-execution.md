# logic-rules：阶段 1 执行汇报

- 任务 ID：logic-rules
- 日期：2026-10-27（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 实现完成，待验收
- 依据：用户授权「开始阶段 1，按 docs/agent/2026-10-27/001-logic-rules-plan.md 执行」；[计划](001-logic-rules-plan.md)，交接提交 `3e8e6d4dc9ef0408d873ca43e890a8a304458eb1`。
- Git 基线：`3e8e6d4dc9ef0408d873ca43e890a8a304458eb1`（承接 python-sim 阶段 3 验收）。
- 审查目标：实现、测试、正式文档和本报告同提交；由本报告引入提交解析实际 head。
- 范围：阶段 1 的格式、登记、运行语义、协议、pysim 同步、只读摘要和 Script 编辑；阶段 2 的规则行表单、引用组、模板、转到与快速新建未实施。
- 下一接手者：Claude Code（阶段 1 验收）。

## 完成与证据

| AC | 实际结果与证据 | 状态 |
| --- | --- | --- |
| AC1.1 | 节点 / 项目 / 导出 / 协议为 8 / 8 / 7 / 4，旧版本入口拒绝，F5 为 workspace_preview_v8。固定分类改为 rule，首个规则 id 为 rule_1；schema 含 logic | 已实现，待验收 |
| AC1.2 | 移除旧四类节点、实体事件槽及相应专用控件；新增 rule 与 signalCli，noticeCli 的数量上限和启用含义保留。NodeTypes、菜单、默认值、导出与文档一致 | 已实现，待验收 |
| AC1.3 | LogicTypes 的 14 个可信模块登记八种时机、三种条件和三种动作；logic_rows 按类别校验字段及 PropertySpec 参数，signal_payload 在场景边界按目标格式校验。列表限制、整数范围、必填 / 可空 / 已加载引用、payload、完整路径与行号、深度冻结和第二次保存均有检查 | 已实现，待验收 |
| AC1.4 | 行内引用沿用事务删除保护，具名提示使用「规则」并保留具体参数路径。状态套件和真实 UI 验证失败后节点身份、历史、草稿不变，以及状态栏 / 画布 / Output 一致 | 已实现，待验收 |
| AC1.5 | 时机按规则文档顺序分派、同次去重、条件全部成立后计数；every 多间隔、执行上限、开关门、区域进出、出局前携带、掉落顺序及重置均已实现。camera 关闭冲突和已摧毁格子的单元检查调用可信公共运行接口 | 已实现，待验收 |
| AC1.6 | 世界事件采用 v4 的 rule / close / signal / area_enter / area_exit 等种类与字段顺序，角色观测仍只含自身 action / enter / exit；open 为当前打开，成功关闭后缩小。协议示例、行为树与交互规则文档已同步 | 已实现，待验收 |
| AC1.7 | 树菜单的「规则」「自定义信号」、noticeCli 上限、中文摘要 / Script 提示、max_runs 输入与撤销、Script 错误定位和重命名刷新已验证；运行页签 / Output 显示中文记录。native 实际按键检查关闭失败的占位者和关门后的填充恢复 | 已实现，待验收 |
| AC1.8 | pysim 的 schema、行校验、logic 模块、内核与投影同步。默认对拍 120 随机 + 34 定点会话、308 回合、13,950 条消息逐字节一致；八个新增规则定点有独立顺序断言。fps 示例按新导出重新生成；CPU / MPS 可选测试 36 项通过 | 已实现，待验收 |
| AC1.9 | scene_format、sim_protocol、behavior_tree、interaction_rules、python_sim、README、architecture、development、roadmap、AGENTS.md 及导航 / 预览说明已更新；新增类型的登记、钩子、pysim / 对拍和文档步骤已写明 | 已实现，待验收 |
| AC1.10 | ./tools/verify.sh --native 的 57 个 headless / 34 个 native Godot 套件共 10,600 项检查、核心 pytest 451 项全部通过；日志无 SCRIPT ERROR / ERROR，git diff --check 通过 | 已实现，待验收 |

## 验证

- Godot 4.7.2，Python 3.12.13；PyTorch 2.14.1，Apple M5 的 CPU / MPS。
- 最终全量命令：`./tools/verify.sh --native`，退出码 0；资源导入、57 个 headless / 34 个 native Godot 套件共 10,600 项检查，以及核心 pytest 451 项（157.37 秒）全部通过。当轮各套件日志无 SCRIPT ERROR / ERROR。总日志 `.godot/logic-rules/full-native.log`，分套件日志 `.godot/verification/`，汇总 `.godot/logic-rules/verification-summary.json`。
- `uv run --project pysim --extra torch --locked pytest pysim/torch_tests -x`：36 项通过，2.96 秒；日志 `.godot/logic-rules/torch-final.log`。新增检查真实 every 开 / 关动作后 global_terrain_blocked 从 1 → 0 → 1；无 NumPy 的既有 PyTorch warning 一条，不影响测试或示例训练 smoke。
- 默认对拍含八个规则定点：logic_pick、logic_destroy、logic_detection、logic_close、logic_fps、logic_capture、logic_every、logic_nochange。分别守住拾取后的携带条件 / 多规则与有序动作、三类摧毁与逐格发生、检测源 / Priority / 区域初始化、多占位者文档顺序与关闭状态、两种交互规则出局前携带及掉落 / 离开、每隔多间隔 / 去重 / 上限、无变化开关不记事件。自定义字段覆盖中文、emoji、U+0001 / U+000B 和空值，断言字段与列表顺序。
- 规则对拍统计还强制检查实际出现全部八种 cause，以及 blocked / success / unchanged 三种关门结果；旧有三种交互规则、随机几何、行为树与协议错误覆盖继续保留。统计在 `.godot/pysim-parity/summary.json`，交付快照 `.godot/logic-rules/parity-summary.json`。
- 在 `.godot/logic-rules/mutations/` 的独立包副本注入十种错误，复用默认规则定点的 `_assert_trace`：上限边界、三种条件忽略、空角色条件误通过、出局任意角色失效、规则逆序、关闭后保留 open、信号字段逆序、掉落先于出局规则，全部被断言检出。未改动工作区源文件；该探针验证定点断言强度，不替代真实 Godot 逐字节对拍。结果 `.godot/logic-rules/mutations.json`。
- 262 个本地文档链接 / 锚点全部有效；14 个 JSON 文档块、27 个 JSON 值（协议示例含 JSON 行）解析通过。`bash -n tools/verify.sh` 和 `git diff --check` 通过；日志 `.godot/logic-rules/links.json`。

## 处置与边界

- 计划 AC1.2 括号仍写「trigger 下」；按同一计划 P1、AC1.1 和固定结构定义实施为 rule 分类下，未保留旧 trigger 分类。
- 删除仅服务于旧节点的 NodeRefsEditor / SignalListEditor 及相邻模板；旧事件 UI 套件改为 logic_rules_ui 并保留其 uid，新增 logic_rules。物品键值、地形表单和通用状态的既有回归继续保留。
- 开发验证发现并修复嵌套规则容器冻结遗漏；改写了旧版本 / 旧字段断言和夹具，补充信号 payload 的规范键顺序。原生像素按实际 8 位色容差核对；可选张量夹具显式设置独立占位与唯一名称。修正后重跑受影响检查。
- camera 目前不会通过动作移动进门：CLI 定点用两个不同 Layer 的角色同时进入已打开地形，验证关门按文档顺序选首个冲突者；camera 与已摧毁格子的关闭分支在 Godot 单元套件通过公共运行接口单独覆盖。
- 没有迁移、兼容分支、用户脚本执行或规则动作连锁；规则执行只写运行副本，不改变项目模型或历史。现有计划与历史交接记录保持冻结。

## 交接

请 Claude Code 以报告引入提交为 head，核对基线以来 AC1.1–AC1.10，重点审查登记是否为唯一格式来源、边界拒绝与冻结、同次时机去重、出局 / 携带 / 掉落顺序、当前打开与关闭占位冲突，以及默认对拍的实际覆盖。阶段 1 验收后，由用户另行授权阶段 2。
