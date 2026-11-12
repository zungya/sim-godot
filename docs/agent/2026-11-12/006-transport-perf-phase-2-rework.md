# transport-perf：阶段 2 的 R1–R4 返工汇报

- 任务 ID：transport-perf
- 日期：2026-11-12（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：R1–R4 已返工，待 Claude Code 复审
- 依据：用户本轮只修 R1–R4 的授权；[返工计划](005-transport-perf-phase-2-rework-plan.md)，交接提交 `2d61873dafd972a28da4ceb11f94f68eaeddecbb`；[原计划](001-transport-perf-plan.md)，提交 `720c87eb828cf4825d84f4563a745f26357d50e3`；[阶段 2 执行汇报](004-transport-perf-phase-2-execution.md)，提交 `85d137e6d96da764dd363bbee0d4b6d07fea3e67`。
- Git 基线：`2d61873dafd972a28da4ceb11f94f68eaeddecbb`，开始时工作区干净。
- 审查目标：基线到引入本报告的同一提交；修复、测试、依赖、文档、汇报与索引同提交，不预填自身 SHA。
- 下一接手者：Claude Code，复审 R1–R4 及受影响的 AC6–AC8。

## 完成与证据

| R ID | 修复与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1 | 对照 5acef9b，在中英两版 hello、scene、request、角色 observation、ended 示例中各恢复 25 条逐字段说明。global 说明改为指向完整 7.3 节，没有重新加入省略号。 | 两版各保留全部 34 条原有说明；代码块解码后的 JSON 值与返工前相同，表格文本不变；71 个文档 JSON 值通过两种校验器。 | 已修复，待复审 |
| R2 | 真实消息流逐行改用预编译并缓存的 jsonschema-rs Draft202012Validator；jsonschema 继续检查元规范、文档和反例。新增测试依赖 jsonschema-rs 0.60.3，运行依赖不变。 | 20 个反例与 71 个文档值逐项核对两种校验器；完整真实流的逐项结论核对通过；最终 pytest 166.65 s ≤190 s。没有抽样或按消息内容跳过校验。 | 已修复，待复审 |
| R3 | 仅调整 test_protocol_schema.py 的空格、换行与排版。 | 与基线版本的 AST 完全相同；原有测试行为不变。 | 已修复，待复审 |
| R4 | 完整模式依据生成器 cases.json 和新增的 key-door-case.json 得到预期场景 ID 集合；面板预期集合与实际测试共用随机子集选择。逐路比较完整 ID 集合，不用写死的数量阈值。 | 默认回归检查漏随机/固定/key-door 场景、漏任一面板内核、数量相同但 ID 错误、未加载清单和枚举不一致；完整模式故意漏 logic_nochange 时，明确报告缺少 ID 20153 并退出 1；完整覆盖时无论是否 verify 都保留枚举比较。 | 已修复，待复审 |

## 实现说明

R1 的中文与英文说明保持对应：包括 controlled/request.agents 的 Priority 顺序、episode/time/elapsed、carried 拾取顺序、初次 last_action、visible_cells 排序、seen 各项、global/health 条件、world.state 条件及 scene 的 grid/rule/nodes。注释使用 jsonc；只去掉解释注释便可校验，消息字段和值保持原样。校对证据在 `.godot/transport-perf-phase-2-rework/format-and-doc-proof.json`。

R2 的快速校验器直接使用同一份未修改的 Schema，以 2020-12 执行完整 serverMessage/clientMessage 定义。每条真实输出仍先核对两种内核逐字节相等，再检查规范编码、结构与原有跨消息约束；每条被接受的客户端输入仍使用公开行解析入口解码后校验。缓存的是编译后的校验器，不缓存校验结果。两种库都只在 dev 测试依赖中，正式接口文档里的 jsonschema 用法不变。

可选的 `PYSIM_SCHEMA_DIFFERENTIAL=1` 会对每条消息同时运行快速校验器和 jsonschema，比较布尔结论后继续正常校验；默认验证使用快速路径。该慢速模式用于证明替换等价，不用于 190 秒性能门槛的计时。

R4 在 `PYSIM_REQUIRE_GODOT=1` 时强制加载真实生成清单，缺失或多出任一路场景立即使会话收尾失败；完整性通过后必做全部枚举集合比较。覆盖报告记录实际/预期数量以及缺失/多出的 ID。不完整的局部运行只写覆盖报告；清单覆盖完整时，普通 pytest 也保留枚举比较。key-door-case.json 是测试生成器的临时元数据，不是项目或场景导出格式。

新增回归集中在 test_protocol_contract.py；R3 指定的原测试文件仅格式变化。没有处理 N7，也没有修改运行时代码、Schema、消息、导出格式、仿真语义、pysim.rl、sim-rl 或已交接计划；阶段 3 未开始。

## 验证与用时

