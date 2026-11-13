# transport-rl-polish：验收

- 任务 ID：transport-rl-polish
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过。AC1–AC11 全部通过；R1 是纯文案问题，已由审查者自行更正并关闭
- 依据：
  - [计划](006-transport-rl-polish-plan.md)（交接提交 b8b47dd）；
  - [执行汇报](007-transport-rl-polish-execution.md)（Codex）。
- Git 基线：sim-front b8b47dd09062b401a1f6a183c04d7eb314517c22；sim-rl 9d05a7b281ac720a0b66b8a6b74d1f659eba6c3e
- 审查目标：
  - sim-front 34443869d757e25144a57a6f4a2ed08e5eed9245（代码、测试、文档、汇报与索引同一提交）；
  - sim-rl 67bd46153202ab389438c69ad2dfd6debea9e2eb（分支已改名为 main）。
- 审查者修复：sim-rl 45a2f4a（R1）
- 下一接手者：用户。任务完成；是否推送由用户决定

## 审查范围

逐行阅读了两个仓库的全部改动：

- **sim-front：** b8b47dd..3444386 共 34 个文件，包括运行器、链路、协议登记、面板投影、基准工具、测试、生成脚本、10 份正式文档与索引；
- **sim-rl：** 9d05a7b..67bd461 共 3 个文件。

对照核实了文档中修改过的事实：节点格式版本确为 9，`close` 动作「关闭地形」确已实现，每 tick 为 60 个单位。

另做八项独立核对：

1. **全套验证：** `./tools/verify.sh --native`。
2. **AC1 基准：** 在 `.godot/` 下检出 b605e43 作为基线工作树，与当前版本「基线、当前」交替各跑 3 次，取中位数。
3. **协议登记变异：** 5 种变异，每种改完立即还原。
4. **Node.js 缺失：** 用不含 node 的 PATH 运行。
5. **钥匙开门示例：** 用文档中的命令重新生成，与已提交的导出比较。
6. **回环接入：** 使用该夹具的无界面套件重复运行。
7. **sim-rl：** 运行默认测试。
8. **两个仓库：** `git diff --check`。

## 结论

**通过。** 计划范围内的各项都已实现，两种内核的输出逐字节不变：

- **transport-perf：** TP-N1–N3、N5、N7–N10；
- **rl-keydoor：** RK-N1、N2、N5–N7。

D5 要求的文档同步已完成。只有一处新写的文字沿用了我此前取整的门槛数值（R1），已由我更正。

**几处实现细节，核对后确认合理：**

- **轮询与推进：** 运行器在每个引擎帧内最多轮询 128 轮，读到输入就返回。`advance` 改为只在没有待回复请求时调用；`advance` 本来就在有待回复请求时直接返回，而 `poll()` 每轮都会冲刷输出，所以接收、推进、发送的顺序和送达行为都不变。
- **活动计时：** 记录在 SimulationLink 中，读入和成功写出（包括部分写入）时更新；编辑器宿主不使用这个值。
- **面板搜索：** 去掉 `view.search` 后，全量与增量记录完全相同，网页脚本中也没有读取方。

## 问题与处置

| ID | 位置与证据 | 处置 | 状态 |
| --- | --- | --- | --- |
| R1 | sim-rl `README.md` 训练吞吐一节新增的说明写「接近此前 59 秒的验收门槛」。计划的门槛是 89 秒的 2/3，即 59.33 秒；「59 秒」是我在阶段 3 执行提示里的取整，[阶段 3 返工计划](003-transport-perf-phase-3-rework-plan.md)已经更正过 | 纯文案修正，按共享流程由审查者核对后直接更正：sim-rl 45a2f4a `[Claude][fix]`，改为「59.33 秒（优化前 89 秒的 2/3）」。只改这一句，没有改动行为 | 关闭 |

## 验收标准

