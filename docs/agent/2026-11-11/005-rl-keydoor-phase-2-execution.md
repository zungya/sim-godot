# rl-keydoor：阶段 2 外部 PPO 执行汇报

- 任务 ID：rl-keydoor
- 日期：2026-11-11（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收；阶段 2 实现与执行验证完成
- 依据：用户本轮明确授权阶段 2；[已确认计划](002-rl-keydoor-plan.md)，交接提交 `f0c8ddc`，K1–K9 已确认；[阶段 1 验收单](004-rl-keydoor-phase-1-review.md)，提交 `4439c415f194050f613a0e5e898d14a3fc7cf768`。
- sim-front Git 基线：`4439c415f194050f613a0e5e898d14a3fc7cf768`。
- sim-rl：`/Users/zungya/Project/godotProject/sim-rl`；从不存在的目录初始化独立本地仓库，基线为 unborn（无前序提交）；分支 `codex/rl-keydoor`，无 remote。
- sim-rl 全部提交：`2208971018e8930793ea19db746cc7a2eb7558e9`（根提交，`[Codex][execute] rl-keydoor: 实现阶段 2 双环境 PPO、协议测试和交叉评估`）。审查范围为该根提交全部 23 个文件。
- sim-front 审查范围：基线之后引入本报告的提交，仅本报告与 `docs/agent/README.md`；本报告不预填自身 SHA。
- 下一接手者：Claude Code，独立验收 AC5–AC12。

## 完成与证据

| AC | 改动与实际结果 | 验证证据 | 状态 |
| --- | --- | --- | --- |
| AC5 | 新 uv 工程，Python 3.12；editable `../sim-front/pysim[torch]`，torch 2.14.1。默认 pytest 21 项通过；启动失败也回收进程。 | `sim-rl/runs/uv-sync-final.log`、`runs/pytest-final.log`；依赖 direct_url 断言；最终环境清理清单。 | 已完成，待验收 |
| AC6 | 随机策略经真实面板+pysim 跑 5 个截断回合；0 协议 error；目标 end→ended→reset、时间上限 end→ended→reset、close→EOF 均覆盖。自然 eliminated 分支有单元测试。 | `tests/test_environments.py`、`tests/test_client.py`；真实 socket 的分片、非法 hello、error 记录、断线和关闭测试。close 在刚 reset 的回合还会收到一条 ended，客户端继续读到 EOF。 | 已完成，待验收 |
| AC7 | 阶段 1 的 21 步序列逐步比较 BatchEnv 与面板（pysim、Godot 两种仿真）：ObservationBatch 全字段（含掩码）、奖励、折扣、终止标记、world 与目标识别完全相等；reset 后再次对齐。 | `test_optimal_exact_parity` 两种参数都实际运行。另测截断的最终张量、多角色部分请求、busy 角色 observe 与失败批次不推进。 | 已完成，待验收 |
| AC8 | BatchEnv 16 个环境，46.06 秒、51,200 次决策，贪心 21 步；最近 50 回合成功率 98%，低于 600 秒预算。 | `runs/batch/metrics.json`、`curve.csv`、`train.log`、`policy.pt`。 | 已完成，待验收 |
| AC9 | 4 套面板独立从随机权重训练，93.83 秒、61,440 次决策，贪心 21 步；最近 50 回合 98%，低于 1200 秒预算。单套首轮与加长 rollout 的独立训练均完整记录，下表不隐藏失败实验。 | `runs/panel-4/`、`runs/panel-1/`、`runs/panel-1-long/`。 | 已完成，待验收 |
| AC10 | Batch 检查点在面板+pysim 和面板+Godot 各评估 3 回合，全部 21 步成功，两条路径完整 evaluation JSON 相等。面板×4 检查点在 BatchEnv 3 回合也全部成功。 | `runs/eval-batch-pysim/evaluation.json`、`runs/eval-batch-godot/evaluation.json`、`runs/eval-panel4-batch/evaluation.json`、`runs/cross-evaluation.json`。 | 已完成，待验收 |
| AC11 | 原生 macOS 编辑器打开阶段 1 生成的真实项目，通过真实控件点击打开与运行，面板 HTTP API 切外部模式，执行学得的 Batch 检查点 play。第 7 次拿钥匙并开门，第 21 次到 (10,1) 发出唯一预期 signal；end 得到 ended(client,time=1260)，编辑器结束且项目干净。 | `sim-front/.godot/rl-keydoor-phase-2/summary.json`：25 checks / 0 failures / display=macOS；同目录 `editor.stdout.log`、`editor.stderr.log`、`panel-state.json`、`play-process.json`；`sim-rl/runs/editor-play/evaluation.json`。 | 已执行验证；仍由审查者按 AC11 真实操作验收 |
| AC12 | README 包含安装、两条训练路径、Batch/pysim/Godot/已有面板评估、生成项目和编辑器 play、输出与退出码、常见问题。AGENTS 规定公共 API、策略输入边界、SMDP 记账和进程卫生。 | sim-rl `README.md`、`AGENTS.md`；`sim-rl --help` 实际运行。 | 已完成，待验收 |

