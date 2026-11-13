# transport-rl-polish：完成遗留项整理与文档同步

- 任务 ID：transport-rl-polish
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：已完成，待 Claude Code 验收
- 依据：[已确认计划](006-transport-rl-polish-plan.md)，交接提交 `b8b47dd09062b401a1f6a183c04d7eb314517c22`；用户授权一个阶段的全部范围。
- Git 基线：sim-front `b8b47dd09062b401a1f6a183c04d7eb314517c22`；性能对照 `b605e435f5c18f41b4e7dae07f7c9b5a8957b6ea`；sim-rl `9d05a7b281ac720a0b66b8a6b74d1f659eba6c3e`。
- 审查目标：sim-front 代码、测试、正式文档、索引与本报告同提交，不预填自身 SHA；sim-rl 提交 `67bd46153202ab389438c69ad2dfd6debea9e2eb`。
- 下一接手者：Claude Code。

## 完成与证据

| AC / 问题 | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 · TP-N1、N3 | 按连续空闲时长增长，最终为 `min(2000, 20 + idle_usec / 14)` µs；读 / 成功写（含部分写）统一在 SimulationLink 记录活动，输出未排空始终 20 µs | 交替各三次基准，见下表；现有 sim_runner 58 项检查在连续 20 轮中通过 | 已完成 |
| AC2 · TP-N2 | 删除 Projection 的 search 拼接、StreamUpdates 的对应剥离，以及 panel.js 的增量 search 赋值；JsonView.matches 搜索和按需详情继续使用原逻辑 | gateway_updates、transport_perf；原始记录 / 回放与浏览器格式化 / 搜索回归 | 已完成 |
| AC3 · TP-N5 | 完整 verify 在缺少 Node.js 时提前失败；SIM_FRONT_NODE 指定路径，并用 PYSIM_REQUIRE_NODE 要求网页测试；局部 pytest 允许带原因跳过 | 隔离 PATH 的缺失 / 跳过 / 强制失败 / 指定路径四项检查；完整验证显式传入 Node 路径 | 已完成 |
| AC4 · TP-N7 | pysim.protocol 集中 CLIENT_TYPES、ERROR_CODES、ENDED_REASONS，面板 busy 引用 ERROR_BUSY；fps 动作使用 FpsRule.ACTION。Godot 登记错误码和 ended 原因，构造时 assert；生成器导出 protocol-registry.json，测试比较 Schema / Python / Godot 登记 | 不再扫描 AST / 协议源码；33 个登记删除对照均被拒绝；非法构造回归与全量真实对拍 | 已完成 |
| AC5 · TP-N8 | 文档 JSON / JSONC 和行内消息提取统一到 tests/protocol_contract.documented_values，两组测试共用 | 修改前后提取的 71 个值逐项相同，仍为 71 条；双校验器等价检查保留 | 已完成 |
| AC6 · TP-N9 | 内部链路 accept 有 5 秒上限，accepted 等到 accepted()，busy 等到 ended()；没有内部链路时保留原来的一次 pump | 使用夹具的 9 个套件连续 20 轮，共 180 次，全部通过（177.27 秒） | 已完成 |
| AC7 · RK-N1 | PysimKeyDoorExample.save_project 共用底图、导入、保存、重载、导出；独立命令与 generate 共用，生成器保留 seed=30000 / scenario / phase | 同一路径重建前后 key-door-case.json 和 scene.simscene.json 字节相同；独立生成命令核对已提交导出；覆盖清单保留 key-door | 已完成 |
| AC8 · RK-N2 | 最短解搜索只认 kind=signal 且 source=signalFormatOut | 默认测试同时覆盖原场景与每步插入其他通道 signal 的场景，最短解仍为 21 | 已完成 |
| AC9 · RK-N5–N7、TP-N10 | sim-rl 增加同时终止 / 截断（含出局）的断言；分支 main；兼容能力、演示目录 / 自动启动步骤、吞吐波动和训练循环说明同步 | uv sync --locked；61 passed（9.25 秒）；README / AGENTS 核对；无网络或超参数调整 | 已完成 |
| AC10 · D5 | 正式文档逐项同步，历史性能表保留，见文档核对表 | 中英说明、版本与运行流程核对；文档 JSON 例子的规范校验保留 | 已完成 |
| AC11 | 完整 native 验证与两仓 diff 检查 | ./tools/verify.sh --native：0 个失败套件，530.00 秒；两仓 git diff --check 通过 | 已完成 |

TP-N4 按计划保留已有测量条件说明；TP-N6、RK-N3、RK-N4 不处理。没有修改导出格式、仿真语义、观测、事件或协议消息，也没有修改 pysim.rl、训练循环、网络或超参数。

## AC1 基准与调参

机器：空闲 Apple M5、10 核、macOS 26.5 arm64、Python 3.12.13、Godot 4.7.2。各正式测量均没有并发 verify.sh、训练或其他测试，常驻应用低负载。基线 / 当前交替各 3 次；每次 seed=0、world_state=true、预热 200 次、计时 3000 次，`--repeats 1`，取三次中位数。快客户端没有固定计算延迟。

