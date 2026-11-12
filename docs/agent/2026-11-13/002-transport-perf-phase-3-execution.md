# transport-perf：阶段 3 客户端提速与训练复跑执行汇报

- 任务 ID：transport-perf
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 3 已执行，待 Claude Code 验收 AC9–AC11；单套训练的计时波动完整列于下文
- 依据：用户本轮阶段 3 执行授权；[已确认计划](../2026-11-12/001-transport-perf-plan.md)，提交 `720c87eb828cf4825d84f4563a745f26357d50e3`，D1–D9 已确认；[阶段 2 验收单](001-transport-perf-phase-2-review.md)，提交 `6886a4048580f8bc839d335d035eaf49477babf8`；N4 来自 [rl-keydoor 阶段 2 验收单](../2026-11-11/006-rl-keydoor-phase-2-review.md)。
- sim-front Git 基线：`6886a4048580f8bc839d335d035eaf49477babf8`，开始时工作区干净；本仓仅本报告与代理索引同提交，不预填自身 SHA。
- sim-rl 路径：`/Users/zungya/Project/godotProject/sim-rl`。
- sim-rl Git 基线：`2208971018e8930793ea19db746cc7a2eb7558e9`，开始时工作区干净。
- sim-rl 本阶段全部提交：`726930ebbe99d874a4d036b3a9493106edaf4fa6`，`[Codex][execute] transport-perf: 阶段 3 加速客户端解析并处理编辑器结束`。审查范围为 `2208971..726930e`，共 7 个文件；保持原分支 `codex/rl-keydoor`，没有 remote。
- 下一接手者：Claude Code；独立复核 AC9–AC11，特别复测单套时限。

## 完成与证据

| AC / D | 实现与实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC9 / D9 | Client.receive 改为标准库 json.loads，显式以 UTF-8 解码；完整行、顶层对象、已知 type、error 记录与抛出，以及 hello 的版本/场景/受控角色检查保留。 | 最终 `uv run --locked pytest -x -q`：44 passed，5.41 s，无跳过；含真实 Godot/pysim 与 BatchEnv 的逐步张量、奖励和终止对齐。进程无残留。 | 已完成，待验收 |
| AC9 / N4 | Client.ask 识别 ended(editor)，通过专用 EditorStopped 交给 CLI；PanelEnv 结束当前步进，CLI 输出可读提示、写入 stopped 信息，正常 close/EOF，退出 0。 | 真 socket 及 CLI 子进程覆盖 start/actions/end/reset 四个中止点，以及 ended 后立即 EOF；中止不读取缺失 world，不用旧 world 补结转移，不将当前回合记为成功。 | 已完成，待验收 |
| AC10 | Batch 为 51,200 决策/25 更新；面板×4 为 61,440/30；面板×1 为 51,200/25。全部训练曲线除计时外、贪心完整结果、检查点权重及元数据与原执行和验收复跑完全相同。4 套全部三轮 ≤61 s；单套最终 57.16 s ≤59 s，前三轮 60.00/59.33/59.06 s 超出门槛，均保留。 | baseline.json、training-results.json、training-repeat-results.json、training-final-single.json、checkpoint-equality.json；全部 8 次训练的 metrics / CSV / 检查点。 | 结果不变、末轮时限满足；单套波动待独立复测 |
| AC11 | 三种检查点 × 三条路径各 3 回合，全部 21 步成功；最终单套检查点另复验三条路径各 3 回合，结果同样相同。每份检查点的 pysim/Godot 完整 evaluation.json 逐字节相等。 | 共 36 个成功回合，time=1260；cross-evaluation.json、final-single-evaluation.json 及各 evaluation.json。Godot 项目由阶段 1 生成器生成，导出字节与提交示例相同。 | 已完成，待验收 |

以下产物路径均相对 sim-rl 的 `runs/transport-perf-phase-3/`，按约定不入库。可与原 `runs/batch/`、`runs/panel-4/`、`runs/panel-1-long/` 及对应 `runs/review-*` 目录独立比较。

## D9、N4 与范围核对

