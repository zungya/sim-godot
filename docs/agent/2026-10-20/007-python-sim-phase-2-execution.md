# python-sim：阶段 2 执行汇报

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待验收
- 依据：用户指令「开始阶段 2，按 docs/agent/2026-10-20/002-python-sim-plan.md 执行」；[计划](002-python-sim-plan.md)（交接提交 `d3596ee001d5ec323b767dcdbd2faea64706f697`）；[阶段 1 复审](006-python-sim-phase-1-review.md)的非阻塞说明 2–4。
- Git 基线：`1667cc8805ce84eb3b8eee60f276cdd86c1bf2bf`
- 审查目标：实现、测试、正式文档及本报告同提交；实际 head 由本报告的引入提交解析。
- 下一接手者：Claude Code（阶段 2 验收）。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | 新增 behavior，逐角色保存 17 种节点的执行状态、运行路径、路线游标、冷却、记忆和地图知识。仅使用角色观测及允许的静态资料；固定顺序 BFS、占位回退和反向逃跑搜索。共享树不共享状态，reset 重建 | 四个真实模板、随机树、三种观测等级、loop / pingpong 纳入 TCP 对拍；实际 Godot BehaviorRuntime 的 112 条各 20 步轨迹逐字节核对动作、路径、记忆；独立角色在 90 单位时处于不同节点的回归 | 已完成 |
| AC2.2 | rules 提供 none / capture / fps。capture 按尝试到达格立即抓捕；fps 锁定真实视野中最近目标，同刻动作完成后统一出局，保留首次致命来源。kernel 统一取消动作、掉落和检测退出；协议补 health、eliminated 错误及完整终局 | 15 个阶段 2 定点场景断言关键事件；含 world_state 开 / 关的真实 TCP 对拍、observe 出局、终局游标、reset 和多回合；离线规则回归 | 已完成 |
| AC2.3 | 默认 120 个随机会话，三种规则轮换且每份至少一个行为树角色；位置、数量、地形、帧均随机化。保留阶段 1 的 9 个定点，新增阶段 2 的 15 个 | 144 个完整 TCP 会话、288 回合、13,813 条服务端消息全部逐字节相同；完整运行检查规则占比、模板 / 节点 / 观测覆盖与几何统计 | 已完成 |
| AC2.4 | 移除 STAGE_2_REQUIRED 临时拒绝。同步 Python 用法、模块、全部规则与自动结束示例、架构、开发、路线图、AGENTS 和协议入口；Python 验证独立使用 600 秒上限 | Python 420 项通过；全量 native 结果见下；时限探针在 1 秒处明确失败 | 已完成 |

## 实现与定点覆盖

- `behavior.py` 对应 BehaviorRuntime / BehaviorNavigation；`rules.py` 对应现有三个可信规则。kernel 保留调度、观测游标、动作结算与统一出局职责，observation / protocol 维持固定字段顺序。
- `mutual_fps`、`first_fatal`：同刻互相击倒、首次致命攻击者和 Priority；`equal_target`：等距敌人依文档顺序选择，不依动作 Priority。
- `capture_many`、`runner_into_catcher`、`capture_priority`、`capture_blocked`、`jump_capture`：一步多抓、逃方撞捕方、Priority 改变结果、阻挡仍抓捕、jump 目标被阻挡仍抓捕，并验证被取消者没有完成原动作。
- `drop_pick`、`drop_destroy`：出局掉落、检测退出、重拾 / 摧毁与再次触发。
- `auto_fraction`：12 单位时结束，原定 15 单位的外部动作不完成，避免空 request；`locked_hidden`：目标在攻击完成前移出视野仍命中；`attack_missing`：锁定目标先出局，120 单位时返回 target_missing。
- `behavior_memory`、`behavior_patrol`：记忆、追击与失去视野、巡逻路线和 pingpong。112 条 Godot 轨迹补充节点中断、timeout / cooldown、forget 后同次重试、不同权限的地图变化与状态快照隔离。