| Godot 路径 | b605e43 决策/秒 | 当前决策/秒 | 当前 / 基线 |
| --- | ---: | ---: | ---: |
| key-door · 直连 | 2,952.80 | 2,952.22 | 99.98% |
| key-door · 面板 | 1,916.42 | 1,891.16 | 98.68% |
| fps · 直连 | 3,187.85 | 3,184.34 | 99.89% |
| fps · 面板 | 1,985.31 | 2,018.49 | 101.67% |

直连均 ≥2500、面板均 ≥1800，四项均 ≥基线的 95%。慢客户端在每次随机合法动作前，用 perf_counter 计时自旋模拟固定 1 / 5 ms 计算；只统计 Godot 进程 CPU，不把客户端 CPU 算入。

| 固定计算 | 基线决策/秒 | 当前决策/秒 | 当前 / 基线 | 基线单核 CPU | 当前单核 CPU |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 ms | 735.36 | 704.85 | 95.85% | 34.84% | 25.84% |
| 5 ms | 186.18 | 177.86 | 95.53% | 21.30% | 8.18% |

5 ms 档 CPU 为基线的 **38.40%**（要求 ≤40%）；空闲 10 秒的 CPU 中位数 **2.46% → 1.57%**（要求当前 ≤5%）。

大 hello 由新增 transport_large_example.gd 经事务生成并保存真实项目：100×100 网格，16 层非独占地面，一个 formatInput 角色。每层 cells=10000，符合当前网格与模型约束。完整 UTF-8 行为 **1,252,629 字节**；从接入到读完 LF、不含客户端 JSON 解析的中位数 **97.86 ms → 95.92 ms**，当前不高于基线；两版本和三轮 SHA-256 均为 `28be1a8b7b36d5050b2187216f5428f6a6e964970c1fcea73efb59230c940827`。

普通 key-door（包括两档慢客户端）全部服务端 SHA-256 为 `12e627d1f288f77ba547d38ec4df979c179e615dba9a890d39c56b6703e6a024`；fps 为 `6b7cf5d6a5d47415f0339996285fb7999764acdfe9189a3cdd78dc3c9eda110d`。两个版本、重复样本及同场景的路径全部一致。

调参过程：先测计划建议的 1/16；仅调比例未能同时达到 CPU 与吞吐门槛。最终采用 20 µs 加空闲时长的 1/14；每引擎帧最多执行 128 轮空闲轮询，收到输入立即返回，等待动作时不再重复调用空的 advance / send。每轮仍按 poll → 必要的 advance → send 驱动，与编辑器宿主无关，编辑器仍为 4 tick/s。活动时钟移入链路，读 / 成功写时更新，空轮询不再重复合并时钟。

前期诊断曾用 time.sleep 模拟客户端等待，其在 macOS 上有合并定时与额外延迟；正式 --slow-ms 按 AC1 的「固定计算」使用计时自旋。诊断样本保留在 tuning / candidate 等日志，未混入正式中位数，也未重新训练。

基线隔离复核：初版 --runner-root 只切换 Godot，面板仍加载当前 pysim。已修正为保留原环境并把所选 checkout 的 pysim/src 放到子进程 PYTHONPATH 首位；随后补测面板路径，两版本仍交替各 3 次。panel-comparison.json 记录两侧实际 hub.py 路径。上表面板采用这次完整隔离后的结果；原 formal-*.json 中的面板行不作为最终验收数据。其余直连 / 慢客户端 / 空闲 / 大 hello 不启动面板，不受此问题影响。

产物均在 `.godot/transport-rl-polish/`（不入库）：

- `formal-baseline-1..3.json`、`formal-current-1..3.json`：采用直连、slow_paths、godot_idle、large_hello；同名 stdout / stderr 日志。
- `panel-comparison.json`、`panel-comparison.log`：最终两版本的面板样本与源码路径。
- `benchmark-summary.json`、`summarize_benchmark.py`：最终中位数与全部 AC1 阈值断言。
- `before/`、`generation/`：同一路径重建前后的钥匙开门导出及用例清单。

复跑（当前版；基线加 `--runner-root` 指向 b605e43 工作树）：

```sh
uv run --project pysim --locked python pysim/examples/benchmark_transport.py --godot-only --repeats 1 --slow-ms 1 5 --large-hello --output .godot/transport-rl-polish/current.json
```

两版本交替各执行三次，不与验证并发。基线临时 worktree 在收尾移除，原始结果保留。

## 文档逐项核对（D5）

