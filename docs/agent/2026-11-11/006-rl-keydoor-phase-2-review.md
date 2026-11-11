# rl-keydoor：阶段 2 验收

- 任务 ID：rl-keydoor
- 日期：2026-11-11（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 2）。AC5–AC12 全部满足，没有返工项；rl-keydoor 阶段 1–2 全部验收通过，任务完成
- 依据：
  - [计划](002-rl-keydoor-plan.md)（交接提交 f0c8ddc，用户确认 K1–K9）；
  - [阶段 1 验收单](004-rl-keydoor-phase-1-review.md)（4439c41）；
  - [阶段 2 执行汇报](005-rl-keydoor-phase-2-execution.md)（Codex）。
- Git 基线：
  - sim-front：4439c415f194050f613a0e5e898d14a3fc7cf768；
  - sim-rl：新仓库，无前序提交。
- 审查目标：
  - sim-rl `/Users/zungya/Project/godotProject/sim-rl`：根提交 2208971018e8930793ea19db746cc7a2eb7558e9（分支 codex/rl-keydoor，唯一提交，无远程）；
  - sim-front：3253cf1ef5d344d382104917c2f89c950a8731fc（只含执行汇报与索引）。
- 下一接手者：用户（任务完成）

## 审查范围

sim-rl 根提交共 23 个文件，逐行阅读了全部源码、测试与文档：

- **传输：** client、launch、panel_env、batch_env，以及共用的 environment。
- **任务与记账：** tasks/key_door、transitions、encoding。
- **学习：** policy、ppo、evaluate、cli。
- **测试：** 3 个测试文件，共 21 项。
- **文档与配置：** README、AGENTS.md、pyproject 与 uv.lock。

sim-front 的 3253cf1 只有执行汇报和索引两处改动。pysim、仿真语义、协议、导出、计划与阶段 1 文件均未改动，与 K9 和「不做」一致。

另做六项独立核对：

1. **测试：** 在 sim-rl 复跑安装和默认 pytest。
2. **训练：** 复跑三种训练（BatchEnv、面板 4 套、面板 1 套），每次单独运行，避免计时互相干扰。
3. **交叉评估：** 用我复跑得到的检查点，在三种仿真进程上做 5 组评估。
4. **编辑器演示：** 在真实编辑器中操作 AC11，并逐帧读取编辑器自己的内核状态。
5. **吞吐剖析：** 测量面板路径不含训练时的步进速度，并剖析单步耗时。
6. **变异测试：** 在 sim-rl 的副本上做 18 个变异，执行者的工作区不动。

## 结论

**通过。** 依据如下。

