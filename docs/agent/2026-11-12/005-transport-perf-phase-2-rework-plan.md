# transport-perf：阶段 2 返工计划

- 任务 ID：transport-perf
- 日期：2026-11-12（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：返工（阶段 2）。规范本身、编码规则与兼容策略、真实消息与枚举核对符合要求；R1–R4 修复后复审
- 依据：
  - [计划](001-transport-perf-plan.md)（交接提交 720c87e，用户确认 D1–D9）；
  - [阶段 1 验收单](003-transport-perf-phase-1-review.md)（5acef9b）；
  - [阶段 2 执行汇报](004-transport-perf-phase-2-execution.md)（Codex）。
- Git 基线：5acef9b762ad0427d34803177e9af1474a5e4871
- 审查目标：85d137e6d96da764dd363bbee0d4b6d07fea3e67（Codex 阶段 2 执行提交）
- 下一接手者：Codex（按本单修复 R1–R4，以 `[Codex][rework]` 提交）

## 审查范围

5acef9b..85d137e 共 16 个文件，逐行阅读了以下内容：

- **规范与反例：** `docs/sim_protocol.schema.json`（82 个定义）与 `docs/sim_protocol.invalid.json`（20 个反例）。
- **测试：** `pysim/tests/protocol_contract.py`、`test_protocol_schema.py`，以及 test_parity、test_gateway_parity、conftest 和 generate.gd 的接入改动。
- **依赖：** pyproject 与 uv.lock 的 jsonschema 测试依赖。
- **文档：** sim_protocol.md 的「编码规则」与「机器可读规范与兼容策略」、两份接口文档的改动、文档导航。

另做五项独立核对：

1. **全套验证：** 重跑 `./tools/verify.sh`。
2. **规范变异：** 在规范副本上做 14 个变异。12 个（删字段、删枚举值、放开对象封闭性）用默认规范测试检验；另 2 个只涉及对拍消息流里才出现的结构，用对拍测试检验。
3. **校验耗时：** 测量每条消息的校验时间，以及验证总时长的变化。
4. **接口文档对比：** 与阶段 2 之前的两份接口文档逐段对比。
5. **规范精确度：** 逐个检查所有可选字段与条件规则。

## 结论

**返工。** 规范本身质量很好：

- **规范：**
  - 所有对象都封闭字段；
  - 可选字段（health、reason、world 等）都用条件规则绑定了出现条件；
  - 20 个反例都被拒绝。
- **核对范围：** 对拍的全部真实消息、文档示例与枚举一致性都接入了默认测试。
- **变异测试：** 默认规范测试发现了全部 12 个变异；只在对拍流中出现的字段变异也被发现（枚举变异的情况见 R4）。
- **文档：** sim_protocol.md 新增的编码规则和兼容策略准确，与实现和 D8 一致。
- **依赖：** jsonschema 只出现在测试依赖中，并有隔离测试。