| ID | 结论与证据 |
| --- | --- |
| AC1 | **通过**，独立复测数据见下文：<br>① 快客户端全部 ≥ 门槛且 ≥ 基线的 95%；<br>② 慢客户端的速率和 CPU 达标；<br>③ 空闲 CPU 1.38%；<br>④ 大 hello 不慢于基线；<br>⑤ 基准工具新增 `--slow-ms`、`--large-hello`、`--runner-root`，python_sim.md 写明了用法；<br>⑥ 全套验证中 sim_runner 58 项检查通过 |
| AC2 | **通过**：服务端投影、增量剥离和 panel.js 的搜索文本都已删除；测试改为断言增量记录与全量记录完全相同；浏览器格式化与搜索测试通过 |
| AC3 | **通过**：用不含 node 的 PATH 实测：<br>- 局部 pytest 跳过并给出原因；<br>- 加 `PYSIM_REQUIRE_NODE=1` 时失败；<br>- 设置 `SIM_FRONT_NODE` 后通过；<br>- `./tools/verify.sh pysim` 退出 2 并提示原因。<br>development.md、python_sim.md 和 README 都写明了这项要求 |
| AC4 | **通过**：测试不再扫描源码，改为比较 Schema 枚举、pysim 登记和生成器导出的 `protocol-registry.json`。变异检查结果见下文，5 种全部被拒绝 |
| AC5 | **通过**：提取逻辑合并为 `protocol_contract.documented_values`，两组测试共用；汇报记录修改前后都是 71 个值，且逐项相同 |
| AC6 | **通过**：`accept()` 最多等 5 秒，直到链路读到接入结果（accepted；busy 时等到链路结束）。审查复跑 sim_protocol、sim_runner、interaction_protocol 连续 30 轮全部通过；全套 native 验证中其余 6 个使用该夹具的套件也通过 |
| AC7 | **通过**：`PysimKeyDoorExample.save_project` 由示例命令和生成器共用。用使用说明中的命令重新生成，导出与已提交的 `key_door.simscene.json` 逐字节相同；全套验证中 key-door 用例（30000）仍在覆盖清单内 |
| AC8 | **通过**：只认 `source == signalFormatOut` 的 signal；新增的参数化用例在每一步都插入其他通道的 signal，原来的判定方式会因此在第 1 步就误判到达 |
| AC9 | **通过**：<br>- RK-N7：新增同时终止与截断的断言，含出局的情况；<br>- RK-N6：分支为 main，没有远程；README / AGENTS 改为写明兼容的 sim-protocol v5 与 sim-scene v8；<br>- RK-N5：演示目录统一为 `.godot/examples/key-door`，并写明填好 uv 路径后点「运行」会自动启动面板；<br>- TP-N10：写入训练吞吐一节；<br>- 测试：`uv sync --locked` 通过，`uv run --locked pytest` 61 passed |
| AC10 | **通过**（R1 已更正）：<br>- roadmap.md 改为把 signal-gateway、gateway-hub 阶段 2 记为已完成，并补上钥匙开门示例、sim-rl、传输优化和中英文说明；<br>- development.md、sim_protocol.md 和 python_sim.md 的等待说明与实现一致；<br>- python_sim.md 新增退避复测一节，保留了 2026-11-12 的原记录；<br>- 接口文档与使用说明中英版的 Godot 数值，都已同步为复测值并注明日期；<br>- 顺带改正了 scene_format.md 里误写的节点格式版本（8 改为 9）。<br>核对清单的结果列在执行汇报中 |
| AC11 | **通过**：`./tools/verify.sh --native` 退出 0，104 个套件全部 PASS，用时 8 分 39 秒；pysim 697 passed；协议覆盖 complete（内部 156、两条面板路径各 55）。两个仓库的 `git diff --check` 都通过 |

不处理的项：TP-N4 的数值说明保持现状，TP-N6 无需处理，RK-N3 / RK-N4 已由 transport-perf 解决，均与计划一致。

## 独立实测

**AC1 基准：**

- **方法：** 机器空闲（93.6% idle），基线工作树 b605e43 与当前版本交替各跑 3 次，每次 `--godot-only --repeats 1 --slow-ms 1 5 --large-hello`，取中位数。
- **结果一致：** 两版本全部运行的服务端轨迹只有 key-door、fps 两种；大 hello 只有一种（1,252,629 字节）。