| AC | 核对结果 |
| --- | --- |
| AC5 | `uv sync --locked` 成功。pysim 以可编辑方式来自 `../sim-front/pysim`（测试断言了 direct_url），torch 2.14.1 与 sim-front 的锁定版本相同。默认 pytest 21 项通过，耗时 3 秒，含 Godot 对拍，没有跳过。测试后没有残留进程；`~/.config/sim-front` 不存在；Godot 用户设置文件的修改时间仍为 2026-11-08 16:45，未被改动 |
| AC6 | 两个测试走真实面板加 pysim connect：<br>① 随机策略跑 5 个回合，每次到时间上限后 end → ended → reset；<br>② 最优序列到达目标后 end → ended → reset，最后 close 并读到 EOF。<br>两者都没有收到协议 error。出局分支有单元测试，确认不会多发一次 end。客户端会核对 hello 的协议与版本；收到 error 时记录日志并抛出；close 后一直读到 EOF，不做半关闭。这些行为各有测试 |
| AC7 | 最优序列分别经「面板 + pysim」和「面板 + Godot」两条路径，与 BatchEnv 逐步比较。每个决策点上，观测的全部字段（含掩码）、奖励、折扣、终止标记和 world 都完全相等，reset 之后再次对齐 |
| AC8 | 复跑 BatchEnv 16 个环境：用时 45.0 秒，51,200 次决策，25 次更新，贪心 21 步，最近 50 回合成功率 98%。与汇报（46.1 秒）相比，决策数、更新次数和贪心动作序列逐项相同 |
| AC9 | 复跑面板 4 套（rollout 512）：用时 91.9 秒，61,440 次决策，贪心 21 步，成功率 98%，每秒 668 次决策。复跑面板 1 套（rollout 2048）：用时 88.9 秒，51,200 次决策，成功率 96%，每秒 576 次决策。两项都与汇报一致。汇报保留了单套 rollout 512 首轮失败的完整产物（300 次更新、277 秒、成功率 0%），我核对了它的曲线；K7 对单套不设门槛 |
| AC10 | 交叉评估 5 组，每组 3 回合全部成功，每回合都是 21 步、time=1260、恰有 1 条目标信号：<br>① BatchEnv 训出的策略，在「面板 + pysim」与「面板 + Godot」上的评估结果 JSON 完全相同，动作序列也与它在 BatchEnv 上的贪心序列相同；<br>② 面板 4 套训出的策略在 BatchEnv 上成功，在「面板 + Godot」上的动作序列也与 BatchEnv 相同；<br>③ 单套训出的策略在 BatchEnv 上成功 |
| AC11 | 真实编辑器中实际操作，15/15 通过，详见下文 |
| AC12 | README 写了安装、两条训练路径、四种评估方式、生成项目与编辑器演示、输出与退出码，以及常见问题。AGENTS.md 写明公开接口、策略输入边界、按角色记账、进程卫生与验证要求。`sim-rl --help` 运行正常 |

**代码审查要点（汇报指定的重点）：**

- **跨请求的奖励归属：** 世界事件按其中的 actor 记到该角色未结的转移上；首次拾取钥匙只奖励一次，reset 时清空。
- **SMDP 折扣：** 用 `γ^(elapsed/60)`，同一个折扣也用于塑形项 `γ^(elapsed/60)·Φ' − Φ`。
- **截断补值：** 先用最终观测算 next_value，再 reset。GAE 只在终止时去掉补值，回合边界处切断累积，不跨回合传播。
- **两条路径的编码：** 共用同一个归一化函数，两个时间特征都除以 60 tick。

## 问题与处置

没有返工项。

下列各条非阻塞，记为后续整理项，本次不处理。阶段 1 的 N1–N2 继续保留：

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N3 | **面板路径的吞吐受客户端解析限制。** 不训练、只用随机动作步进时，1 套每秒 975 次决策，4 套只有 1,073 次，几乎不随套数增长；BatchEnv 16 个环境是 2,784 次。单套剖析：1,500 步共 3.28 秒，其中 2.29 秒（70%）花在 `pysim.json_text.loads`（纯 Python 的严格 JSON 解析器）；等待仿真 0.71 秒，编码 0.16 秒。线程受 GIL 限制，解析无法并行，所以多开几套面板没有加速 | 吞吐优化另立任务时，可以在客户端改用标准库 json 解析（如需检查重复键，可用 object_pairs_hook），或者改为多进程驱动。这是用户已预期的后续工作，本次时间预算余量很大 |
| N4 | **编辑器提前结束时 play 报错不清楚。** 演示过程中如果用户在编辑器点「结束」，会收到 reason=editor 的 ended，它不带 world。`PanelEnv.step` 读取 `message['world']` 时会抛出 KeyError，进程以 traceback 退出 | 以后按 ended 的 reason 区分处理，给出可读的提示 |
| N5 | **README 编辑器演示的写法。** 先写「点运行」，再写「按使用说明启动监控面板」；实际上填好 uv 路径后，点「运行」会自动启动面板。生成目录 `.godot/key-door-demo` 也与 sim-front 使用说明中的 `.godot/examples/key-door` 不同 | 以后统一两边说明 |
| N6 | **仓库约定。** sim-rl 的唯一分支是 `codex/rl-keydoor`；README 写死了 sim-front 的基线 SHA | 以后建远程时考虑改用 main，并把基线说明改成「兼容的 sim-front 版本」 |
| N7 | **测试覆盖。** 变异测试中唯一存活的是：转移同时终止和截断时，截断标记不再清除。调用方本来不会同时传入两者，PPO 也只读终止标记，所以对训练没有影响，只影响汇报用的截断标记 | 可补一项单元断言 |