但有两项实质问题和两项小问题需要修复，见下表。

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R1 | **接口文档删掉了示例中的逐字段说明。**<br>`docs/instruction/formatinput-interface.zh.md` / `.en.md` 把示例改成完整 JSON 时，删掉了示例里的解释性注释：每份文档从 34 行减到 9 行，共删去 25 条。<br>删掉的内容包括：<br>① controlled 与 request.agents 按 Priority 升序；<br>② elapsed、episode、time 的含义；<br>③ carried 按拾取顺序；<br>④ 完成第一个动作前 last_action 为 `{}`；<br>⑤ visible_cells 按 y、x 排序；<br>⑥ seen 下各项的含义；<br>⑦ 只有 global 等级才有 global；<br>⑧ fps 规则下多出 health；<br>⑨ state 只在 world_state=true 时出现；<br>⑩ grid、rule、nodes 的含义。<br>其中多数在接口文档的正文里也找不到了，例如「按 Priority 升序」只剩结算顺序那一处，「拾取顺序」完全消失。<br>测试本来就支持 jsonc 注释（校验前去掉注释），保留这些注释不影响 AC6 | 对照 5acef9b 版本，把 25 条说明全部恢复到中英两版。可以写成 jsonc 注释，也可以写进紧挨着示例的正文，两种语言内容对应。<br>不重新引入省略号，所有代码块仍通过规范校验；保留用户的表格排版。<br>**验收：** 审查者逐条比对 25 条说明，并运行文档校验测试 | Codex | 待修复 |
| R2 | **规范校验让完整验证慢了约一倍。**<br>`protocol_contract.py` 对每条真实服务端行，都用 jsonschema 按 `serverMessage` 整体校验。实测每条要 2.3–2.6 ms（30×30 场景要 12.7 ms），对拍共校验 22,470 条服务端行和 18,843 条客户端行。<br>verify.sh 总时长：阶段 1 为 197 秒（pytest 160 秒）；阶段 2 执行汇报为 381 秒（pytest 343 秒）；本次复跑为 380 秒（pytest 343 秒）。<br>每个任务的执行与验收都要多次运行 verify.sh，这个增量会持续累积 | 仍然校验每一条真实服务端行和被接受的客户端行，不抽样，校验结果与现在等价。同时把规范校验带来的额外耗时降到 ≤ 30 秒：同一台机器上 pytest 不超过阶段 1 的 160 秒加 30 秒。<br>**审查实测：** 按 type 直接分派几乎没有提速（7.2 → 7.1 ms，开销在 request 内部）。jsonschema-rs 每条 0.043 ms，快约 170 倍，600 条真实样本上与 jsonschema 结论一致。建议用它作为测试依赖校验消息流；jsonschema 继续用于元规范检查和文档示例。用哪种做法由执行者决定。若引入第二个校验器，需证明它与 jsonschema 在文档示例、反例和真实消息上的结论一致。<br>**验收：** 审查者复跑 verify.sh 并对比 pytest 时长；在规范副本上删掉只出现在对拍流里的字段或事件分支，测试仍须失败 | Codex | 待修复 |
| R3 | **测试文件的写法与仓库不一致。**<br>`pysim/tests/test_protocol_schema.py` 有大量逗号后不空格、冒号后直接接语句、单行多语句的写法，例如 `for index,item in enumerate(value):visit(item,(*path,index))`、`count+=1`、`if definition=='message':Draft202012Validator(...)`。仓库其他 Python 文件（包括同目录的 test_transport_perf、protocol_contract）都是常规空格与换行 | 只调整格式与换行，使写法与同目录其他测试一致，不改变测试行为 | Codex | 待修复 |
| R4 | **枚举比较可能被静默跳过。**<br>`protocol_contract.Coverage.assert_complete` 只在 `complete` 为真时才比较枚举，而判断用的是写死的用例数：内部链路 ≥ 随机数 + 36，经面板 ≥ 55。只要以后固定用例减少，或个别对拍用例没有运行，verify.sh 仍会通过，AC7 的保证就不再生效，而且没有任何提示。<br>**实测：** 在规范副本中只删去 worldEventKind 的 area_exit。完整运行全部 pysim 测试时，这个变异在结束时被发现（682 passed、1 error，退出 1），说明 AC7 目前有效。但只运行 test_parity 与 test_gateway_parity 时，内部链路只有 147 个用例（阈值 156），枚举比较被静默跳过，285 项全部通过，变异存活。执行汇报的完整覆盖恰好是 156 / 55 / 55，与阈值完全相等 | 完整运行（`PYSIM_REQUIRE_GODOT=1`，即 verify.sh）时覆盖不完整应直接失败。完整度按实际用例清单计算（随机数与 generate.gd 产生的固定用例），不写死数字。局部运行仍只写报告。<br>**验收：** 审查者在副本中去掉一个对拍用例再完整运行，必须失败 | Codex | 待修复 |

非阻塞，记为后续整理项，本次不处理：

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N7 | `test_registered_enums_match_the_schema` 通过解析源码的 AST、用正则匹配 GDScript 的 `_end("…")` 来取得枚举来源。重构这些代码时，测试容易随之失效 | 以后把错误码、ended 原因等集中成常量登记，测试直接读取 |

