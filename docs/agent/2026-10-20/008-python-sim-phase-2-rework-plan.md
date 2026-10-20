# python-sim：阶段 2 验收与返工计划

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：返工（R7–R9：默认对拍没有覆盖三条已写入文档的规则；实现本身与 Godot 一致）
- 依据：[计划](002-python-sim-plan.md)（交接时的提交 d3596ee）；[阶段 1 复审](006-python-sim-phase-1-review.md)（1667cc8）；[Codex 阶段 2 执行汇报](007-python-sim-phase-2-execution.md)
- Git 基线：1667cc8805ce84eb3b8eee60f276cdd86c1bf2bf
- 审查目标：801be17c1345b6aad7026d2fd51e4b20d7f98663（python-sim 阶段 2 执行提交）
- 下一接手者：用户向 Codex 下达返工指令后由 Codex 修复，完成后交回 Claude Code 复审

## 审查范围

1667cc8..801be17 的 26 个文件：

- pysim：新增 behavior（BehaviorRuntime / BehaviorNavigation）与 rules（none / capture / fps）；kernel 增加统一出局、规则钩子、行为树决策与 external_eliminated；observation 插入规则字段与规则事件；protocol 移除 STAGE_2_REQUIRED，增加 eliminated 错误与因出局结束的 ended。
- 测试：默认随机会话改为 120 个阶段 2 场景（三种规则轮换，每份含行为树角色），新增 15 个阶段 2 定点场景及断言、112 条 Godot 行为树轨迹、规则与行为树单元测试，conftest 在完整运行后检查覆盖统计；Godot 端新增 phase_two_cases.gd、behavior_oracles.gd。
- verify.sh 为 pysim 单独设置 600 秒时限；AGENTS、README、architecture、development、roadmap、sim_protocol、python_sim 与 pysim/README 同步。

逐段对照 Godot 的 BehaviorRuntime、BehaviorNavigation、CaptureRule、FpsRule，以及 Simulation 的出局、钩子时序与行为树决策、SimulationObservation 的规则字段、SimulationProtocol 的 eliminated 错误与终局。另做五项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 独立对拍：240 个结构随机、含行为树与三种规则的项目，用我的客户端连接真实 run_sim.gd，与 pysim 逐行比较。
3. 注入检查：向 pysim 副本注入 27 种语义错误（阶段 1 的 10 种与阶段 2 的 17 种），运行仓库的默认 pytest。
4. 用独立对拍复核默认测试漏检的注入。
5. 文档链接、`git diff --check`、断言写法，以及在 capture / fps 场景上运行 check / run。

## 结论

返工，但只涉及对拍覆盖。行为树、两种规则、统一出局与终局的实现与 Godot 逐段一致：默认对拍 144 个会话、13,813 条消息全部相同，独立对拍 240 个会话、34,396 行全部相同，112 条行为树轨迹一致。

注入检查发现，默认测试守不住三条已写入正式文档的规则：timeout 的到期边界、逃方走进多个捕方的格子、fps 同刻多人出局后的统一检测。依 AGENTS.md「Python 仿真同步」，默认对拍是两套实现长期同步的主要防线，阶段 1 的 R6 也按同样标准处理。因此要求补齐 R7–R9，预计不需要修改实现代码。

