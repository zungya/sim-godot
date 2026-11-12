# transport-perf：阶段 2 协议机器可读规范执行汇报

- 任务 ID：transport-perf
- 日期：2026-11-12（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 已执行，待 Claude Code 验收 AC5–AC8
- 依据：用户本轮阶段 2 执行授权；[已确认计划](001-transport-perf-plan.md)，计划提交 `720c87eb828cf4825d84f4563a745f26357d50e3`，D1–D9 已确认；[阶段 1 验收单](003-transport-perf-phase-1-review.md)，提交 `5acef9b762ad0427d34803177e9af1474a5e4871`。
- Git 基线：`5acef9b762ad0427d34803177e9af1474a5e4871`；开始时工作区干净，计划所述用户文档排版已包含在基线中，本次保留。
- 审查目标：基线到引入本报告的同一提交；规范、测试、依赖锁定、正式文档、报告与索引同提交，不预填自身 SHA。
- 下一接手者：Claude Code；验收阶段 2。阶段 3 未开始。

## 完成与证据

| AC | 改动与实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC5 | 新增 [sim_protocol.schema.json](../../sim_protocol.schema.json)，使用 JSON Schema 2020-12；覆盖 5 种服务端消息（含 busy）与 6 种客户端消息，82 个共用/辅助定义涵盖观测、动作、失败原因、按 kind 区分的世界事件和 world.state。 | Draft202012Validator.check_schema 通过；默认测试检查协议/导出版本、消息集合与对象字段封闭性。 | 已完成，待验收 |
| AC6 | 对拍的全部服务端行及内核接受的客户端行接入规范校验；三份文档的 32 个 JSON/JSONC 代码块含 56 个完整 JSON 值，另有 15 个行内协议消息，共 71 个校验值；新增 20 个反例。 | 完整 verify 通过；真实 request 对字段/枚举副本变异的默认测试通过；外部指定两份变异 Schema 后，文档校验均以 ValidationError / 退出码 1 按预期失败。 | 已完成，待验收 |
| AC7 | 代码登记、客户端类型与错误码分派、Godot ended 原因及完整对拍覆盖集合与 Schema 枚举双向比较，多出或缺少均失败。 | 完整覆盖报告 complete=true；11 种世界事件、11 种错误码、9 种动作、4 种动作失败、3 种 ended 原因及其余集合全部相等。 | 已完成，待验收 |
| AC8 | [sim_protocol.md](../../sim_protocol.md) 增加规范性编码规则和 D8 兼容策略；中英接口增加机器可读规范、Python 校验示例、解析与性能说明；更新文档导航。 | `./tools/verify.sh` 全部通过，682 项 Python 测试通过；`git diff --check` 通过。 | 已完成，待验收 |

## 实现与范围核对

- **D7：** 根规范接受外部两个方向的消息，`$defs.serverMessage` / `$defs.clientMessage` 可单独使用。所有当前对象封闭字段；按计划，hello.scene 只约束 format/version，完整内容指向场景导出规范。客户端 actions 是按角色 ID 的动态映射，其值仍受动作枚举约束。运行器 stdout 的 runnerReady 与内部 linkResult 为辅助定义，不加入外部消息集合。
- local/map 的字段结构相同，global 变体必须有 global；事件按 kind 分支并约束条件字段。health 是否存在、观测等级、角色引用、会话状态等跨消息约束由真实对拍上下文核对。文档明确 JSON Schema 无法检查原始编码、键顺序、重复键、整数的原始记号，也不能按任意对象属性实现唯一性；字符串角色列表的重复由 uniqueItems 拒绝。
- **D8：** 服务端新增字段保持协议版本、外部程序忽略未知服务端字段；客户端输入仍严格；删除、改名、改变含义或收紧范围时升级。Schema 的 additionalProperties=false 是当前实现的精确快照，文档明确其与未来同版本服务端字段兼容的关系。
- 编码规则写明 UTF-8 / 无 BOM / LF、紧凑分隔符与现有字段顺序、int64 与每 tick 60 单位、Godot Grisu2 浮点与负零、字符串控制字符转义、禁用 NaN / Infinity / 重复键。现有客户端 BOM、NUL、空白与 CRLF 的接收处理按原文档引用，没有调整接收实现。
- jsonschema 4.26.0 仅加入 pysim 的 dev 测试依赖并更新 uv.lock。默认测试在隔离子进程中阻止导入 jsonschema，仍可加载场景、start 和 actions；pysim 运行依赖仍为空。
- 中英示例补成完整 JSON，字段片段注明对应定义；hello.scene 额外经现有 Scene 加载器验证。保留用户先前的中文表格排版。新增测试由 pytest 自动收集，无须新增 Godot 套件或修改 verify.sh。
- 本次没有修改任何运行时代码、消息、导出格式、仿真语义、pysim.rl、计划或 sim-rl。阶段 1 验收中的非阻塞建议仍留作后续，阶段 3 客户端与训练工作未执行。

## 真实消息覆盖

在先核对真实进程输出与 Session 逐字节相等后，使用同一行校验规范和规范编码；接受的客户端行使用既有公开行解析入口解码后校验。内部链路同时对比 Godot 与 pysim，每条相等输出计一次；面板两种内核分别计数，不能把内部行数再乘二当作独立样本。