- 标准库解析处理正常服务端行；Client 不再调用 pysim.json_text.loads。发送仍使用原 protocol.encode，未调整字段、顺序或编码格式。线程池及并发驱动保留原实现。
- 边界测试增加无效 UTF-8、BOM、缺 LF、尾随内容、语法错误、非对象、未知/非字符串 type、布尔冒充 hello 整数等拒绝；验证跨 UTF-8 多字节字符分片、int64 两端、浮点、控制字符、空容器及未来服务端新增字段的解码。
- EditorStopped 仅处理明确的 ended(reason=editor)。普通协议 error 仍记录并抛出，连接意外断开仍作为错误；自然 eliminated、目标结束与时间截断保留原逻辑。收到编辑器中止时停止后续动作/end/reset，环境不产生一条虚构的最终转移。CLI 的 episodes 只保留已完成回合，stopped 记录 editor 原因、episode、time 与提示；退出 0 表示已处理用户主动中止，目标成功仍看回合 success。
- 中止前尚未收到初始 request，也能提示并清理；中止发生在 actions、end 或 reset 时同样正常收尾。已有端口模式与自起 Stack 共用资源退出路径，关闭保持幂等。正常评估 JSON 没有新增字段，只有中止时附 stopped。
- 初次 `uv sync --locked` 发现锁文件仍记录旧的 pysim dev 元数据。只同步 uv.lock 的该段 requires-dev（jsonschema/jsonschema-rs），随后 locked 同步通过；没有新增 sim-rl 依赖或改变 torch/其他包的版本，torch 仍为 2.14.1。
- README 增加当前训练吞吐的中位数/范围、计时口径、标准库解析边界和编辑器提前结束说明。原 N5–N7 及阶段 2 的 N8–N9 未扩展处理。
- 没有调整网络、奖励、PPO 参数、CPU 线程或 seed；rollout 沿用原批准的 128 / 512 / 2048，环境数沿用 16 / 4 / 1。没有修改 pysim、仿真语义、协议、场景/导出或已交接计划。

## 训练结果与全部计时

Apple M5，Python 3.12.13，torch 2.14.1，CPU 4 线程，seed=0。每轮均从随机初始化权重独立训练，没有热启动。使用原命令与默认 seed，只有输出目录不同。

时间口径与 [rl-keydoor 执行汇报](../2026-11-11/005-rl-keydoor-phase-2-execution.md) 相同：metrics.seconds 从采样开始，包含 PPO 更新和定期贪心评估；不包含 uv/面板/仿真启动。CLI 总墙钟另记在实验汇总（首轮 Batch 46.57 s、4 套 62.81 s、单套 61.31 s；最终单套 58.34 s）。

| 实验目录 | 决策数 | 更新数 | 训练秒数 | 决策/秒 | 最近 50 回合成功率 | 贪心 | 时限核对 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| batch | 51,200 | 25 | 45.56 | 1,123.89 | 98% | 21 | 结果不变，无本阶段新增时限 |
| panel-4 | 61,440 | 30 | 60.18 | 1,020.95 | 98% | 21 | ≤61 s |
| panel-4-repeat-2 | 61,440 | 30 | 59.14 | 1,038.82 | 98% | 21 | ≤61 s |
| panel-4-repeat-3 | 61,440 | 30 | 58.41 | 1,051.95 | 98% | 21 | ≤61 s |
| panel-1-long | 51,200 | 25 | 60.00 | 853.33 | 96% | 21 | >59 s |
| panel-1-long-repeat-2 | 51,200 | 25 | 59.33 | 863.03 | 96% | 21 | >59 s |
| panel-1-long-repeat-3 | 51,200 | 25 | 59.06 | 866.88 | 96% | 21 | >59 s |
| panel-1-long-final | 51,200 | 25 | 57.16 | 895.79 | 96% | 21 | ≤59 s |

原验收复跑用时为 Batch 45.01 s、4 套 91.91 s、单套 88.90 s；原执行轮为 46.06 / 93.83 / 89.88 s。优化后所有非计时结果逐项相同，包括每次更新的 decisions、episodes、success_50、return_50、greedy_success、greedy_decisions 与 loss；不是仅核对最终步数。所有检查点的 format/version、shape、scene 摘要、config，以及每个权重张量均完全相同。

**计时波动不能忽略：** 4 套三次中位数为 59.14 s；单套四次中位数为 59.19 s，原始范围 57.16–60.00 s。单套的最终一轮满足用户 59 s 门槛，前三次没有满足，不能据此承诺每次运行均 ≤59 s；请审查者重点独立复跑。未通过调参数或改变停止条件处理这项差异。

首次机器空闲快照为 90.57% idle，复测前为 90.97% idle，分别存于 machine-before.txt、machine-repeat-before.txt。所有训练串行运行，与 pytest、基准和 verify.sh 分开。独立解析微基准用 2,923 字节真实 request 测得 json.loads(UTF-8 文本) 中位约 10.07 µs，实例解码器约 10.00 µs；没有为这一微小差异增加生产路径，原始数据在 parser-benchmark.json。

每个实验目录都有 `train.log`、`metrics.json`、`curve.csv` 和 `policy.pt`；曲线位置即上表目录中的 curve.csv，metrics.json 同时保存完整曲线与配置。所有轮次包括超过时限的单套实验都保留，没有覆盖原训练或验收产物。

实际三种训练命令（sim-rl 根目录；复跑时更换新的输出根目录）：

```sh
uv sync --locked
uv run --locked pytest -x -q
uv run --locked sim-rl train --backend batch --envs 16 --rollout 128 --output runs/transport-perf-phase-3/batch
uv run --locked sim-rl train --backend panel --stacks 4 --rollout 512 --output runs/transport-perf-phase-3/panel-4
uv run --locked sim-rl train --backend panel --stacks 1 --rollout 2048 --output runs/transport-perf-phase-3/panel-1-long
```