临时证据全部放在 `.godot/transport-perf-phase-2-rework/`，不入库。

| 检查 | 实际结果 | 日志 |
| --- | --- | --- |
| 局部规范/文档/反例/覆盖回归 | 18 passed，1 deselected，0.33 s | unit.log |
| 修复前同机完整 pytest | 682 passed，342.71 s；原执行完整 verify 为 380.67 s，审查者独立复跑亦约 343 / 380 s | [阶段 2 执行汇报](004-transport-perf-phase-2-execution.md)、[返工单](005-transport-perf-phase-2-rework-plan.md)；原日志 `.godot/transport-perf-phase-2/verify.log` |
| 修复后首轮完整 pytest | 694 passed，167.86 s；逐行结构校验累计 1.72 s，完整覆盖为 true | first-verify.log、first-verify-coverage.json |
| 两种校验器核对完整真实流 | 694 passed，344.05 s；22,470 条服务端行与 18,843 条已接受客户端行逐项结论一致，完整覆盖为 true | differential.log、differential-coverage.json |
| 删除 dropEvent.source 的副本 | 真实 fps_detection_order 的 ended 被两种校验器共同拒绝，退出 1 | mutation-drop-source.log |
| 删除 area_exit 事件分支的副本 | 真实随机场景 52 的 request 被两种校验器共同拒绝，退出 1 | mutation-area-exit-branch.log |
| 完整模式省略 logic_nochange 用例 | 693 passed，1 deselected，1 error，162.06 s；退出 1，明确报告 internal 缺少 ID 20153 | omitted-case.log、omitted-case-coverage.json |
| 最终 `./tools/verify.sh` | 退出 0，0 failed suites；695 passed，166.65 s；完整命令 205.46 s，逐行结构校验累计 1.70 s | verify.log、verify.json、verify-coverage.json |
| `git diff --check` | 通过 | 提交前执行 |

最终 pytest 为 166.65 秒，满足 160 + 30 = 190 秒门槛，较阶段 2 返工前缩短 176.06 秒；相对阶段 1 增量为 6.65 秒 ≤30 秒。最终新增 13 项回归，仍校验相同的 22,470 条服务端行和 18,843 条已接受客户端行，覆盖内部 156、面板 Godot/pysim 各 55 个不同场景。上述数字是本次实际结果，完整性判断使用清单中的 ID，不把这些数字写成门槛。双校验器核对与漏用例实验在新增最后一项普通 pytest 枚举比较回归前运行（694 项）；该回归不产生协议行，最终 695 项全量运行中的消息数量保持相同。

首轮完整 verify 的 Godot interaction_protocol 在一次回环 accepted 握手检查失败，对应套件立即退出；pytest 全部通过。保留 first-verify.log，单独重跑该套件 37 项检查通过，见 interaction-protocol-rerun.log。本次没有改动该测试或连接实现；最终全量重跑结果单独记录，不能把首轮命令写成通过。

首次漏跑实验的 --deselect 使用了相对仓库路径，没有匹配以 pysim 为 rootdir 的 node ID，实际仍完整运行 694 项，164.84 s、退出 0；见 deselect-no-match.log。修正为 tests/test_logic.py 的 node ID 后，先用 collect-only 确认 693/694、1 deselected，再运行负向实验；未为此修改实现。

复核命令（仓库根目录）：

```sh
# 全量快速验证与性能门槛
./tools/verify.sh
# 全部真实流的双校验器结论核对（有意运行慢速参考校验）
PYSIM_REQUIRE_GODOT=1 PYSIM_SCHEMA_DIFFERENTIAL=1 /opt/homebrew/bin/uv run --project pysim --locked pytest pysim/tests
# 完整模式故意漏一个场景，预期以覆盖不完整退出 1
PYSIM_REQUIRE_GODOT=1 /opt/homebrew/bin/uv run --project pysim --locked pytest pysim/tests --deselect='tests/test_logic.py::test_logic_cli_parity[logic_nochange]'
```

没有运行基准、训练、torch 或 native/display：本次修复测试与说明，运行时/UI/RL 未改动。测试使用原夹具分配的空闲端口，保留 HOME 等子进程环境；没有打开真实浏览器或写入真实设置。结束后 gateway / connect / run_sim / verify 相关进程无残留，sim-rl 工作区干净。真实 settings.cfg 仍为 38 字节、mtime 2026-11-08T08:45:20.600402+00:00；只核对元信息。~/.config/sim-front/ 和项目根 Godot/ 均不存在。

## 交接

只提交 R1–R4 及相应回归、依赖、说明和索引。请 Claude Code 对照附录逐条复核文档说明，重测默认 pytest 时长，复核双校验器一致性、流内变异拒绝和完整模式漏用例失败；审查范围为基线到本报告的引入提交。以 `[Codex][rework] transport-perf: …` 本地提交后停止，等待复审，不推送。