| 位置 | 改过 / 核对过的内容 |
| --- | --- |
| sim-front README.md | 增加同级 sim-rl 导航与完整验证的 Node.js 要求；核对运行 / 自动面板 / 三类端口、版本和导出命令 |
| docs/README.md | 增加独立 sim-rl 的训练 / 评估 / 演示入口与兼容版本；其他文档导航核对 |
| docs/architecture.md | 核对静态面板组成、SimulationProtocol / SimulationLink / runner / gateway 边界与 pysim 模块；当前说明正确，未改 |
| docs/development.md | 删除过时的排空后 1 ms 等待；写明比例、活动时钟、空闲轮询、Node.js 与 SIM_FRONT_NODE、协议登记与文档提取共用、Python 编码快路径、独立钥匙开门覆盖 |
| docs/sim_protocol.md | 同步当前等待公式和输出未排空行为；核对编码规则、兼容策略、v5 / export8、编辑器 4 tick/s 与 ended；契约未改 |
| docs/python_sim.md | 补 Node.js 要求、D1 复测表、日期 / 机器 / 空闲条件、slow-ms / large-hello / runner-root 用法；2026-11-12 记录原值保留并标为当时策略；核对示例、面板、模块、训练说明 |
| docs/scene_format.md | 核对相关字段 / 格子上限 / 导出8 / 项目与节点9；把示例下方误写的「sim-node version=8」纠正为现有的9，仅修文档，不升版 |
| docs/roadmap.md | 标明 signal-gateway / gateway-hub 全部阶段已完成，手动转发 / 预检 / 外部端口设置不再列为未来；补钥匙开门 / sim-rl / 传输优化 / Schema / 中英文说明；修正已实现关门与整数时间单位的表述，保留未完成方向 |
| docs/instruction/usage.zh.md | 更新 Godot 吞吐、日期 / 空闲机器条件与常见问题数值；核对生成目录、设置 uv 后点运行自动启动面板的流程 |
| docs/instruction/usage.en.md | 与中文版同样更新吞吐 / 日期 / 空闲条件，核对生成与启动步骤 |
| docs/instruction/formatinput-interface.zh.md | Godot 改引本轮 key-door / fps 约 1891 / 2018，pysim 历史数值与日期保留；字段说明与全部 JSON / JSONC 示例未删改 |
| docs/instruction/formatinput-interface.en.md | 同步上述两项 Godot 值和复测日期 / 三次中位数；原字段说明与 JSON 示例保留 |
| sim-rl README.md | 固定 SHA 改为 sim-protocol v5 / sim-scene v8、editable ../sim-front/pysim[torch] 与 torch2.14.1；说明 main；演示统一 `.godot/examples/key-door`、设置 uv 后运行自动启动面板；训练吞吐说明正常负载波动和后续应研究训练循环，历史数据保留 |
| sim-rl AGENTS.md | 核对公开接口、转移 / 终止 / 截断、隔离测试与验证要求；同步 main / 兼容能力，将交接位置说明推广到各任务 |

已按计划的全部关键词检查正式文档；旧 10 ms 策略仅留在明确标注的历史测量中，旧演示目录与分支名仅留在冻结的交接历史中。两仓旧计划 / 验收单未回改。

## 验证、偏差与交接

- `uv sync --locked`（sim-rl）：通过；`uv run --locked pytest`：**61 passed，9.25 秒**。只有本机缺少 NumPy 的既有 torch 警告。日志在 `sim-rl/runs/transport-rl-polish/`。
- 夹具：`fixture-rounds.log` 与 `fixture-rounds/summary.json`，9 套件 ×20 轮全部通过；套件清单按实际使用 SimulationPanelFixture 的脚本发现。
- Node.js：`node-probe.json` 和四份同名前缀日志；不含 node 的 PATH 下，完整 verify 退出2，局部 pytest 跳过，强制网页验证失败；指定真实 Node 路径后测试通过。未卸载 Node，也未修改用户配置。
- 文档 / 登记 / gateway 局部回归：**51 passed，4.03 秒**；`contract-controls.log` 记录 71→71 与33项删除对照。
- `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native`：**0 个失败套件，530.00 秒**；其中 Python **697 passed，168.87 秒**。日志在 `.godot/transport-rl-polish/verify-native.log` 和 `.godot/verification/`。`full-coverage.json` 保留完整覆盖报告：内部156、两端面板各55个用例；逐条校验服务端22,470条、已接受客户端18,843条。
- 最后收紧「editor 只在 Godot 登记」的测试断言后，重新执行登记 / 文档对照：71条值逐项相同，全部33项登记删除变异再次被断言拒绝，正例通过；未改变生产代码。
- 两仓 `git diff --check` 通过；计划、已提交的 key_door 导出、协议 Schema 与 pysim.rl 均无差异。临时 b605e43 worktree 已移除。

sim-rl 路径为 `/Users/zungya/Project/godotProject/sim-rl`；在 **2026-11-13 11:52:34 +08:00**，HEAD 仍为基线 9d05a7b 时，把唯一的 `codex/rl-keydoor` 原地改名为 **main**，没有创建远程。随后本任务只有一个提交 `67bd46153202ab389438c69ad2dfd6debea9e2eb`（完整范围 `9d05a7b..67bd461`）。sim-front 路径为 `/Users/zungya/Project/godotProject/sim-front`，完整范围为 `b8b47dd..本报告引入提交`，代码与本报告、索引同一次提交；最终 SHA 由交接回复提供。

本轮是计划范围内的一次执行，没有修改计划、协议或训练配置，没有推送任何仓库。请 Claude Code 验收 AC1–AC11，特别复核固定计算基准、基线面板隔离、128 轮有界空闲轮询、协议登记保护和文档核对清单。提交后执行者停止，等待验收。