## 实现边界与 K1–K9 核对

- **K1–K2：** 仅本地 `git init -b codex/rl-keydoor`，没有新建远程；代码只在 sim-rl，计划与汇报只在 sim-front。
- **K3：** 直接加载阶段 1 已提交的 `pysim/examples/key_door.simscene.json`。真实项目由原生成器 `tests/pysim_parity/key_door_example.gd` 生成到 `.godot/rl-keydoor-phase-2/project`；不手写项目或导出场景。
- **K4：** 指定稳定通道 ID `signalFormatOut` 的 signal 才算目标；目标与时间上限都先 end、等待 ended，训练再 reset；play 一回合后 close 并读 EOF。BatchEnv 使用公开 `reset(indices)`。
- **K5：** BFS 从验证后的初始地形、角色碰撞层、钥匙和目标位置计算；门后路径移除该门阻挡。奖励独立于 pysim，无复制内核；事件按 actor 归属累积，首次拾取只奖励一次，reset 清空。塑形为 `gamma ** (elapsed/60) * Phi(next) - Phi(previous)`，目标/出局终止 Phi=0，时间截断保留最终 Phi 和价值 bootstrap。
- **K6：** 2×3×3/32 通道卷积，融合向量后 Linear 256→128，掩码动作头与缺席角色价值掩码。只归一化 time_ticks / elapsed_ticks；策略不读取完整 world。PPO 默认 gamma=.99、lambda=.95、clip=.2、epochs=4、minibatch=256、entropy=.01、lr=3e-4，梯度范数上限 .5；CPU 4 线程。没有调整计划给定的网络或这些超参数。rollout、环境数及单套实验的调整见下节。
- **K7：** Batch 与面板×4 均满足贪心≤23、最近 50 回合≥90%及各自时间预算。单套按计划记录，不设置额外验收门槛。
- **K8：** 仅执行阶段 2；阶段 1 AC1–AC4 依据前序验收，不重做实现。本报告不代替 Claude Code 的验收结论，交付后停止。
- **K9：** editable 引用原 pysim；复用公开 BatchEnv / ObservationEncoder / Scene / Session（Session 仅用于单元夹具）；未访问 pysim 私有成员，未修改 pysim、仿真、协议、导出、已交接计划或阶段 1 文件。未发现本阶段需要 PM 决策的能力缺口。

环境层保留每个角色的 Pending，部分 request 只结算轮到的角色；跨帧的事件归属、elapsed=150 时 gamma^2.5、出局清零与截断 bootstrap 有定点断言。PPO 采样器显式只支持单角色，避免把多角色部分请求误当同步 PPO 样本。

## 训练结果与曲线

Apple M5，Python 3.12，torch 2.14.1，CPU 4 线程，seed=0；各轮从随机初始化权重独立开始，没有用其他路径检查点热启动。用时从训练采样开始计，含 PPO 更新和每 5 次更新的贪心评估，不含 uv/面板/仿真启动。执行期间有少量测试和编辑器验证，数值为实测墙钟值。

| 实验 | 决策数 | 训练用时 | 决策/秒 | 最近 50 回合成功率 | 贪心决策数 | 结果 | 曲线/检查点目录（sim-rl） |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| BatchEnv ×16 / rollout 128 | 51,200 | 46.06 s | 1111.63 | 98% | 21 | 达到 K7 | `runs/batch/` |
| 面板+pysim ×4 / rollout 512 | 61,440 | 93.83 s | 654.78 | 98% | 21 | 达到 K7 | `runs/panel-4/` |
| 面板+pysim ×1 / rollout 512（首轮） | 153,600 | 277.42 s | 553.68 | 0% | 60 | 未达到 K7 | `runs/panel-1/` |
| 面板+pysim ×1 / rollout 2048（调整后） | 51,200 | 89.88 s | 569.65 | 96% | 21 | 达到 K7 | `runs/panel-1-long/` |

各目录均有 `curve.csv`、含完整配置与曲线的 `metrics.json`、`train.log` 和 `policy.pt`；这些产物按要求忽略、不入库。重新检出需按命令复跑。

单套首轮 rollout=512，在 300 次更新预算内没有成功（153,600 决策、277.42 秒，采样成功率 0%，贪心 60 步截断，命令退出 1），保留全部产物。第二轮只将 rollout 改为 2048，仍为 seed=0、随机初始化、相同网络和 PPO 参数，以增加每次更新样本数；输出独立目录，不覆盖首轮。多环境训练 rollout 分别为 Batch 128×16=2048 和面板 512×4=2048。

复跑命令（sim-rl 根目录）：