## 验收证据与交接

**训练与评估复跑：**

- **训练：** 都从 sim-rl 根目录运行，命令与汇报相同，输出目录换成 `runs/review-batch`、`runs/review-panel-4`、`runs/review-panel-1-long`。每次运行后 `pgrep -fl "pysim.gateway|pysim connect|run_sim.gd"` 均为空。
- **交叉评估：** 输出在 `runs/review-eval-*`，脚本是会话临时目录中的 `cross_eval.sh`。
- **复现性：** 固定 seed 与线程数后，两次运行的决策数、更新次数和贪心动作逐项相同，只有墙钟时间不同。

**编辑器演示（AC11）：**

- **操作方式：** 真实编辑器 headless 运行，用 UIFixture 做真实点击；面板网页由 headless Chrome 经 CDP 真实点击。端口随机取空闲端口，设置文件与面板配置都写到临时路径，打开浏览器的请求只记录不执行。
- **步骤：**
  1. 经「打开项目」对话框打开阶段 1 生成的项目，项目干净、无诊断。
  2. 点「运行」，面板自动启动并接入。
  3. 在面板网页点「外部程序」。
  4. 运行 `uv run --project <sim-rl> --locked sim-rl play runs/review-batch/policy.pt --port <外部端口>`。
- **结果：**
  - play 以 0 退出，21 次决策后收到唯一一条「到达目标」信号。
  - 逐帧读取编辑器自己的内核：tick 7 在 (2,1) 拿到钥匙，门同时打开；tick 14 带着钥匙经过门 (6,4)；tick 21 停在目标点 (10,1)。
  - 面板记录了 ended（reason=client，time=1260），编辑器结束本次运行，项目仍然干净。
  - 停止后没有残留进程，`~/.config/sim-front` 从未创建。
- **记录：** 结果在 `.godot/review-rl-keydoor/editor_play.txt`，逐帧轨迹在 `editor_play_track.json`，脚本是同目录的 `editor_play.gd`。

**变异测试：** 18 个变异识别了 17 个，覆盖以下部分：

- SMDP 折扣、塑形折扣、事件归属、每 tick 的步数惩罚、出局即终止；
- 钥匙只奖励一次、失败惩罚、势函数的第二段路程；
- GAE 的回合边界与终止补值；
- 时间特征的缩放、截断时机、自然结束后不再发 end、结束后不再要求动作；
- close 读到 EOF、hello 的版本检查、收到 error 时抛出。

存活项见 N7。日志在 `.godot/review-rl-keydoor/mutate_simrl.log`，脚本是会话临时目录中的 `mutate_simrl.py`。

变异脚本给子进程的环境里漏了 HOME，Godot 因此把运行日志写到了 sim-front 根目录下未跟踪的 `Godot/app_userdata/sim-front/logs/`。这是审查脚本的问题，不是产品问题。我核对过目录里只有日志，已经删除；真实设置文件与 `~/.config/sim-front` 都未受影响。

**吞吐剖析：** 脚本是会话临时目录中的 `panel_rate.py` 与 `panel_profile.py`，结果见 N3。

**其他：** sim-rl 根提交与 sim-front 3253cf1 的 `git diff --check` 都通过；sim-rl 没有远程。

**未运行：**

- 汇报未做的可选项：无塑形对照、MPS 对比、count-based 探索。
- sim-front 的 `./tools/verify.sh`：本阶段 sim-front 只有交接文档。

**交接：** rl-keydoor 阶段 1–2 全部验收通过，任务完成。N1–N7 留待以后的整理或吞吐优化任务，需要时由用户另行提出。本次未推送。