## 验证与偏差

环境：Godot 4.7.2、Python 3.12.13、uv 0.11.5。日志与生成数据放 `.godot/`，不提交。

- 首轮 `uv run --project pysim --locked pytest -x`：420 项通过，152.18 秒，日志 `.godot/python-sim-phase-2/python-full-initial.log`。
- 全量 `./tools/verify.sh --native`：56 个 headless + 34 个 native Godot 套件，10,822 项检查；Python 420 项通过（152.14 秒），0 个失败套件，日志 `.godot/python-sim-phase-2/full-native.log`。本轮各套件日志无 SCRIPT ERROR / ERROR。Godot 检查数较上轮增加 4，均来自 project 的资源扫描。
- 追加 locked_hidden 感知见证断言，确认目标仍在 global 中但已不在 seen 中，再命中锁定目标；单独重跑 1 项通过，8.16 秒，日志 `.godot/python-sim-phase-2/locked-hidden-final.log`。
- 默认 TCP 统计：120 随机 + 24 定点、288 回合、13,813 条消息全部一致，113 个会话出现非整数 tick 时刻。none / capture / fps 各 40 个随机会话，120 个随机会话均含行为树，共 302 个行为树角色；完整运行出现 141 次自动 attack。四个模板、17 种节点、三种观测等级、两种巡逻模式及 Quota 1–5 均覆盖。120 组角色布局不同，角色数 3–7、camera 数 0–3、物品数 0–6、terrain 数 4–6、jump 数 0–3 均实际出现。快照 `.godot/python-sim-phase-2/parity-summary.json`；逐会话结果在 `.godot/pysim-parity/results/generated-k2mmxs7w/`。
- 实际运行含行为树的 none / capture / fps 场景的 `python -m pysim check / run`：六条命令成功；auto_fraction 的 run 输出 `1 decisions, tick 1/5, reason=eliminated`，日志 `.godot/python-sim-phase-2/cli.log`。
- 用 `git clone --no-local` 取得无 `.godot/` / `.venv` 的基线，再应用本阶段实现差异；直接运行行为树、规则、fps 随机场景和掉落重拾定点：13 项通过，11.96 秒，日志 `.godot/python-sim-phase-2/clean-checkout.log`。导入自动完成，新 Godot 测试类可从干净检出使用。
- `SIM_FRONT_PYSIM_TIMEOUT=1 ./tools/verify.sh pysim`：预期失败，明确报告 `FAIL pysim (no result after 1 s; stopped)`，日志 `.godot/python-sim-phase-2/timeout-probe.log`。独立时限解决复审说明 4，Godot 其他套件仍为原有 120 秒。
- 开发中 Godot 轨迹夹具首次把 Vector2i 直接交给 JSON 观测评估器，随后又重复编码 cell；已在输入处统一编码一次，修复后 112 条轨迹通过。未改 Godot 生产代码或重定义其行为。
- `bash -n tools/verify.sh`、204 个本地文档链接 / 锚点及 `git diff --check` 通过；生产 Python 断言经 AST 核对不含调用。干净检出的 Godot 文件系统缓存没有 pysim、.venv 或 site-packages。

按复审说明 3 扩充几何随机性；说明 2 的 eliminated 在本次对拍关闭。既有 Godot 浮点读取精度问题沿用原状态，本阶段无格式 / 版本 / 协议变更，无新的 P6 语义取舍。PyTorch、训练、性能比较仍属阶段 3。

## 交接

请 Claude Code 以本报告引入提交为 head，从上述基线核对 AC2.1–AC2.4，重点复核行为树权限 / 瞬态与持久状态、capture / fps 时序、终局字段 / 游标及新增对拍是否实际触发边界。

本阶段未修改已冻结的计划、返工单或复审单。工作区另有用户编辑器生成的 `.kernel.py.swp`，未修改、未暂存。
