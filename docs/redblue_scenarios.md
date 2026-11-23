# 红蓝攻防场景与生成器

[文档导航](README.md) · [地图交互规则](interaction_rules.md) · [行为树](behavior_tree.md) · [使用说明](instruction/usage.zh.md)

生成器 v3 位于 `tools/redblue/`，规范示例位于 `pysim/examples/redblue/`。它通过现有地形、检测、capture / fps、行为树、拾取和信号搭建红蓝场景。sim-front 提供生成、校验、项目与双内核对拍。同级 sim-rl 的红蓝场景包负责地图集训练、奖励和正式基线评估，当前使用 v3 地图集。详见[红蓝场景包](../../sim-rl/scenarios/redblue/README.md)。

## 场景族与双方任务

每图一个红方 formatInput 角色，其余角色由内核行为树控制。外部程序从 `world.events` 读取信号、抓捕和出局，判断任务结果后发送 end；内核不会根据这些场景目标自动宣布胜负。全部外部角色出局时仍按既有协议自然结束。

| 族 | 规则 | 红方目标 | 蓝方任务及行为 |
| --- | --- | --- | --- |
| intrusion 入侵与巡逻 | capture，blue 为捕方 | 易档进入目标区；中 / 难档先拾取目标物，再到撤离区。被 camera / detection 报警或被抓则失败，时限内未完成也失败 | 发现 / 抓捕入侵者，或守到时限。巡逻守卫沿两点往返路线巡逻，发现敌人则追击，失去视野后按记忆搜索，再恢复巡逻 |
| pursuit 追逃 | capture，blue 为捕方 | 到达出口。被抓或到时限仍未逃脱为失败 | 抓捕红方或守到时限。巡逻守卫追捕行为同上 |
| assault 据点攻防 | fps | 进入据点区，或消灭全部蓝方守卫；红方出局失败，时限内未完成也失败 | 阻止占领 / 歼灭并击倒红方，或守到时限。自定义树发现敌人后优先 attack，不可攻击则 chase，否则回到 home 等待 |

信号通过现有规则发出：

- `红方到达目标` / `红方撤离` / `红方逃脱` / `红方占领`：相应 area_enter，并要求触发者为 red；撤离还要求 actor_carries 目标物。
- `目标物已拾取`：红方触发 picked_up。easy 入侵没有目标物。
- `警报`：blue camera / detection 的 enemy_enter；不限制触发次数，停留不重复，离开后再进入会再次报警。
- `回合时限`：every 在该档时限触发一次。外部任务用它判定超时。追逃红方尚未逃脱时按失败结算，reason 为 timeout。

所有信号 fields 为空。捕获使用 eliminated.cause=capture，fps 出局使用 cause=health；全灭判定读取在场角色 / 出局事件。信号与世界事件的先后顺序、同刻攻击及结束边界沿用[现有内核契约](interaction_rules.md)，本生成器不实现任务奖励或外部终止优先级。

## 守方变体

| `--variant` | 入侵、追逃 | 据点 |
| --- | --- | --- |
| `patrol`（默认） | 两点往返巡逻 | 回出生点等待 |
| `loop` | 在出生点周围按 4 个路线点循环巡逻 | 在据点周围按 4 个路线点循环巡逻 |
| `wander` | 在各自出生点周围的连通区域游走 | 在据点附近且包含各自出生点的连通区域游走 |

追击、攻击和记忆分支沿用各族的原有行为树。循环路线从中心附近可达格按方位取四个不同的点，依次循环。游走区域从出生点向相邻空格扩展，入侵和追逃的区域距出生点曼哈顿距离至多 3，据点游走区域距目标至多 4。守卫用 65% 惯性游走。

