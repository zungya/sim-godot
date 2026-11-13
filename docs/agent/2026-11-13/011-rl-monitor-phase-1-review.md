# rl-monitor：阶段 1 验收

- 任务 ID：rl-monitor
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 1）。AC1–AC6 全部通过；阶段 2 等待用户下达执行指令
- 依据：
  - [计划](009-rl-monitor-plan.md)（交接提交 cfdad31，用户确认 D1–D11）；
  - [阶段 1 执行汇报](010-rl-monitor-phase-1-execution.md)（Codex）。
- Git 基线：sim-front cfdad313c327399e7578366186a33a068b696027；sim-rl 45a2f4a1eb679946d4e408bb7e9f97dbcc89a360
- 审查目标：
  - sim-rl fdb412a1a681c0add6f9c7c56746ddae2547e885（本阶段唯一的代码提交，main 分支）；
  - sim-front 8005060185a6686db9f5042330de110e59a4a5a6（执行汇报、索引与说明同步）。
- 下一接手者：用户（决定何时下达阶段 2 执行指令）；阶段 2 由 Codex 执行

## 审查范围

逐行阅读了两个仓库的全部改动：

- **sim-rl：** 45a2f4a..fdb412a 共 42 个文件。按重命名比对，`client.py`、`encoding.py`、`environment.py`、`evaluate.py` 只是挪了位置、内容未变；其余搬迁的文件逐处看过改动。新增的工作区配置、场景登记、检查点、测试与说明全部读过。
- **sim-front：** cfdad31..8005060 的说明同步与索引。

另做七项独立核对：

1. **锁定与测试：** 运行 `uv sync --locked` 和 `uv run --locked pytest`，并比较新旧两版测试项。
2. **依赖方向变异：** 在工具包源码中加入违规内容，确认测试会失败；另在新解释器中确认导入工具包不会加载场景。
3. **命令行实测：** `scenarios`、旧版本检查点、未知场景、缺少场景名。
4. **训练复跑：** 用新命令重新训练三种配置，与原始训练逐项比较。
5. **交叉评估：** 三个新检查点 × 三条路径。
6. **真实面板端到端：** 编辑器结束和正常 play 两组探针，改用新命令后重跑。
7. **锁文件：** 检查 uv.lock 的改动范围。

## 结论

**通过。** 计划的结构、依赖方向、场景登记、检查点版本和行为不变都已实现，并且独立核对属实。

**分工符合 D3：**

- **工具包：**
  - 环境通过 `task_factory` 注入任务；
  - PPO 从 Scenario 取得网络、成功窗口和完成判定；
  - 转移记账改为调用任务的 `new_episode`、`event_reward`、`transition_reward`。
- **场景包：** 时间惩罚与塑形移到 `KeyDoorTask.transition_reward`，运算顺序与原来完全相同。
- **训练结果：** 三种训练与原始结果逐项相同，证明这次搬迁没有引入浮点差异。

## 验收标准

| ID | 结论与证据 |
| --- | --- |
| AC1 | **通过：**<br>- **工作区：** 根目录是虚拟工作区，成员为 packages/sim-rl 和 scenarios/key_door，各自有 pyproject、README 和测试。<br>- **锁定与测试：** `uv sync --locked` 通过；`uv run --locked pytest` 共 72 passed（8.03 秒）。<br>- **测试保留：** 用旧版源码收集测试项比对，原有 28 个测试函数、61 个用例全部保留且用例数不变，另新增 11 项。<br>- **锁文件：** uv.lock 只变了工作区成员与来源，第三方版本没有变化 |
| AC2 | **通过：**<br>- **检查内容：** 依赖测试检查各成员声明的依赖和源码导入（包括字面量形式的动态导入），工具包源码中不能出现钥匙开门的 id、uid、生成脚本名和 23 / 50 / 0.9 这几个阈值。<br>- **变异：** 我在 `evaluate.py` 中分别加入 `import sim_rl_key_door`、`'terrain_3'`、`23`，三次都让测试失败；还原后通过。<br>- **运行时：** 在新解释器中导入工具包的各模块，不会加载场景。<br>- **源码复核：** 工具包源码不含 `signalFormatOut`、`object`、`area` 等节点 id |
| AC3 | **通过：** 只存在于测试中的 test_counter 场景（2×2 场景、动作计数任务、单层线性网络）通过临时 dist-info 真实登记 entry point，再用统一命令完成短训练、保存版本 2 检查点并评估两回合。生产环境中没有登记这个场景 |
| AC4 | **通过：**<br>- `sim-rl scenarios` 输出 key_door；<br>- train / evaluate / play 缺少场景名时，由 argparse 报错并退出 2；<br>- 未知场景显示一行错误「Unknown scenario」；<br>- 用真实的旧版 `runs/batch/policy.pt` 评估时被拒绝，提示「version 2 required, please retrain」；<br>- 场景 id、摘要和尺寸不符的情况都有拒绝测试。<br>旧版本的提示以 traceback 结束（这是 CLI 现有的报错方式），提示本身可读，见 N1 |
| AC5 | **通过**，独立复跑数据见下文：<br>- 三种训练除计时外与原始训练逐项相同，检查点逐张量相同；<br>- 27 个评估回合全部 21 步成功；<br>- 评估结果与此前审查的输出逐字节相同；<br>- 编辑器结束与 R5 的默认回归通过，真实面板端到端也正常 |
| AC6 | **通过：**<br>- **根 README：** 写明结构、快速开始和新增场景的五个步骤；<br>- **工具包 README：** 写明 Scenario、任务、网络、环境、Stack、检查点和 PPO 的接口；<br>- **场景 README：** 迁入任务、奖励、网络、超参数、命令、交叉评估、编辑器演示、常见问题和历史吞吐，命令都已改成新形式；<br>- **AGENTS.md：** 写明目录、依赖方向、任务状态归属和检查点版本；<br>- **sim-front：** README、docs/README.md 和 roadmap.md 同步，并注明监控仍待阶段 2；<br>- 两个仓库的 `git diff --check` 都通过 |

