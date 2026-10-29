# signal-gateway：阶段 1 通道与格式执行汇报

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 实现与验证完成，待 Claude Code 独立验收
- 依据：用户授权「开始 signal-gateway 阶段 1，按 docs/agent/2026-10-29/001-signal-gateway-plan.md（计划提交 ca2ccab）执行」；[计划](001-signal-gateway-plan.md)，交接提交 `ca2ccabe789fcabeec63ecae8a70e36225f9887f`；[logic-rules 阶段 2 验收](../2026-10-28/005-logic-rules-phase-2-review.md)（`604ccfb`）。
- Git 基线：`ca2ccabe789fcabeec63ecae8a70e36225f9887f`。
- 审查目标：代码、测试、正式文档与本报告同提交；实际范围为上述基线至本报告的引入提交，由该提交解析真实 head。
- 范围：阶段 1 AC1.1–AC1.9 及 P14；未实施阶段 2 的中间件、TCP 后端或网页面板。
- 下一接手者：Claude Code（阶段 1 验收）。

## 完成与证据

| AC | 实现与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1 | sim-node / sim-project / sim-scene / sim-protocol 升为 9 / 9 / 8 / 5；项目空指纹与 F5 预览同步为 v9。读取入口按版本拒绝旧文件，不迁移 | node_codec / project_storage / project_manager / workspace_preview / scene_export 更新当前版本、旧版本与错误类型断言；schema 副本重新生成 | 已完成，待验收 |
| AC1.2 | signal 下只登记 signalFormatOut（对外信号），完整属性为 name、fields，均 sim=true，字段默认 []，数量不限。旧通道、运行分支与事件已删除；树菜单、引用、模板与快速新建沿用登记 | 原有全类型模型、编解码、存储、导出夹具同步；signal_gateway 显式检查属性、默认值、schema 与数量；UI 实际菜单与多通道创建 | 已完成，待验收 |
| AC1.3 | PropertySpec.keys_from / schema.signal_payload.fields.keys_from="fields" 标记实例声明来源；SceneRules / SignalFields 严格比较 key 序列，缺少、多出或名称 / 顺序错误报 SIGNAL_FIELDS，指向第一个具体 key 并说明通道名称。EditorContext 为未编辑的引用规则也计算真实行号 | signal_gateway 的路径 / 行号与深度冻结、往返断言；pysim 新增 21 项字段测试；Script UI 测试拒绝后全部节点身份、历史、原文不变 | 已完成，待验收 |
| AC1.4 | KeyValuesEditor 提交显式原行对应关系；SceneOps.set_signal_fields 在同一事务同步全部引用规则。新增取默认、删除移除、改名 / 排序保留各动作值；仅改默认值不改已有动作。Script 未同步整体拒绝 | 核心和 native UI 覆盖同一规则两处引用、第二条规则另一份值，逐项增删 / 改名 / 排序 / 默认值修改与单步撤销 / 重做；失败无部分提交、无变化无历史 | 已完成，待验收 |
| AC1.5 | 发送行使用 KeyValuesEditor 固定字段模式，只改值，不提供结构操作。切换目标经 SceneOps.set_signal_target 按同名键保留值并依新声明补默认 / 排序；快速新建与引用同一事务。规则参数中文标签来自可信登记 | signal_gateway_ui / logic_editor_ui / logic_templates_ui 实际键入、跳转、反向引用、模板与快速新建；960×600、1440×900；运行只读；删除保护保留 | 已完成，待验收 |
| AC1.6 | send_signal 统一产生 signal，name 来自通道名称，fields 顺序来自已校验动作；协议删除旧事件。日志为「规则「X」→「通道」：key=value, …」，无字段不加冒号，角色观测保持 action / enter / exit | signal_gateway 核心事件键顺序、空 / 多字段及精确日志；native UI 核对 Output / 运行页签；sim_protocol 完整示例同步为 v5 | 已完成，待验收 |
| AC1.7 | pysim 校验器读取 keys_from 验证实例字段，内核产生相同新事件。新增 signal_fields 定点，同一规则向三个通道发送，覆盖 0 / 2 / 3 字段、顺序、中文、emoji 与控制字符。所有对拍入口记录实际信号覆盖，并逐个核对事件名称与声明键；rl 示例重新生成 | Python 全量 483 项通过；默认真实对拍 120 随机 + 35 定点会话、310 回合、13,970 条服务端消息逐字节一致，10 项信号覆盖齐全；torch 36 项通过，输入 / 张量布局无变化 | 已完成，待验收 |
| AC1.8 | 更新场景格式、协议、Python 使用、README、架构、开发、roadmap、AGENTS；行为树 / 交互规则的现行版本链接与开发底图说明一并同步 | 本地链接 / 锚点 268 处检查有效，现行文档无旧类型残留；历史交接保持冻结 | 已完成，待验收 |
| AC1.9 | 新增 signal_gateway / signal_gateway_ui 并登记 tools/verify.sh，更新原有夹具和当前契约断言 | ./tools/verify.sh --native 退出 0：61 headless + 37 native 套件、11,150 项 Godot 检查；Python 483 项；git diff --check 通过 | 已完成，待验收 |

