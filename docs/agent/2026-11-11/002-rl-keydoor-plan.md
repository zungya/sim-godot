# rl-keydoor：钥匙开门示例场景与独立的外部强化学习程序

- 任务 ID：rl-keydoor
- 日期：2026-11-11（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-11-11 确认默认处理 K1–K9；两个阶段，逐阶段验收）
- 依据：
  - 用户 2026-11-11 的决定：「1. 独立仓库 2. 复用 3. 拿钥匙开门，然后走到目标点触发事件，外部识别到事件返回结束场景模拟好了，根据这个写一下新的场景 demo 好了。4. 都做试试 5. 交给 codex」。
  - 对应的方案：[instruction-docs 执行记录](001-instruction-docs-execution.md)附的吞吐与学习探针，以及上一轮对话中的五层方案。
  - 外部接口：[formatInput 信息接口规范](../../instruction/formatinput-interface.zh.md)、[仿真外部协议 v5](../../sim_protocol.md)、[pysim.rl](../../python_sim.md#pytorch-适配与批量环境)。
- Git 基线：2494f878ec7104f9f6755a055bef2a9bc4d8bf4f
- 下一接手者：用户在 Codex 对话中下达阶段 1 执行指令

## 目标

用一个最简单、但需要真正学习的任务，跑通「仿真 ↔ 外部强化学习程序」的完整闭环，并比较两条训练路径。

1. **阶段 1（本仓库 sim-front）：** 新建示例场景「钥匙开门」。角色要先拿钥匙；拿到钥匙后门打开；角色穿过门走到目标点，触发「到达目标」信号。场景由 Godot 事务生成，提交导出文件，进入默认验证。
2. **阶段 2（新的独立仓库 sim-rl）：** 写外部强化学习程序。
   - **复用：** 观测编码和批量环境复用 pysim.rl。
   - **结束方式：** 程序识别到「到达目标」信号后发 end 结束本回合。
   - **两条路径都训练：** 进程内的 BatchEnv，以及经面板的 TCP。
   - **验证：** 在 pysim、Godot 命令行运行器和编辑器上验证训练好的策略。

## 可行性证据（2026-11-11 实测，Apple M5 CPU）

用 Python 按 K3 的布局搭了原型场景（`.godot/rl-probe/keydoor-prototype.simscene.json`），并用真实内核核对：

- 最短路径是 21 次决策：拿钥匙，门随即打开，第 21 tick 进入目标点、触发信号。拿钥匙前走向门，移动失败，原因是 `blocked`。
- 随机策略 500 回合（每回合 60 tick 上限）0 次成功。
- PPO 不加塑形：61.4 万次决策、5.4 分钟内 0 次成功。
- PPO 加 K5 的势函数塑形：6.1 万次决策、33 秒学会。贪心策略走出 21 步最优解，采样成功率 98%。
- 测试条件：进程内 Session、16 个环境、pysim 编码器（时间特征已归一化）、小 CNN。

**结论：** 这个任务对朴素 RL 是难探索问题，必须加奖励塑形（K5）。加了以后训练只要分钟级。探针脚本在 `.godot/rl-probe/`（不入库），只作参考，不是交付物。

## 默认处理（用户已确认）

| ID | 处理 |
| --- | --- |
| K1 | **新仓库：** `/Users/zungya/Project/godotProject/sim-rl`，与 sim-front 同级，名称 sim-rl。只建本地 Git 仓库，远程由你以后创建 |
| K2 | **记录放哪：** 计划、执行汇报、验收单都放在 sim-front 的 `docs/agent/`（任务 ID rl-keydoor），统一索引。阶段 2 的代码提交在 sim-rl；执行汇报提交在 sim-front，并写明 sim-rl 的提交号 |
| K3 | **场景布局：** 见下文「场景规格」。12×8 地图，竖墙把地图分成左右两间，墙上一扇门；钥匙在左间，目标点在右间；观测等级为「开局地图 + 自身观测」 |
| K4 | **结束方式：** 外部程序在 world.events 里看到「到达目标」通道的 signal，就发 end 并等 ended。训练时随后发 reset 开始下一回合，演示时就此结束。编辑器上 end 会结束本次运行 |
| K5 | **奖励：**<br>① 每 tick −0.01；动作失败 −0.05；本回合第一次拿到钥匙 +1；到达目标 +10，算终止。<br>② 势函数塑形 `γ·Φ(s') − Φ(s)`：Φ = −0.1 ×（到当前子目标的最短路格数 + 子目标之后的剩余路程）。没拿钥匙时子目标是钥匙，路程算到钥匙再加钥匙到目标点；拿到后子目标是目标点，门算作可通行。终止状态 Φ = 0。<br>③ 最短路由 hello.scene 的开局地图计算：map 等级的策略本来就可以用开局地图，奖励计算可以用全部信息。这类塑形不改变最优策略 |
| K6 | **算法与网络：** PPO。<br>① 参数：GAE λ=0.95；γ=0.99，按 `elapsed/60` 取指数做半马尔可夫折扣；裁剪 0.2；每批 4 轮；小批量 256；熵系数 0.01；学习率 3e-4。<br>② 网络：2 层 3×3、32 通道卷积，加 256→128 全连接融合向量特征，动作头和价值头都带掩码。<br>③ 输入：time_ticks、elapsed_ticks 按回合时间上限缩放。<br>④ 默认 CPU，MPS 可选。网络和超参数可以调，但要写进汇报 |
| K7 | **成功标准：** 贪心策略到达目标，且不超过 23 次决策（最优 21）；最近 50 个训练回合的采样成功率 ≥ 90%。<br>时间预算（本机 CPU）：BatchEnv 路径 10 分钟内；面板路径 4 套 pysim 并行 20 分钟内；面板路径单套只记录用时，不设门槛 |
| K8 | **阶段与执行：** 阶段 1（sim-front 场景）验收通过后，用户另行下达指令，才开始阶段 2（sim-rl）。两个阶段都由 Codex 执行，Claude Code 验收 |
| K9 | **依赖 pysim：** sim-rl 用 uv 以可编辑方式依赖 `../sim-front/pysim`（带 torch 可选依赖），不复制代码；torch 版本与 sim-front 的锁定版本一致。缺少 pysim 能力时写明问题交回 PM，阶段 2 不改 pysim |

## 场景规格（K3）

| 项 | 值 |
| --- | --- |
| 名称 / uid | 钥匙开门 / `ca800000-0000-4000-8000-000000000002`。uid 固定，导出可逐字节复现 |
| 网格 | 12 列 × 8 行，cell_m 1.0；交互规则 none |
| 地面 | ground_preset 铺满全图，Layer 1，不挡角色 |
| 隔墙 | wall_preset 占 x=6 的整列，(6,4) 除外；Layer 2，不可摧毁 |
| 门 | entrance_preset 占 (6,4)；Layer 2，不可摧毁 |
| 角色 | 「队员」：起点 (1,6)，朝上，红方，Layer 2，formatInput。Quota 1；动作为 up、down、left、right、wait、pick，各 1 quota。视野按默认值（5 格、90°、贴身 1 圈），观测等级 map |
| 钥匙 | object「钥匙」：位于 (2,1)，可拾取，不可摧毁 |
| 目标点 | area「目标点」：格子 (10,1) |
| 对外信号 | signalFormatOut「到达目标」：一个字段，`目标`，默认值「目标点」 |
| 规则 1 | 「拾取钥匙开门」：钥匙被拾取时打开门，最多执行 1 次 |
| 规则 2 | 「到达目标点」：角色进入目标点时，向「到达目标」通道发送信号（目标=目标点） |
| 回合时间上限 | 60 tick（3,600 单位）。这是外部程序的设定，不属于场景 |

原型核对过的事实，阶段 1 要用测试固定下来：

1. **门挡路：** 拿钥匙前从 (5,4) 向右移动，失败，原因 `blocked`，by 是门。
2. **最优动作序列：** right、up×5、pick、down×3、right×3、right×2、right×3、up×3，共 21 次决策。拾取那一步的世界事件依次是 action(pick)、rule、open。第 21 步之后，request 的世界事件里恰好有一条 signal：time=1260，name「到达目标」，fields `[{"key":"目标","value":"目标点"}]`。
3. **最短路：** 不存在少于 21 次决策的到达路径。

## 阶段 1：示例场景（sim-front）

**做：**

1. **生成器：** 新增 `tests/pysim_parity/key_door_example.gd`，写法与 [rl_example.gd](../../../tests/pysim_parity/rl_example.gd) 相同。
   - 静态方法 `create(asset)` 用 SceneTransaction 按上表建场景，不手写 JSON；
   - 命令行用法 `-- <绝对目录>`：在该目录生成真实项目，并导出 `key_door.simscene.json`，打印 `{"project","uid","export"}`。生成的项目可以在编辑器里打开、运行。
2. **导出文件：** 在 [generate.gd](../../../tests/pysim_parity/generate.gd) 中同样写出导出，提交为 `pysim/examples/key_door.simscene.json`。
3. **测试（默认流程收集）：**
   - 提交文件与真实导出逐字节相同，做法同 `test_rl_example_matches_godot_export`；
   - 用 pysim 固定上一节的三条事实；
   - 第 2 条的最优动作序列在 Godot 命令行运行器上运行，服务端字节与 pysim 逐字节一致。
4. **文档：**
   - `docs/python_sim.md` 的示例段落加入这个场景：生成方式、规格摘要、最优步数；
   - 使用说明中英两版加一小节「示例场景」，写明生成项目、在编辑器里打开、按流程 A / B 运行的命令。

**不做：** 不改仿真语义、导出格式、协议或 pysim 代码。这里只新增示例场景及其测试，不涉及 Python 仿真同步之外的改动。

**阶段 1 验收标准：**

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1 | 生成器只用事务建出符合规格表的场景；在临时目录生成的项目可以用编辑器打开，导出可以被 pysim 严格加载 | 代码审查；审查者在编辑器中打开 |
| AC2 | `pysim/examples/key_door.simscene.json` 与真实导出逐字节相同 | 默认 pytest |
| AC3 | 「场景规格」末尾的三条事实都有测试：门挡路；最优序列只在第 21 步触发一条预期的 signal；不存在更短路径。最优序列在 Godot 运行器与 pysim 上逐字节一致 | 默认 pytest |
| AC4 | 文档按上文同步；`./tools/verify.sh` 与 `git diff --check` 通过 | 日志 |

## 阶段 2：外部强化学习程序（sim-rl）

**仓库结构（建议）：**

```
sim-rl/
  pyproject.toml        uv 工程，Python 3.12；依赖 torch，以及可编辑的 ../sim-front/pysim（带 torch 可选依赖）
  AGENTS.md  README.md  .gitignore（runs/ 等产物）
  src/sim_rl/
    client.py           面板外部程序端口的 TCP JSON 行客户端
    panel_env.py        经面板的环境：单连接，按角色记账
    batch_env.py        包装 pysim.rl.BatchEnv，奖励与结束语义和面板路径相同
    encoding.py         复用 pysim.rl.ObservationEncoder，并归一化输入
    tasks/key_door.py   任务定义：目标信号识别、K5 奖励（含塑形）、时间上限
    policy.py  ppo.py   K6 的网络与 PPO
    launch.py           起停 K 套「面板 + 仿真进程」：空闲端口、临时 --config、退出时全部清理
    cli.py              train / evaluate / play 三个命令
  tests/
```

**行为要求：**

1. **客户端：**
   - 连接后先读 hello，核对 protocol=sim-protocol、version=5 和场景格式版本；
   - 收到 error 当程序 bug，抛出并记录；
   - 发 close 后读到 EOF 再关闭，不半关闭。
2. **按角色记账：** 环境层支持多个受控角色和「request 只含部分角色」的情况。
   - 每个角色挂一条未结的转移，中间几条 request 的事件奖励按 actor 累加；
   - 用 elapsed 做半马尔可夫折扣；
   - 本任务只训练单角色，多角色只用单元测试覆盖。
3. **回合控制：**
   - 识别到目标信号：发 end，等 ended；训练时接着发 reset（K4）；
   - 到时间上限：截断，用价值估计补齐回报，然后 reset；
   - 收到 ended(eliminated)：终止。
   - BatchEnv 路径用 `reset(indices)` 做同样的处理；时间上限沿用它自己的 max_time。
4. **编码：**
   - 面板路径用 hello.scene 构造 `pysim.Scene`，再构造 ObservationEncoder；
   - BatchEnv 路径用同一个编码器；
   - 两条路径都做 K6 的归一化。同一个策略在两条路径上都能直接使用。
5. **命令：**
   - `train --backend batch|panel`：panel 模式用 `--stacks K` 自行起 K 套「面板 + pysim connect」并发驱动；
   - `evaluate`：载入检查点，贪心运行指定回合数。可以连接已在运行的面板，也可以自行起一套面板加 pysim 或 Godot 运行器（给出 Godot 路径、项目目录和地图 uid）；
   - `play`：连接已在运行的面板（默认 5578），跑一回合，识别到目标后发 end。供编辑器演示。
   - 训练输出（指标 CSV / JSON、检查点、日志）写到 `runs/`，不入库。
6. **进程卫生：** 测试一律用空闲端口和临时面板设置文件，不打开浏览器，不读写真实的 `~/.config/sim-front/`。用到真实进程的测试结束后，`pgrep -fl "pysim.gateway|pysim connect|run_sim.gd"` 应为空。

**阶段 2 验收标准：**

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC5 | sim-rl 用 `uv sync` 装好，pysim 来自 `../sim-front/pysim`（可编辑）；默认 `pytest` 通过；测试后没有残留进程，真实面板设置没有被创建 | 日志；审查者复跑 |
| AC6 | 随机策略经自起的面板加 pysim connect 跑完若干回合，0 个协议 error；目标后 end、ended、reset，时间上限后 reset，最后 close、EOF，都处理正确 | pytest；审查者复跑 |
| AC7 | 用阶段 1 的最优动作序列逐步对比面板路径与 BatchEnv 路径：编码张量、动作掩码、奖励、目标识别在每个决策点都完全相等 | pytest |
| AC8 | BatchEnv 路径训练达到 K7 的成功标准，用时在 10 分钟内；汇报写明决策数、用时和曲线 | 训练日志；审查者复跑 |
| AC9 | 面板路径用 1 套和 4 套 pysim 分别训练：4 套在 20 分钟内达到 K7 标准，1 套记录实际用时；汇报写明两种情况的吞吐（决策 / 秒） | 训练日志；审查者复跑 |
| AC10 | 交叉评估：BatchEnv 训练出的检查点，经面板分别接 pysim connect 和 Godot 命令行运行器，都到达目标，两边的动作序列和步数相同；面板训练出的检查点在 BatchEnv 上也到达目标 | evaluate 输出；审查者复跑 |
| AC11 | 编辑器演示：在编辑器打开阶段 1 生成的项目，点「运行」，面板切到外部程序模式后运行 `play`。角色拿钥匙、过门、走到目标点；程序识别到信号后发 end，编辑器结束本次运行 | 审查者真实操作 |
| AC12 | README 写明安装、两条路径的训练、三种仿真进程上的评估、编辑器演示和常见问题；AGENTS.md 写明仓库约定与边界 | 文档审查 |

**可选（只汇报，不设门槛）：** 不加塑形的对照训练；MPS 与 CPU 对比；count-based 探索奖励。

## 不做

- 不改仿真语义、协议、导出格式和 pysim 代码。如需改动，交回 PM 另立任务。
- 不做随机出生点或场景随机化（会改变仿真与导出，需另立任务），不做多场景泛化。
- 不做多角色训练、GPU 内核、分布式训练、远程仓库与推送。

## 交接

- **状态：** 用户 2026-11-11 确认 K1–K9。
- **执行：** 用户在 Codex 对话中下达阶段 1 执行指令。阶段 1 验收通过后，用户再下达阶段 2 指令。
- **验收：** Claude Code 审查会话（本 PM 对话）负责，用真实运行、复跑训练和编辑器演示核对。
- **返工：** 由 Codex 修复，以 `[Codex][rework]` 提交。

## 执行者须知（Codex）

### 角色与记录

- **授权：** 每条执行指令只授权一个阶段。需求、格式或范围需要变化时，写明问题交回用户与 PM，不要自行扩大范围。
- **执行汇报：**
  - 每个阶段一份，写到 sim-front 的 `docs/agent/<用户时区当日>/NNN-rl-keydoor-phase-N-execution.md`；
  - 按 `.agents/skills/sim-front-workflow/references/templates.md` 的执行汇报模板；
  - 内容作者写「Codex」，角色写「执行者」；
  - 逐项对应本阶段的 AC 与 K1–K9，写明测试、日志、偏差和未运行的检查。
- **提交：**
  - **阶段 1：** 在 sim-front 提交代码、测试、正式文档、汇报和 `docs/agent/README.md` 索引更新，标题 `[Codex][execute] rl-keydoor: 阶段 1 …`。
  - **阶段 2：** 代码提交在 sim-rl（初始化仓库后，标题同样用 `[Codex][execute] rl-keydoor: …`）。执行汇报与索引更新另外提交在 sim-front，写明 sim-rl 的路径、基线和提交号。
  - 汇报中不要预填自身 SHA。
- **冻结与推送：** 本计划交接后冻结，不要修改。两个仓库都不推送。

### 先读

1. sim-front 的 `AGENTS.md`，以及 `.agents/skills/sim-front-workflow/SKILL.md`。
2. 本计划。
3. [formatInput 信息接口规范](../../instruction/formatinput-interface.zh.md)、[使用说明](../../instruction/usage.zh.md)。
4. `docs/python_sim.md` 的「PyTorch 适配与批量环境」，`pysim/src/pysim/rl/` 的源码，以及 `pysim/examples/train_fps.py`。
5. 阶段 1 另读 `tests/pysim_parity/rl_example.gd`、`tests/pysim_parity/generate.gd`、`pysim/tests/test_parity.py`。

### 环境事实

- **本机程序：** uv 在 `/opt/homebrew/bin/uv`；Godot 在 `/Applications/Godot.app/Contents/MacOS/Godot`（可以用 `SIM_FRONT_GODOT` 覆盖）。macOS 没有 `timeout` 命令，需要限时可以用 `perl -e 'alarm 秒数; exec @ARGV' 命令…`。
- **torch：** 通过 `uv sync --project pysim --extra torch --locked` 获得（2.14.1）。本机没有 numpy，torch 会提示「Failed to initialize NumPy」，不影响使用，也不需要安装 numpy。
- **验证：** 阶段 1 运行 `./tools/verify.sh`。阶段 2 运行 sim-rl 自己的 pytest，再加 AC8–AC10 的训练与评估。
- **端口与环境：** 测试一律用空闲端口，不占用 5577 / 5578 / 8765。不打开真实浏览器，不写真实的 `user://settings.cfg` 和 `~/.config/sim-front/`。
- **产物：** sim-front 的临时产物放 `.godot/`；sim-rl 的放 `runs/`。都不入库。