## 验收证据与交接

**全套验证：** 本次复跑 `./tools/verify.sh` 退出 0，0 个失败套件，682 项测试全部通过、没有跳过；pytest 343 秒，总时长 380 秒。

**规范变异：** 12 个变异全部被默认规范测试发现：

- 删除字段：self.position、visible_cells、request.agents、hello.controlled、availableAction.cost；
- 删除枚举值：actionName 的 wait、errorCode 的 busy、endedReason 的 editor、clientType 的 observe、observationLevel 的 global；
- 放开封闭性：self、worldState 改为允许多余字段。

另做两个只在对拍流里出现的变异：

- **删去 dropEvent 的 source：** 对拍测试在 `test_phase_two_fixed[fps_detection_order]` 失败，原因是真实 ended 消息里的 drop 事件没有通过规范校验。
- **只删去 worldEventKind 的 area_exit：** 完整运行全部 pysim 测试时，在结束时的枚举比较中失败；只运行两个对拍文件时存活，见 R4。

脚本是 `.godot/review-transport-perf/schema_mutants.py`，日志在同目录的 `schema-mutants-fast.log` 与 `stream-enum-full.log`。

**校验耗时：** 脚本是 `.godot/review-transport-perf/schema_speed.py`；三种做法的对比脚本是 `schema_speedup.py`，结果见 R2。

**接口文档对比：** 修改前的版本保存在 `.godot/review-transport-perf/interface-zh-before.md` 与 `interface-en-before.md`。

**交接：** 由 Codex 只修复 R1–R4，以 `[Codex][rework]` 提交返工汇报。复审只看修复内容及受影响范围。本次未推送。

## 附录：R1 需要恢复的说明（取自 5acef9b 版本示例中的注释）

**zh（25 条）：**

1. 完整初始场景，结构见下
2. 全部 formatInput 角色的 id，按 Priority 升序
3. 列数、行数、格子边长（米）
4. 地图交互规则，见下
5. 全部对象，按文档顺序
6. 回合号，从 1 开始；每次 reset 加 1
7. 当前时刻（单位）
8. 自上一条 request 以来的全部世界事件，见第 8 节
9. 仅当 start 的 world_state=true 时出现，见第 9 节
10. 本时刻需要决策的 formatInput 角色，按 Priority 升序
11. 角色 id
12. 距该角色上一次被请求经过的单位
13. 该角色的观测，见第 7 节
14. fps 规则下这里多一个 "health": 3
15. 携带物品的 id，按拾取顺序
16. 还没有完成过动作时为 {}
17. 当前视野内的格子，按 y、x 排序
18. 视野内的其他在场角色
19. 视野内仍存在的物品
20. 视野内仍存在的 camera
21. 视野内的已加载地形格
22. 仅 observation_level=global 的角色有 "global": { … }
23. 此刻的动作列表与可用性
24. 该角色自己的事件，自它上一次被请求以来
25. state 仅 world_state=true 时有

**en（25 条）：**

1. complete initial scene, see below
2. ids of all formatInput characters, ascending Priority
3. columns, rows, cell edge in metres
4. map interaction rule, see below
5. every object, in document order
6. episode number, starting at 1; +1 on every reset
7. current time in units
8. every world event since the previous request, see section 8
9. only when start had world_state=true, see section 9
10. formatInput characters that must decide now, ascending Priority
11. character id
12. units since this character was last asked
13. this character's observation, see section 7
14. under the fps rule there is an extra "health": 3 here
15. ids of carried items, in pick-up order
16. {} before the first completed action
17. cells currently in view, sorted by y, then x
18. other present characters in view
19. items in view that still exist
20. cameras in view that still exist
21. loaded terrain cells in view
22. characters with observation_level=global also get "global": { … }
23. the action list and availability right now
24. this character's own events since it was last asked
25. state only with world_state=true