| 路径 | 不同场景数 | 服务端行 | 已接受客户端行 |
| --- | ---: | ---: | ---: |
| 内部链路，两种内核逐字节对拍 | 156 | 14,034 | 11,645 |
| 面板 + Godot | 55 | 4,217 | 3,599 |
| 面板 + pysim | 55 | 4,217 | 3,599 |
| Godot 编辑器协议 finish 生成的 ended(editor) | 开始前/开始后两种状态 | 2 | — |

总计校验 22,470 条服务端行、18,843 条已接受客户端行，包含面板拒绝第二连接的真实 busy。生成器新增通过公开 SimulationProtocol.finish 产生的 ended(editor)，补齐客户端结束/全体出局之外的 ended 原因。所有已有随机场景、行为树、逻辑、交互规则、key-door 真实对拍继续通过。

完整集合保存在 `.godot/transport-perf-phase-2/coverage-full.json`。worldEventKind、ownEventKind、serverType、clientType、errorCode、actionName、actionFailure、availabilityReason、rejectionReason、endedReason、logicCause、eliminationCause、observationLevel、faction、facing 与实际覆盖集合完全相同；terrainKind 另与登记选项比较。

## 验证与偏差

| 检查 | 实际结果 | 日志（均未入库） |
| --- | --- | --- |
| 经面板首批真实消息与规范联测 | 12 passed，100 deselected，21.30 s | `.godot/transport-perf-phase-2/first-stream.log` |
| 丰富固定对拍、逻辑与真实编辑器 ended | 60 passed，22.77 s | `.godot/transport-perf-phase-2/rich-streams.log` |
| 规范、枚举、文档、反例、副本变异与依赖隔离（编辑器生成检查由上项及全量覆盖） | 6 passed，1 deselected，0.25 s | `.godot/transport-perf-phase-2/schema-unit.log` |
| 最终 `./tools/verify.sh` | 退出码 0，65 个流程项（含导入与 pysim）全部 PASS，0 failed suites；682 passed，pytest 342.71 s，整条命令墙钟 380.67 s | `.godot/transport-perf-phase-2/verify.log`、`verify.json`；各套件日志在 `.godot/verification/` |
| 外部字段变异：删除 self.properties.position | 文档校验遇到实际 request 后 ValidationError，退出码 1，符合预期 | `.godot/transport-perf-phase-2/mutation-field.log` |
| 外部枚举变异：删除 actionName 的 wait | 同上，退出码 1，符合预期 | `.godot/transport-perf-phase-2/mutation-enum.log` |
| `git diff --check` | 通过 | 提交前执行 |

最初文档校验发现行内 JSON 片段含省略号，不能被标准解析器读取；已把它们改为具体有效值，代码块也补全为消息或注明定义的结构片段，重跑受影响测试及最终全量验证均通过。两次变异失败是故意对副本做的负向验证，正式规范一直保留完整字段与枚举。

全量验证后校对时间说明，明确 elapsed 是距该角色上次请求的时间差；随后重跑上述 6 项规范/文档检查通过，结果仍为 0.25 s。

审查者可在复制的 Schema 上修改后，用以下入口复核，环境变量只改变测试读取的规范路径：

```sh
PYSIM_PROTOCOL_SCHEMA="$PWD/.godot/transport-perf-phase-2/mutants/field.json" /opt/homebrew/bin/uv run --project pysim --locked pytest -x -q pysim/tests/test_protocol_schema.py::test_all_documented_json_blocks_and_inline_messages
PYSIM_PROTOCOL_SCHEMA="$PWD/.godot/transport-perf-phase-2/mutants/enum.json" /opt/homebrew/bin/uv run --project pysim --locked pytest -x -q pysim/tests/test_protocol_schema.py::test_all_documented_json_blocks_and_inline_messages
```

端口由原有测试夹具分配空闲端口，保留 HOME 等环境；未打开真实浏览器、未写真实设置。结束后相关 gateway / connect / run_sim / verify 进程无残留；`~/.config/sim-front/` 与项目根 `Godot/` 不存在。真实 settings.cfg 的大小 38 字节、mtime `2026-11-08T08:45:20.600402+00:00` 与执行前一致；仅核对文件元信息。sim-rl 工作区保持干净。

本阶段没有重新运行基准、训练、torch 或 native/display 验证：本次仅规范、文档与测试，无运行时/UI/RL 改动；接口中的吞吐引用阶段 1 已验收数据，没有把规范校验的测试用时当作吞吐测量。

## 交接

代码范围为基线 `5acef9b762ad0427d34803177e9af1474a5e4871` 到本报告引入提交。请 Claude Code 按 AC5–AC8 独立检查 Schema 完整性、文档与编码/兼容规则、真实消息与枚举覆盖、反例和字段/枚举变异，以及 test-only 依赖边界。没有未解决的执行阻塞，也没有请求修改计划。

本阶段按 `[Codex][execute] transport-perf: 阶段 2 …` 在 sim-front 本地提交，不推送；提交后停止，等待 Claude Code 验收。
