# python-sim：阶段 2 复审

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2；R7–R9 已关闭）
- 依据：[计划](002-python-sim-plan.md)（交接时的提交 d3596ee）；[阶段 2 返工计划](008-python-sim-phase-2-rework-plan.md)（交接时的提交 4e99680）；[Codex 返工汇报](009-python-sim-phase-2-rework.md)；[Codex 阶段 2 执行汇报](007-python-sim-phase-2-execution.md)
- Git 基线：4e9968067dbf0c897f9c3d154da8af5856c3aea4
- 审查目标：f2475e8f88da6361c19b28856be7bd49a1bd05b7（python-sim 阶段 2 返工提交）
- 下一接手者：用户（向 Codex 下达阶段 3 执行指令）

## 审查范围

4e99680..f2475e8 的 10 个文件，只涉及测试与文档；pysim/src、editor 与 tools 没有改动：

- behavior_oracles.gd 为三种观测等级各加一条 timeout 边界轨迹，test_behavior 改为 115 条并断言 Godot 轨迹在边界处改变动作。
- phase_two_cases.gd 新增 runner_into_catchers、fps_detection_order 两个定点；test_parity 补充这两个场景的选择与断言，并把阶段 2 定点测试移到随机会话之前，以便尽早失败。
- python_sim、development、roadmap 更新定点与轨迹数量，并说明新增覆盖；交接索引与返工汇报。

逐行阅读差异，按 Godot 规则核对两个新场景的构造（位置、阵营、Priority、占位、检测格与触发链）。重跑 `./tools/verify.sh --native` 和返工计划中的 27 种注入检查。

## 结论

通过。R7–R9 均已关闭。连同[返工计划](008-python-sim-phase-2-rework-plan.md)中已核对的其他各项，阶段 2 的 AC2.1–AC2.4 全部满足，阶段 2 结束。

## 问题与处置

| ID | 修复与核对 | 状态 |
| --- | --- | --- |
| R7 | 轨迹 timeout_boundary（local / map / global 各一条）：selector 的第一个子节点是 timeout（ticks=2，子节点为 4 tick 的 wait），第二个子节点是 act right。测试先断言 Godot 轨迹本身在 119 单位仍选 wait、120 单位（恰好 ticks × 60）改选 right，再逐步比较 pysim。注入「timeout 到期判断由 `>=` 改为 `>`」现在由 test_godot_behavior_traces 检出 | 已关闭 |
| R8 | 定点 runner_into_catchers：蓝方逃方向右走进 (2,1)，那里站着两名不占位的红方捕方，文档顺序与 Priority 相反（测试先断言这一构造）。两个回合都只出现一条该逃方的 eliminated，by 为文档顺序最前的 character_2，cause 为 capture。注入「逃方被抓后不停止遍历」现在由该定点检出 | 已关闭 |
| R9 | 定点 fps_detection_order：双方先拾取脚下物品，再同刻互相攻击（health 1）；红方角色开局就在蓝方 detection 内，exit 触发链末端是带 emoji 的 notice。两个回合都在 120 单位结束，终局事件严格为 action、action、eliminated、drop、eliminated、drop、exit、event_trigger、event、notice，触发链的 actor 为先出局者。注入「fps 每次出局立即检测」现在由该定点检出；它还额外检出掉落先于出局、after_time 提前、health 字段顺序三种注入 | 已关闭 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head f2475e8）：56 个 headless、34 个 native 共 90 个 Godot 套件 10,822 项检查，pytest 422 项（149.7 秒）全部通过；日志中没有 SCRIPT ERROR / ERROR，整轮 7 分 26 秒，与返工汇报一致。日志在 `.godot/python-sim-review/p2r/full-native.log`。
- 注入检查 `mutation_check2.py`：27 种全部被默认 pytest 检出，每种都在第一个失败处停止（多数在 7–27 秒内）。之前漏检的三种分别由 timeout 边界轨迹、runner_into_catchers 与 fps_detection_order 检出。日志在 `.godot/python-sim-review/p2r/mutation_check2.log`。
- 生产代码没有改动，返工计划中的独立对拍结论（240 个会话、34,396 行全部一致）仍然适用。
- `git diff --check 4e99680..f2475e8` 通过；变更文档的 143 个本地链接与锚点全部有效。

## 非阻塞说明

1. Godot 读取浮点不精确的既有问题仍由 PM 决定是否另立任务。
2. 未跟踪的 vim 交换文件 `pysim/src/pysim/.kernel.py.swp` 仍在工作区，不属于交付内容。

## 交接

阶段 2 验收通过，python-sim 进入阶段 3（PyTorch 适配）。由用户向 Codex 下达阶段 3 执行指令。