## 实现说明

- 声明与值分开保存在通道 fields 与动作 payload.fields；没有给字段新增隐藏身份、映射缓存或其他磁盘属性。Inspector 的原行对应关系只属于本次操作，明确区分改名和排序；Script 不猜测对应关系、不自动同步。
- 新增 SignalFields 只承担有序字段检查、默认值 / 同名值重排与显式行同步；SceneOps 组合事务，UI 不直接修改冻结节点。修改默认值时，未变的规则保持原对象身份。
- 字段声明值仍受既有 key_values 单行文本限制；固定发送行隐藏添加 / 删除 / 排序操作并锁定字段名。模板、引用和通道新建继续从 NodeTypes / LogicTypes 登记读取。
- 规则参数补齐中文标签；schema 参数 label 同步到 pysim。格式、协议与参数名单没有兼容分支，旧项目保留在原目录但入口明确拒绝；新预览使用 user://workspace_preview_v9。
- 默认对拍的 signal_coverage 只统计实际世界事件，汇总 signal_features 与 signal_field_counts；要求空 / 多字段、多通道、同规则多目标以及键和值中的中文 / emoji / 控制字符全部实际出现。

## 验证与偏差

- 模型 / 协议局部命令 `./tools/verify.sh scene_model node_codec project_storage scene_export logic_rules editor_state simulation_phase_2 sim_protocol sim_observation interaction_rules` 通过；日志 `.godot/signal-gateway-phase-1/core-local.log`。
- `./tools/verify.sh --native signal_gateway signal_gateway_ui logic_rules_ui logic_editor_ui logic_templates_ui object_signals project_manager workspace_preview node_codec editor_state` 通过；signal_gateway 核心 48 项、新 UI headless / native 各 31 项；日志 `native-local.log`。
- `uv run --project pysim --locked pytest pysim/tests/test_scene.py pysim/tests/test_logic.py -x` 195 项通过；新增 `pysim/tests/test_signal_fields.py` 21 项通过，日志 `python-local.log`、`python-signal-fields.log`。
- 开发中的旧通道 / 版本夹具已按新契约改写。首轮独立 pysim 全量对拍已一致，但 CLI 检查输出断言仍为旧导出版本而失败，已修为 8；最终整轮重新验证，不以这次局部失败声明全量通过。Script 跨节点诊断曾落在第 1 行，补充未编辑规则原文的行号表后，真实 UI 拒绝测试通过。
- `uv run --project pysim --extra torch --locked pytest pysim/torch_tests`：36 项通过、3.09 秒；一个现有环境 warning 为缺少可选 NumPy，未影响测试。日志 `torch.log`。用 Godot 的 PysimRlExample / SceneExport 重新生成 `pysim/examples/fps.simscene.json`。
- 新覆盖统计首次从规则定点入口收取了不含 hello 的回合列表而失败；字节对比与规则断言已执行，已改为读取完整服务端记录。对应整轮主动停止（`full-native-coverage-interrupted.log`），修复后规则套件 42 项通过、11.03 秒（`logic-final-local.log`），再重新运行完整 native。
- 上一完整 native 轮次的 sim_runner 检出 Python TCP 示例仍校验旧协议 4，其余套件通过；已将实际握手检查改为 5，`./tools/verify.sh sim_runner` 44 项通过（`sim-runner-final-local.log`），再重跑完整命令。失败轮日志保留为 `full-native-client-version-failed.log`。
- 最终全量中的 Python：483 项通过、163.14 秒。默认对拍 120 个随机会话 + 35 个定点会话、310 回合、13,970 条服务端消息，`matched=true`、`complete=true`；汇总保存到 `.godot/signal-gateway-phase-1/parity-summary.json`。实际信号字段数量为 0 / 1 / 2 / 3；空字段、多字段、多通道、同规则多目标及键 / 值中的中文、emoji、控制字符共 10 项覆盖全部满足。
- 最终 `./tools/verify.sh --native`：退出 0，无失败套件；61 个 headless 套件 9,150 项检查、37 个 native 套件 2,000 项检查，合计 98 个 Godot 套件、11,150 项检查，资源导入通过；Python 483 项通过。日志 `.godot/signal-gateway-phase-1/full-native.log`，逐套件数与对拍汇总为 `verification-summary.json`；各原始套件日志在 `.godot/verification/`。
- 本次改动 Markdown 的 268 处本地链接 / 锚点有效，`git diff --check` 与暂存差异检查均通过；日志 `.godot/signal-gateway-phase-1/links.json`。计划与前序执行 / 验收单保持冻结。
- 无需产品决策，无额外功能范围。中间件与监控面板仍由阶段 2 承接，必须待阶段 1 独立验收后由用户另行下达执行指令。

## 交接

请 Claude Code 以本报告引入提交为 head，验收 AC1.1–AC1.9：重点独立复核字段不一致的加载差分、Inspector 多规则事务与 Script 拒绝、切换通道同名值保留、事件名称与字段顺序，以及默认对拍能否检出违反新语义的实现。阶段 1 的通过结论由独立验收记录给出。