| AC | 核对结果 |
| --- | --- |
| AC2.1 | **基本满足**，见 R7。behavior 与 Godot 逐段一致：up / down / left / right 的固定 BFS 顺序与首步记录、占位回退、反向多源逃跑搜索；最近敌人取第一个最小值；local / map / global 的地图知识更新；17 种节点、超时 / 冷却 / 中断、复位时保留路线索引 / 方向 / 冷却 / 记忆；共享树不共享状态。四个模板、随机树、三种观测等级、两种巡逻模式与 reset 都进入对拍。但 timeout 的到期边界没有被可观察地检验 |
| AC2.2 | **基本满足**，见 R8、R9。capture 在移动或 jump 后检查尝试到达的格子，捕方按文档顺序抓捕多个逃方，逃方被抓后立即停止；fps 锁定视野内最近目标，记录首次致命攻击者，时刻末按 Priority 统一出局；出局取消动作、清空行为树路径、掉落携带物；health 字段顺序、observe 出局错误、因出局结束的 ended 及游标都与 Godot 一致。但逃方走进多个捕方，以及 fps 同刻多人出局后统一检测，这两条没有被检验 |
| AC2.3 | 满足。默认 120 个随机会话，none / capture / fps 各 40 个，每个都有行为树角色（共 302 个，行为树自动 attack 141 次），113 个会话出现不满一 tick 的时刻；角色、camera、物品、地形与 jump 的数量和位置都随机。计划列出的定点均已覆盖：同刻互相击倒（mutual_fps）、一步抓到多个逃方（capture_many）、逃方撞进捕方（runner_into_catcher）、掉落物再被拾取并再次触发（drop_pick，另有 drop_destroy）、时刻中途自动结束（auto_fraction）、锁定目标走出视野（locked_hidden）、target_missing（attack_missing）、jump 抓捕（jump_capture）、等距目标（equal_target）、同刻完成按 Priority 结算（capture_priority、first_fatal）；各种 Quota 下不满一 tick 的时刻由随机会话与 auto_fraction 覆盖 |
| AC2.4 | 满足。STAGE_2_REQUIRED 已从代码与现行文档中移除；python_sim.md 更新为全部功能，含行为树与规则一节、ended 处理示例和模块对应；pysim 有独立的 600 秒时限，承接了阶段 1 复审的非阻塞说明 4；全量验证见下文 |

### 独立对拍

- 场景：交互规则验收时生成的 120 个项目，加上同一生成器换种子后的 120 个，经事务保存后从磁盘项目导出。地图 6–12 格，每份 3–6 个角色，共 1,076 个：行为树 625 个（模板、带 attack 的射手树或随机树）、formatInput 345 个、directInput 106 个，路线随机；规则约为 capture 2 份、fps 2 份、none 1 份的比例；camera、detection、物品、墙、门、不占位的墙、ground / floor、未加载地形和 jump 的数量随机。
- 客户端：沿用阶段 1 的独立客户端，并优先选择 attack。
- 结果：240 个会话全部一致，共 34,396 行：request 29,483、error 3,249（含 eliminated 402）、observation 957、ended 467（其中因出局结束 54）。规则为 capture 100 份、fps 85 份、none 55 份，出局 535 次，attack 成功 750 次、target_missing 14 次；16,639 条消息处在分数时刻。

### 注入检查

`mutation_check2.py` 每次向 pysim 副本注入一种语义错误，再以 `-x` 运行仓库的默认 pytest。27 种中有 24 种被检出：

- 阶段 1 的 10 种全部检出，说明随机生成器换成阶段 2 场景后，阶段 1 的检出能力没有退化。
- 行为树的 7 种由 112 条轨迹检出：BFS 方向顺序、逃跑平局、最近敌人取最后一个、cooldown 被复位、pingpong 当作 loop、map 等级不清除可见格、act 忽略结果。
- 规则与终局的 7 种由对拍检出：capture 忽略 jump、fps 等距取最后一个、致命来源被覆盖、掉落先于出局、after_time 提前、ended 缺 state、health 字段顺序。

没有检出的 3 种，用独立对拍复核：

