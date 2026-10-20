# python-sim：阶段 2 R7–R9 返工汇报

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：修复者
- 状态：待复核
- 依据：用户授权「按 docs/agent/2026-10-20/008-python-sim-phase-2-rework-plan.md 修复 R7–R9」；[阶段 2 返工计划](008-python-sim-phase-2-rework-plan.md)（交接提交 `4e9968067dbf0c897f9c3d154da8af5856c3aea4`）；[阶段 2 执行汇报](007-python-sim-phase-2-execution.md)（`801be17c1345b6aad7026d2fd51e4b20d7f98663`）；[原计划](002-python-sim-plan.md)（`d3596ee001d5ec323b767dcdbd2faea64706f697`）。
- Git 基线：`4e9968067dbf0c897f9c3d154da8af5856c3aea4`
- 审查目标：本报告、测试及正式文档同提交；实际 head 由本报告引入提交解析。
- 下一接手者：Claude Code（聚焦 R7–R9 复审）。

## 完成与证据

| 问题 | 改动与可观察结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R7 | Godot 轨迹新增 timeout_boundary：selector 先评估 timeout(ticks=2, wait=4)，超时后转入 act(right)。三个观测等级均断言 119 单位仍选 wait、120 单位恰好改选 right，随后继续逐字节核对动作、路径和记忆 | 115 条各 20 步 Godot 轨迹通过；timeout_strict 注入结果见下 | 已修复，待复核 |
| R8 | 新增 runner_into_catchers：蓝方逃方走进两个红方捕方共处的格子；两捕方均不占位，文档顺序与 Priority 相反。每回合断言该逃方恰好一条 eliminated，by 为文档顺序首个 character_2 | 真实 run_sim.gd TCP 对拍通过，含 reset 后第二回合；capture_no_return 注入结果见下 | 已修复，待复核 |
| R9 | 新增 fps_detection_order：双方先拾取各自物品，再同刻互相击倒；先出局的红方角色开局就在蓝方 detection 内。120 单位的终局严格断言两条 action、eliminated/drop、eliminated/drop，随后才是 exit → event_trigger → event → notice，且触发链保留红方 actor | 真实 TCP 对拍通过，含 reset 后第二回合；fps_detect_each 注入结果见下 | 已修复，待复核 |

## 验证与结果

- 环境：Godot 4.7.2、Python 3.12.13、uv 0.11.5。日志和错误注入副本仅保存在 `.godot/`。
- 定点开发检查：`uv run --project pysim --locked pytest -x pysim/tests/test_behavior.py 'pysim/tests/test_parity.py::test_phase_two_fixed[runner_into_catchers]' 'pysim/tests/test_parity.py::test_phase_two_fixed[fps_detection_order]'`，9 项通过，7.61 秒；日志 `.godot/python-sim-phase-2-rework/targeted.log`。
- 完整运行 `uv run --project pysim --locked python .godot/python-sim-review/p2/mutation_check2.py`：27/27 种注入全部被默认 pytest 检出，每轮均为明确的测试失败（exit=1），无导入 / setup 错误；日志 `.godot/python-sim-phase-2-rework/mutations.log`。其中 timeout_strict 由 test_godot_behavior_traces 检出（6.82 秒），capture_no_return 由 runner_into_catchers 检出（6.92 秒），fps_detect_each 由 fps_detection_order 检出（7.57 秒）。
- 全量 `./tools/verify.sh --native`：56 个 headless + 34 个 native Godot 套件、10,822 项检查通过；Python 422 项通过（151.91 秒）；0 个失败套件，本轮各套件日志无 SCRIPT ERROR / ERROR。日志 `.godot/python-sim-phase-2-rework/full-native.log`。
- 默认对拍：120 随机 + 26 定点、292 回合、13,847 条服务端消息全部逐字节一致；三种规则各 40 个随机会话，120 个随机会话均含行为树角色，既有覆盖统计全部通过。快照 `.godot/python-sim-phase-2-rework/parity-summary.json`；逐会话结果 `.godot/pysim-parity/results/generated-_ezar3kf/`。
- 143 个本地文档链接 / 锚点及 `git diff --check` 通过。

## 范围与交接

仅补测试覆盖与同步文档统计，Godot / pysim 生产实现、数据格式和协议均未修改。默认规模为 120 随机 + 26 定点，行为树轨迹为 115 条。定点测试移到随机会话之前，并优先执行两个新规则场景，让语义错误尽早失败；既有会话与断言全部保留，默认测试仍只执行每个 TCP 场景一次（含其两个回合）。

正式文档同步 python_sim、development 和 roadmap；原计划、执行汇报及返工计划保持冻结。未触碰或暂存用户的 `.kernel.py.swp`。既有浮点读取精度问题沿用返工单非阻塞说明；阶段 3 不在本次范围内。

请 Claude Code 核对本报告引入提交相对上述基线的差异，复核 R7–R9 的动作 / 抓捕身份 / 世界事件顺序见证，复跑 27 种注入及独立对拍后作阶段 2 验收结论。