```sh
/opt/homebrew/bin/uv sync --locked
/opt/homebrew/bin/uv run --locked pytest
/opt/homebrew/bin/uv run --locked sim-rl train --backend batch --envs 16 --rollout 128 --output runs/review-batch
/opt/homebrew/bin/uv run --locked sim-rl train --backend panel --stacks 4 --rollout 512 --output runs/review-panel-4
/opt/homebrew/bin/uv run --locked sim-rl train --backend panel --stacks 1 --rollout 512 --output runs/review-panel-1
/opt/homebrew/bin/uv run --locked sim-rl train --backend panel --stacks 1 --rollout 2048 --output runs/review-panel-1-long
```

训练曲线的 success_50 是最近至多 50 个采样回合；停止达标还要求确实已有 50 回合、并完成当次贪心评估。截断最终状态先计算 next_value，再 reset；GAE 的边界掩码阻止跨回合传播，只有 terminated 清除 bootstrap。

## 交叉评估和编辑器复跑

实际运行：

```sh
uv run --locked sim-rl evaluate runs/batch/policy.pt --backend panel --simulator pysim --episodes 3 --output runs/eval-batch-pysim
uv run --locked sim-rl evaluate runs/batch/policy.pt --backend panel --simulator godot --project /Users/zungya/Project/godotProject/sim-front/.godot/rl-keydoor-phase-2/project --episodes 3 --output runs/eval-batch-godot
uv run --locked sim-rl evaluate runs/panel-4/policy.pt --backend batch --episodes 3 --output runs/eval-panel4-batch
```

Batch 策略的贪心动作是 up×5、right、pick、down、right、down、right、down、right×6、up×3，共 21 次；这与固定对拍序列不同，也是最优路线。两种仿真评估均在 time=1260 收到目标信号，其 payload 为 `目标=目标点`，随后正常 end。每条路径的三次结果稳定相同。

真实项目生成命令（sim-front 根目录）：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- /Users/zungya/Project/godotProject/sim-front/.godot/rl-keydoor-phase-2/project
```

编辑器演示：打开生成项目，选「钥匙开门」，点击运行，在面板切到外部程序模式，执行 `uv run --locked sim-rl play runs/batch/policy.pt --port <面板外部程序端口> --output runs/editor-play`。本次用原生 macOS Godot 4.7.2 的应用场景及 UIFixture 公共真实输入做执行者验证；未打开浏览器，切模式使用面板同一 HTTP API。端口由探针临时分配为 51556 / 51557 / 51558（仿真/外部/HTTP），不占默认端口。审查者仍需按 AC11 自己操作确认。

## 验证、偏差与限制

- 最终 `uv sync --locked` 成功；`uv run --locked pytest -x -q`：21 passed，仅既有缺 NumPy 的 torch warning；没有安装 NumPy。Godot 对拍没有跳过。
- 两仓库 `git diff --check` 通过；sim-front 未运行全量 `tools/verify.sh`：本阶段仅写交接文档，按计划运行 sim-rl 自己的 pytest、真实训练及评估。
- 开发中测试夹具先误把 name 写在导出节点顶层、再把 quota 误当动作耗时；修正为登记属性和 wait.quota 后，多角色断言通过。close 后额外 ended 属协议预期，测试已准确断言。
- 编辑器临时探针先误读 `/api/mode` 返回的层级，再漏写 `area_enter` 事件于断言；两次均立即退出并回收面板，修正探针后 25 项检查全部通过。产品代码、场景和语义未为此修改。
- 自动测试均用临时设置与空闲端口；编辑器在加入场景树、触发 `_ready` 前已把 LocalSettings.path 指向 `.godot/rl-keydoor-phase-2/settings.cfg`。真实 `~/.config/sim-front` 未创建；真实 `user://settings.cfg` 是既有文件，mtime 仍为 2026-11-08 08:45:20 UTC，仅检查文件元数据，未读取内容。
- 最终进程与设置检查见 `sim-rl/runs/hygiene.json`；所有临时产物只在 sim-rl/runs 与 sim-front/.godot，不入库。
- 面板没有任意时刻推进接口；本任务每动作 60 单位、上限 3600，精确对齐请求点。README 明确不将它扩展为任意动作时长和任意上限的精确截断；当前批准任务没有能力缺口。
- 未做可选的无塑形对照、MPS/CPU 对比或 count-based 探索；未训练多角色、未扩展任务、未改计划，两个仓库均未推送。

## 交接

请 Claude Code 审查 sim-rl 的根提交 `2208971018e8930793ea19db746cc7a2eb7558e9` 全部代码及 AC5–AC12 证据，重点复核跨请求奖励归属、SMDP 折扣、截断 bootstrap、双路径编码与真实训练/编辑器演示。sim-front 仅本报告及索引与同一提交交付；通过报告引入提交解析该仓库 head。当前状态是执行完成、待验收；在此停止，不启动后续工作。