| 注入 | 默认 pytest | 独立对拍（240 个会话） |
| --- | --- | --- |
| timeout 到期判断由 `>=` 改为 `>` | 420 项全部通过 | 2 个会话不一致（p036 在 240 单位、p188 在 780 单位） |
| 逃方被抓后不停止遍历 | 420 项全部通过 | 未出现逃方走进多个捕方的布局 |
| fps 每次出局立即检测 | 420 项全部通过 | 未出现同刻多人出局且在敌方检测范围内的布局 |

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R7 | timeout 的到期边界没有被检验。behavior_tree.md 规定 timeout「评估时已持续 ticks 个 tick 或更久，中断子节点并失败」，对应 `behavior.py` 中的 `time - state.started >= node['ticks'] * 60`。把 `>=` 改为 `>` 后，默认 420 项全部通过，但独立对拍有 2 个会话不一致。原因是 behavior_oracles.gd 的 timeout 轨迹（子节点为 wait）到期后，同次重试仍选出 wait，运行路径也相同，而快照不含 started / deadline，所以边界不可观察 | 增加一条 Godot 轨迹或定点场景，让 timeout 恰好在 ticks × 60 到期时改变所选动作。例如 selector 的第一个子节点是仍在运行的 timeout，第二个子节点会选出另一个动作。复跑 `.godot/python-sim-review/p2/mutation_check2.py timeout_strict`，必须被检出 | Codex | 待修复 |
| R8 | 逃方走进多个捕方的格子没有被检验。interaction_rules.md 规定「移动者为逃方：目标格有在场捕方时，移动者被抓，by 为其中文档顺序最前者」，对应 `rules.py` 中逃方被抓后的 `return`。删除这个 `return` 后，同一逃方会被每个捕方各处理一次，默认 420 项仍全部通过。runner_into_catcher 只有一个捕方 | 增加定点场景：逃方走进同时站着两个捕方的格子（不占位，文档顺序与 Priority 不同）。断言只有一条该逃方的 eliminated，by 为文档顺序最前的捕方。复跑 `mutation_check2.py capture_no_return`，必须被检出 | Codex | 待修复 |
| R9 | fps 同刻多人出局后的统一检测没有被检验。interaction_rules.md 规定「fps 的同刻全部出局和掉落之后统一检测」，对应 `rules.py` 中的 `detect=False`。改为每次出局立即检测后，默认 420 项仍全部通过。mutual_fps 没有 camera 或 detection；drop 场景属于 capture，本来就是立即检测 | 增加定点场景：同一时刻至少两名角色因 fps 出局，且其中至少一名在敌方 detection 或 camera 范围内（可带掉落物和 exit 触发）。断言世界事件顺序为全部 eliminated / drop 在前、exit 及其触发链在后。复跑 `mutation_check2.py fps_detect_each`，必须被检出 | Codex | 待修复 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 801be17）：56 个 headless、34 个 native 共 90 个 Godot 套件 10,822 项检查，pytest 420 项（150.6 秒）全部通过；日志中没有 SCRIPT ERROR / ERROR，整轮 7 分 26 秒，与汇报一致。日志在 `.godot/python-sim-review/p2/full-native.log`。
- 默认对拍快照：120 个随机加 24 个定点会话，288 回合、13,813 条消息全部一致；协议错误 10 种（含 eliminated），世界事件 10 类（含 eliminated、drop），动作 9 种（含 attack），动作失败原因 4 种。
- 在 capture 与 fps 场景上运行 `python -m pysim check / run` 均正常；生产代码只有两处 `assert accepted`。
- `git diff --check 1667cc8..801be17` 通过；变更文档的 204 个本地链接与锚点全部有效。
- 独立对拍、注入检查的脚本与日志在 `.godot/python-sim-review/p2/`，不纳入 Git。

## 非阻塞说明

1. Godot 读取浮点不精确的既有问题沿用前两轮的状态，由 PM 决定是否另立任务。
2. 工作区有一个未跟踪的 vim 交换文件 `pysim/src/pysim/.kernel.py.swp`（20:32 生成），来自用户的编辑器，不属于交付内容，审查未改动它。如果该编辑器中还有未保存的 kernel.py 修改，以已提交版本为准。

## 交接

- 执行者：Codex。只处理 R7–R9，在 Godot 轨迹或定点场景中补覆盖并加断言；除非新场景暴露出与 Godot 的差异，否则不需要修改实现代码。按问题 ID 写返工汇报，以 `[Codex][rework]` 提交。
- 验证：运行 `./tools/verify.sh --native` 与 `git diff --check`；复跑 `.godot/python-sim-review/p2/mutation_check2.py`，27 种注入全部被默认 pytest 检出。
- 复审：Claude Code 聚焦 R7–R9，复跑注入检查与独立对拍。复审通过后阶段 2 结束，再由用户下达阶段 3 执行指令。