复测命令只替换输出目录为表中的 -repeat-2、-repeat-3、-final；网络与全部超参数未变。每次实际 argv 和 CLI 总墙钟都写入 training-results.json / training-repeat-results.json / training-final-single.json。

## 交叉评估

通过公开 generate_project 调用原 `tests/pysim_parity/key_door_example.gd`，生成到 sim-rl 的 `runs/transport-perf-phase-3/godot-project/`；真实导出与 `sim-front/pysim/examples/key_door.simscene.json` 逐字节相同。项目 UID 为 `ca800000-0000-4000-8000-000000000002`。没有手写场景或修改用户项目。

| 检查点 | BatchEnv | 面板+pysim | 面板+Godot | 两种面板仿真完整 JSON |
| --- | --- | --- | --- | --- |
| batch/policy.pt | 3/3，21 步 | 3/3，21 步 | 3/3，21 步 | 字节相同 |
| panel-4/policy.pt | 3/3，21 步 | 3/3，21 步 | 3/3，21 步 | 字节相同 |
| panel-1-long/policy.pt | 3/3，21 步 | 3/3，21 步 | 3/3，21 步 | 字节相同 |
| panel-1-long-final/policy.pt | 3/3，21 步 | 3/3，21 步 | 3/3，21 步 | 字节相同，且与初轮单套字节相同 |

全部 36 个回合在 time=1260 收到指定通道的唯一目标 signal，字段为「目标=目标点」，return=12.994000099599361；terminated=true、truncated=false。每个回合的完整结果与相应训练日志的 greedy 相等；三条路径共用原策略输入和奖励，不用 world 给策略新增输入。

初始矩阵产物为 eval-{batch,panel-4,panel-1-long}-{batch,pysim,godot}/evaluation.json；最终单套为 eval-final-single-{batch,pysim,godot}/evaluation.json。汇总 cross-evaluation.json、final-single-evaluation.json 保存逐次命令与结论，checkpoint-equality.json 保存与原执行/验收检查点的比较结果。

评估命令模板（检查点和输出按上表分别替换）：

```sh
uv run --locked sim-rl evaluate runs/transport-perf-phase-3/batch/policy.pt --backend batch --episodes 3 --output runs/transport-perf-phase-3/eval-batch-batch
uv run --locked sim-rl evaluate runs/transport-perf-phase-3/batch/policy.pt --backend panel --simulator pysim --episodes 3 --output runs/transport-perf-phase-3/eval-batch-pysim
uv run --locked sim-rl evaluate runs/transport-perf-phase-3/batch/policy.pt --backend panel --simulator godot --project /Users/zungya/Project/godotProject/sim-rl/runs/transport-perf-phase-3/godot-project --uid ca800000-0000-4000-8000-000000000002 --episodes 3 --output runs/transport-perf-phase-3/eval-batch-godot
```

## 验证、失败处理与环境

- `uv sync --locked` 最终通过，见 uv-sync-final.log；开始时旧锁元数据不匹配的退出已保存在 uv-sync.log，修复仅涉及锁元数据。
- 客户端/N4 局部测试为 31 passed，2.42 s；新增立即 EOF 的用例后，最终默认 pytest 为 44 passed，5.41 s，无跳过，见 pytest-final.log。仅既有 torch 缺 NumPy warning；没有安装 NumPy。
- 解析测试初轮误把旧严格加载器对 U+0000 的替换作为标准 JSON 预期。改为对照传入的原始 JSON 值，保留标准库解码，随后局部和全量通过；失败证据保存在 pytest-fixture-failure.log。临时评估汇总脚本首次用了未装 sim-rl 的宿主 Python，改用 uv 环境后完成全部评估，没有为此改产品代码。
- 两仓 `git diff --check` 通过。sim-front 不运行全量 verify.sh：本阶段仅交接文档，本轮已按 AC9 运行 sim-rl 默认 pytest、真实三种训练和交叉评估；与前序阶段相同，不改 pysim.rl，不另做 torch/MPS 或编辑器 UI 验收。
- 空闲 loopback 端口、每套独立 --config、子进程继承 HOME 等完整环境；未打开浏览器，未读写真实面板配置或设置。真实 settings.cfg 仅核对元信息，仍为 38 字节，mtime `2026-11-08T08:45:20.600402+00:00`；`~/.config/sim-front/` 与 sim-front 根 Godot/ 均不存在。
- hygiene.json 记录没有 gateway / connect / run_sim / train / verify 残留进程，sim-rl 提交后工作区干净。全部日志、曲线、模型与临时项目只放 runs/，没有进入 Git。

## 交接

请 Claude Code 审查 sim-rl 的 `2208971..726930e` 与本仓同报告提交，核对 AC9–AC11、标准库解析边界、N4 中止与关闭路径、非计时训练曲线及权重相等、跨内核 JSON，以及单套 59 s 时限的测量波动。阶段 1–2 依据前序验收，不重做或修改计划。

两个仓库都只做本地提交，不推送。交付后停止，等待 Claude Code 独立验收；本报告的执行结论不代替验收结论。