| 项目 | b605e43 | 当前 | 当前 / 基线 | 要求 |
| --- | ---: | ---: | ---: | --- |
| key-door 直连（次/秒） | 3,018.3 | 3,013.0 | 99.8% | ≥ 2,500 且 ≥ 95% |
| key-door 经面板 | 1,995.6 | 1,948.8 | 97.7% | ≥ 1,800 且 ≥ 95% |
| fps 直连 | 3,232.0 | 3,256.9 | 100.8% | ≥ 2,500 且 ≥ 95% |
| fps 经面板 | 2,167.0 | 2,159.0 | 99.6% | ≥ 1,800 且 ≥ 95% |
| 慢客户端 1 ms：速率 | 739.0 | 721.0 | 97.6% | ≥ 95% |
| 慢客户端 1 ms：运行器 CPU | 32.8% | 25.2% | 77.0% | — |
| 慢客户端 5 ms：速率 | 186.5 | 178.8 | 95.9% | ≥ 95% |
| 慢客户端 5 ms：运行器 CPU | 19.4% | 7.75% | 39.9% | ≤ 40% |
| 空闲 10 秒 CPU | 2.26% | 1.38% | — | ≤ 5% |
| 大 hello 送达（毫秒） | 95.4 | 92.6 | 97.1% | 不高于基线 |

- **结论：** 全部达标，与 Codex 的结果（5 ms 档 CPU 38.4%、速率 95.5%）一致。
- **余量：** 慢客户端两项都只有零点几个百分点，见非阻塞 N2。

**协议登记变异：** 每次修改后立即用 `git checkout` 还原，结束时工作区干净。

| 变异 | 结果 |
| --- | --- |
| Godot `finish()` 改为 `_end("editr")` | 生成器在 assert「Unregistered ended reason」处中止，测试报错 |
| Godot 登记删去 `not_waiting` | 生成过程不发该错误，但登记比较失败 |
| Godot 登记删去 `editor` | `finish()` 的 assert 中止生成 |
| pysim 登记删去 `eliminated` | 登记比较失败 |
| pysim 调用点改用未登记的 `not_waitin` | `test_protocol.py` 在构造处 assert 失败 |

**稳定性：** sim_protocol、sim_runner、interaction_protocol 三个套件连续 30 轮全部通过，共 203 秒。

## 非阻塞后续项

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N1 | `test_registered_enums_match_the_schema` 整体依赖 `generated` fixture。单独运行 pytest 又找不到 Godot 时，连纯 Python 的枚举比较（客户端类型、错误码、动作名等）也会一起跳过。完整验证要求 Godot，所以验收不受影响 | 以后拆成两项：Python 侧登记比较不依赖 Godot，Godot 登记另成一项 |
| N2 | 慢客户端两项门槛的余量很小（5 ms 档 CPU 39.9% / 40%，速率 95.9% / 95%），比例 1/14 正是为同时满足两者调出来的 | 以后再改运行器的等待逻辑时，用 `--slow-ms 1 5` 与旧版交替复测 |
| N3 | README、docs/README.md 和 roadmap.md 新增了指向同级仓库 `../sim-rl/README.md` 的相对链接。本机可用，但 sim-rl 没有远程，在 GitHub 上查看 sim-front 时这些链接打不开 | sim-rl 建远程后改为远程地址；在此之前保留「同级独立仓库」的说明即可 |

## 验收证据与交接

审查脚本和日志都在 `.godot/review-transport-rl-polish/`，不入库：

| 核对 | 脚本 | 日志 |
| --- | --- | --- |
| 全套 native 验证 | `./tools/verify.sh --native` | `verify-native.log`、`pysim.log` |
| AC1 交替基准 | `bench_alternate.py 3` | `bench.log`、`bench/`（六份 JSON、日志与 `summary.json`） |
| 登记变异 | 会话内脚本 | `mutations.log` |
| Node.js 缺失 | 会话内命令 | `no-node-verify.err`，结论见上 |
| 钥匙开门示例 | 使用说明中的命令 | 生成目录为 `key-door-check/` |
| 回环接入重复 | 会话内循环 | `fixture-rounds.log` |

- **基线工作树：** 用完已移除，`git worktree list` 只剩主工作区。
- **测试环境：** 测试与基准使用空闲端口和临时目录，子进程保留 HOME 等环境；没有打开浏览器，也没有写入真实设置。
- **卫生检查：**
  - 真实 settings.cfg 仍为 38 字节，修改时间未变；
  - `~/.config/sim-front/` 与 sim-front 根 `Godot/` 都不存在；
  - 没有残留进程，用户的 Godot 编辑器一直在运行；
  - 两个仓库的工作区都干净。

**交接：** transport-rl-polish 验收通过，任务完成。sim-front 没有推送；sim-rl 只有本地 main 分支（67bd461、45a2f4a），没有远程。