同一个族、档和种子的墙、红方起点、目标、物品、守卫出生点、摄像头和检测区在三个变体中逐项相同。生成器先完成原布局，再用「身份 + 变体」派生独立的随机流生成额外路线或游走区域。默认 `patrol` 的导出和清单逐字节保留。策略张量的 `map_area` 只编码逻辑规则引用的区域。[策略张量说明](python_sim.md#权限与网格通道)

## 版本 3 参数

| 参数 | easy 易 | medium 中 | hard 难 |
| --- | ---: | ---: | ---: |
| 网格（列 × 行） | 12 × 12 | 16 × 16 | 20 × 20 |
| 蓝方数量 | 1 | 2 | 3 |
| 入侵 camera 数量 | 1 | 2 | 3 |
| 入侵 detection 数量 | 0 | 1 | 2 |
| 内部障碍候选概率 | 0.10 | 0.16 | 0.20 |
| 红方观测等级 | map | map | map |
| 红 / 蓝视野范围（格） | 4 / 3 | 5 / 4 | 6 / 5 |
| 最短移动路径范围（步） | 10–28 | 14–44 | 18–60 |
| 出生点 / 目标 / 目标物两两最小曼哈顿间距 | 4 | 5 | 6 |
| 入侵预留必须绕路的种子比例 | 20% | 40% | 60% |
| 回合时限（tick） | 60 | 100 | 160 |
| 回合时限（协议时间单位） | 3600 | 6000 | 9600 |

追逃和据点不含 camera / detection。各角色 quota=1，方向移动、wait 和红方 pick 耗时均为 1 quota；fps health=4、attack_quota=1、attack_damage=1。红方 360° 视野，蓝方 90°、初始向上，贴身感知沿用默认 1。三档红方和蓝方均用 map 观测，红方在困难档也可读取地图上的目标区。困难档仍使用更大的地图、更多守卫和检测设施，以及更长的路径范围。地图四周封墙，内部墙不可摧毁。出生点、目标区及需要时的目标物都从内部格按种子选取，满足最小间距和整段路程范围。墙、蓝方位置 / 路线、检测区域和扫描帧也由种子决定。据点守卫的出生点即 home，距据点曼哈顿距离 ≤3，所有蓝方出生点均在红方初始视野半径之外，也不与红方相邻。

障碍密度统计只计内部格，不含固定边墙；它是通过可达性筛选后的实际比例，不一定等于候选概率。最短路径只计四向移动；需要拾取时为出生点→物品→撤离的两段最短路之和，不含 pick 本身。camera 两帧分别持续 2 / 3 tick，扫描机位附近两个不同的横 / 竖扫描段；每帧 2–3 个内部可通行格，均在机位曼哈顿距离 3 内。固定 detection 为 2–3 格竖向扫描段。区域按墙和任务点裁剪，少于两格的候选拒绝；所有出生点 / 必经目标均不在检测格中。

## 命令行

使用 Godot 4.7 headless，在仓库根运行；本机可执行文件为 `/Applications/Godot.app/Contents/MacOS/Godot`。工具不打开编辑器、不连接面板、不执行用户脚本。

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --no-header --path . \
  -s res://tools/redblue/generate.gd -- \
  --family intrusion --tier medium --split train \
  --seed-start 0 --count 5 \
  --output /absolute/new-dataset --projects
```

| 参数 | 含义 |
| --- | --- |
| --family | 必填，intrusion / pursuit / assault |
| --tier | 必填，easy / medium / hard |
| --split | 必填，train / validation / test |
| --variant | 可选，patrol / loop / wander，默认 patrol |
| --seed-start | 起始种子，默认见下表 |
| --count | 数量，默认见下表 |
| --seed-end | 可替代 count，表示不包含的结束种子，不能与 count 同时给出 |
| --output | 必填，绝对路径，必须是新目录或空目录；不覆盖已有地图集 |
| --projects | 可选，在导出之外同时保存可直接打开的编辑器项目 |

| 划分 | 允许的种子（含端点） | 默认起始种子 | 默认数量 | 用途 |
| --- | --- | ---: | ---: | --- |
| train | 0–999999 | 0 | 500 | 训练 |
| validation | 2000000–2999999 | 2000000 | 100 | 选择配置 |
| test | 1000000–1999999 | 1000000 | 100 | 基线保护检查和最终评估 |

生成默认验证集时，使用 `--split validation` 并省略 `--seed-start`、`--count` 和 `--seed-end`。

整个种子范围须处于指定划分内。非法参数、不可解种子超出重试上限或 IO 失败以非零码退出，并在 stderr 说明。成功时 stdout 为一行 generated JSON，含清单路径和数量。失败可能留下本次已经写出的文件，重跑请选新目录。

```text
输出目录/
├── manifest.json
├── maps/
│   ├── 0000000.simscene.json
│   └── 0000001.simscene.json
└── projects/                    仅 --projects
    ├── 0000000/
    │   ├── project.sim.json
    │   ├── assets/
    │   └── scenes/
    └── 0000001/
```

v3 的 patrol 正式地图集保存在同级 sim-rl 的 `data/redblue/v3/<族>/<档>/<划分>/`，由 sim-rl 读取三份清单并逐文件校验摘要。loop 与 wander 的约定路径是 `data/redblue/v3-<变体>/<族>/<档>/<划分>/`，使用对应的 `--variant` 与绝对 `--output` 生成。生成器测试与开发产物使用 `.godot/redblue-scenarios/`。已有 v2 地图集和实验产物仍可用于复核历史结果。

## 清单与确定性

清单 format=`redblue-mapset`、version=1、generator_version=3。生成器版本参与地图身份与随机种子派生，同一种子在 v2 和 v3 对应不同地图。生成器 API 是 `RedblueGenerator.create(...)` 与 `generate(...)`，CLI、测试、示例和对拍共用这份实现。

| 清单字段 | 内容 |
| --- | --- |
| family、tier、split、seed_start、count | 本次生成参数与实际种子序列 |
| grid | columns、rows，同一档固定尺寸 |
| limit_ticks、path_range、min_separation | 时限、忽略检测的静态路径范围及任务点最小间距 |
| maps | 按种子升序排列的地图条目 |
| summary.unique_layouts、unique_ratio | 布局数量与去重比例；完成的地图集不会含重复布局 |
| summary.position_combinations | 不同「出生点、目标、目标物」组合数（无目标物时为 null）；默认每档 500 张训练图至少 100 种 |
| summary.detour_ratio | safe_path > shortest_path 的比例，各默认划分中入侵 easy 至少 10%，medium / hard 至少 30% |
| summary.distributions | 每项统计的频数表；含三个位置、普通 / 安全路程、完成 tick、绕路步数、障碍密度、实体数、每帧 / 每区格数和 retry；密度按两位小数分箱 |

每个 maps 条目含 generator_version、family、tier、split、seed、retry、file（相对导出路径）、sha256（原文件字节摘要）、layout_sha256、statistics 和 roles。statistics 含 start、goal、item（坐标数组，无物品为 null），shortest_path（忽略检测的最短移动路程）、safe_path（避开全部检测格的最短移动路程）、completion_ticks（safe_path 加必要的 pick）、detour_steps（safe_path−shortest_path），以及 obstacle_density、guards、cameras、detectors、camera_frame_cells、detection_cells。最后两个数组逐帧 / 逐区记录格数，其分布按每个元素累计。位置分布的键为坐标 JSON 或 null；默认每档训练集的 shortest_path 至少有 5 个取值。roles 提供 red、blue、goal、success、timeout，以及入侵所需的 item / picked / cameras / detectors / alarm 稳定节点 id。启用项目输出时另有 project 相对目录。

loop 和 wander 的清单顶层、maps 条目及条目内的 roles 均含 `variant`。两者的 `roles.wander_areas` 把守卫 id 映射到游走区域 id，loop 的映射为空。两种变体都沿用 v3 生成器和 v1 清单。

布局摘要投影网格及各节点的空间属性，包括位置、格集合、阵营、跳跃端点、巡逻点和检测帧格集合。UID、显示名称、巡逻停留时长和帧 tick 等非空间参数不计入摘要。三个变体都记录应用变体前的 `layout_sha256`，各自的 `sha256` 覆盖实际导出字节。生成器遇到单次输出内的重复布局时明确失败，以保持同一种子的结果与生成顺序无关。生成器套件按族和档比较 train、validation、test 三个默认划分，核对 700 张图的布局摘要互异。

布局只使用明确设 seed 的 RandomNumberGenerator。子种子来自 `redblue/v<版本>/<族>/<档>/<种子>/<尝试编号>` 的 SHA-256 前 15 个十六进制位；最多 256 次尝试，retry=0 表示首次成功。patrol 的 UID 从版本 / 族 / 档 / 种子派生。loop 和 wander 在身份末尾追加变体名，用该身份派生 UID 和独立随机流。所有 UID 设置 UUID v4 的版本 / variant 位。固定节点经 NodeCodec.decode_scene 建立，地图和对象随后由 SceneTransaction 设置。

同一版本、族、档、种子和变体的导出字节固定，与输出路径、生成数量及 --projects 开关无关。导出使用 sim-scene v8 / NodeCodec 编码，清单摘要按原文件计算。可选项目内部的保存 revision / 临时文件名属于 ProjectStorage 的 IO 实现，不属于导出字节确定性承诺。

## 合法性、可达性与运行

候选布局先检查出生点经目标物（若有）到目标的最短路程，再布置检测区域，把全部 camera 帧与 detection 格的并集加入静态障碍，重新计算最短路线。只有这条避检测路线存在、且移动加拾取 tick 严格少于时限的地图才接受；它可以比忽略检测的路径长。巡逻点仍要求可达，出生点不在任何检测帧中，守卫在红方初始视野之外；据点守卫还必须满足 home 到据点 ≤3。建图经 SceneTransaction.validate / commit，不跳过登记、引用或占位校验。

为防止检测再次退化为无关装饰，默认连续种子集按 seed%10 分层：easy 的余数 0–1、medium 的 0–3、hard 的 0–5 要求安全路径严格更长。相应候选把第一台 camera 的两条扫描段布置在第一个必经目标朝出生点的方向；其他 camera / detection 仍按种子分布。不能满足避检测可达与绕路要求的候选用子种子重试。默认 500 / 100 张集合因此预留 20% / 40% / 60% 必须绕路的地图，其余种子也可能自然产生绕路，清单报告实际比例。该分层只依赖种子，不依赖生成顺序或测试结果。

绕路指标使用全部检测帧的静态并集。内核运行时按当前帧检测，扫描相位可能允许额外通行策略。静态可达性检查只考虑墙和检测格，实际回合中守卫仍会移动和抓捕。v2 的奖励、PPO 固定预算实验与 JSON / CSV 评估见 [redblue-scenarios 阶段 2 汇报](agent/2026-11-18/006-redblue-scenarios-phase-2-execution.md)。v2 的直冲 / 随机摸底与正式评估采用不同的任务判定和动作采样顺序，见 [redblue-scenarios 返工汇报](agent/2026-11-18/004-redblue-scenarios-phase-1-rework.md)。

十五份规范示例和固定对拍使用 EXAMPLE_SEEDS 中的训练种子。入侵中档用种子 2 覆盖拾取和撤离，困难档用种子 1 覆盖检测区警报。其他示例用种子 0，其中六份 `<族>_easy_<变体>.simscene.json` 按族各有一份 loop 和 wander。每张都是生成器直接输出的场景。

仅需 Python 内核时直接加载 maps 下的导出文件。要在编辑器查看，生成时加 --projects，打开其 project.sim.json；用「运行」接入仿真网关后由外部程序控制红方。Godot 命令行运行器同样使用项目目录和清单中的 uid，主动连接一个空闲的面板仿真端口。这里不启动浏览器，也不占用固定端口。

## 验证

```sh
SIM_FRONT_NODE=/absolute/path/to/node ./tools/verify.sh redblue_scenarios
SIM_FRONT_NODE=/absolute/path/to/node ./tools/verify.sh
```

生成器套件检查九组各 500 张训练图、100 张验证图、100 张测试图，合计 6,300 张。检查包括三档 map 观测、跨划分空间去重、重复生成、事务、开局安全、据点守卫距离、任务点与路程多样性、全部检测格避让、完成预算、绕路比例、巡逻、帧 / 区格数、摘要、清单、项目回读及真实编辑器打开。另按族、档和划分比较三个守方变体的布局、四点循环和连通游走区。Python 默认测试检查 validation 数量和种子边界、CLI 非法输入，以及十五张规范示例的真实 Godot / pysim 内部链路和两种进程经面板的字节对拍。

固定图没有为测试改动角色或规则。相同脚本回合在原图 reset 后探测目标、检测区域及对抗，覆盖 capture、attack、camera / detection 的 enemy_enter 警报、pick 和撤离信号。每张图进入协议覆盖的实际用例清单；完整 verify 缺任何一条链路用例会失败。专用事件覆盖汇总在 `.godot/redblue-scenarios/parity-summary.json`；原有随机 / 定点场景的汇总继续独立保留。

## 外部地图集训练与正式评估

同级 sim-rl 用 `sim-rl generate <族>_<档>` 生成 train、validation、test 三份清单。训练每回合从 train 抽图。评估按清单逐图输出 sampled 和 greedy 两份 JSON / CSV 报告，采样为主口径。采样每图用「地图种子 + 评估种子」初始化 torch 随机流。validation 用于选择训练配置，test 用于基线保护检查和最终评估。命令与奖励见[红蓝场景包](../../sim-rl/scenarios/redblue/README.md)。

追逃的外部胜负由 sim-rl 判定。红方收到「红方逃脱」信号时成功。抓捕或超时为红方失败、蓝方成功。其他终止口径沿用既有规则，若同刻收到成功信号和警报或出局，优先按失败结算。据点也可通过消灭全部守卫获胜。面板演示仍为图集内单图，Godot 项目用本生成器的 --projects 生成。

检查点 v4 绑定场景 id、网格、网络、gamma 和三份清单 SHA-256，版本 1–3 需按对应代码读取历史产物或重新训练。重建历史 v2 地图时可从仍含 v2 生成器的 sim-front 提交运行 Godot，例如 `380f431`。

v3 实验按预登记规则选中 c1（MaskedCNN、gamma=.999）作为九个任务默认。追逃和据点三个 seed 均超过最强平凡基线的区间，入侵三个 seed 未达标，按 D7 停止并交 PM。曲线、逐图结果、消融和行为分析见[阶段 2 执行汇报](agent/2026-11-18/011-redblue-learnability-phase-2-execution.md)。