## 独立实测

**训练复跑（AC5）：**

- **条件：** 机器 93% 空闲，串行运行，seed=0，4 线程，使用新命令 `sim-rl train key_door …`，输出到新目录。
- **对照对象：** rl-keydoor 的原始训练 `runs/batch`、`runs/panel-4`、`runs/panel-1-long`。

| 配置 | 用时 | 决策 / 更新 | metrics.json（除计时） | curve.csv（除计时列） | 检查点 |
| --- | ---: | --- | --- | --- | --- |
| BatchEnv ×16 / rollout 128 | 44.97 s | 51,200 / 25 | 相同 | 相同 | 12 个张量相同；元数据只多出 version、scenario_id |
| 面板 ×4 / rollout 512 | 57.71 s | 61,440 / 30 | 相同 | 相同 | 同上 |
| 面板 ×1 / rollout 2048 | 58.65 s | 51,200 / 25 | 相同 | 相同 | 同上 |

三次训练都达到完成判定，贪心策略走 21 步。用时与 transport-perf 时期的数据一致（45.2 / 58.8 / 59.1 秒）。

**交叉评估：**

- **范围：** 三个新检查点，每个在 BatchEnv、面板 + pysim、面板 + Godot 三条路径上各评估 3 回合。Godot 项目由场景包的生成回调创建。
- **成功情况：** 27 个回合全部成功，均为 21 步、time=1260、正常终止。
- **路径一致：** 每个检查点的 pysim 与 Godot 结果逐字节相同，BatchEnv 回合与面板回合也相同。
- **与旧版一致：** 9 份 evaluation.json 与 transport-perf 阶段 3 审查时，旧版命令配旧版检查点得到的评估输出逐字节相同。

**真实面板端到端：** 把 transport-perf R5 的探针改用新命令 `play key_door <检查点> --port`，检查点用本次训练的版本 2。

- **编辑器结束：**
  - **三种停止时机：** 进程内 60/60、CLI 30/30 都正常收尾，退出码 0，并写入 stopped；
  - **重置路径：** 其中 27 次收尾遇到了连接重置，也都正常处理。
- **仍然报错：**
  - **编辑器崩溃：** 进程内 5/5、CLI 3/3，CLI 退出码 1；
  - **内核拒绝：** 进程内 5/5、CLI 3/3，CLI 退出码 1。
- **正常 play：** 10/10 到达目标并退出 0。

## 非阻塞后续项

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N1 | **报错方式不统一：** 检查点版本不符、场景 id / 摘要 / 尺寸不符这类用户可以自行修正的错误，CLI 以 Python traceback 结束，最后一行才是可读提示；而未知场景、缺少场景名显示的是一行用法错误。这沿用了 CLI 原有的报错方式 | 以后整理 CLI 时，把检查点和场景校验失败也改成一行错误提示（`sim-rl: error: …`），协议错误和意外断开仍保留完整报错 |
| N2 | **场景文件是副本：** 场景包内的 `data/key_door.simscene.json` 是 sim-front `pysim/examples/key_door.simscene.json` 的逐字节副本，sim-rl 的测试检查两者相同。sim-front 修改这个示例（例如导出版本升级）时，sim-front 自己的验证发现不了 sim-rl 副本已经过期 | 以后 sim-front 改动钥匙开门示例的任务，要同时更新 sim-rl 的副本并运行 sim-rl 测试；可以在 sim-front 的 python_sim.md 示例一节注明这一点 |

## 验收证据与交接

审查脚本在 sim-front 的 `.godot/review-rl-monitor/phase1/`，产物在 sim-rl 的 `runs/review-rl-monitor-phase-1/`，都不入库：

| 核对 | 脚本 | 产物 / 日志 |
| --- | --- | --- |
| 训练复跑与交叉评估 | `ac5.py` | `train-*`、`eval-*`、`report.json`；`ac5.log` |
| 真实面板端到端 | `probes/editor_stop_probe.py`、`probes/editor_end_probe.py`（R5 探针的新命令副本） | `editor-stop/`；`editor-stop.log`、`normal-end.log` |
| 测试项比对 | 会话内脚本：旧源码只做测试收集 | 结论见上 |
| 依赖变异与命令行实测 | 会话内命令，改动后立即还原 | 结论见上；`v1-check/` |

- **测试环境：** 测试与探针使用空闲端口和临时目录，子进程保留 HOME 等环境；没有打开浏览器，也没有写入真实设置。
- **卫生检查：**
  - 真实 settings.cfg 仍为 38 字节，修改时间未变；
  - `~/.config/sim-front/` 与 sim-front 根 `Godot/` 都不存在；
  - 没有残留进程，用户的 Godot 编辑器一直在运行；
  - 两个仓库的工作区都干净。

**交接：** 阶段 1 验收通过。阶段 2（状态规范与监控面板）等待用户下达执行指令后由 Codex 执行。两个仓库都没有推送。
