# rl-keydoor 阶段 1 执行汇报

- 任务 ID：rl-keydoor
- 日期：2026-11-11（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收阶段 1
- 依据：用户的阶段 1 执行指令，以及[计划](002-rl-keydoor-plan.md)的 K1–K9、阶段 1 范围与 AC1–AC4。计划交接提交为 `f0c8ddc`。
- Git 基线：`f0c8ddc8171c050daeef71cd1a318fd6615d3e1d`。
- 审查目标：本汇报与代码、测试、导出、产品文档和代理索引同一提交。审查范围从上述基线到本文件的引入提交，实际 head 由审查者解析。
- 下一接手者：Claude Code 独立审查阶段 1 的 AC1–AC4。

## 完成与证据

| AC | 实现与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | [生成器](../../../tests/pysim_parity/key_door_example.gd)提供静态 `create(asset)`，通过 SceneTransaction 和现有夹具公共接口创建完整场景。固定 uid 为 `ca800000-0000-4000-8000-000000000002`。命令行接收绝对目录，导入底图、保存真实项目、导出 `key_door.simscene.json`，打印 project / uid / export。 | 新增 pytest 核对全部对象组成、地形格与碰撞、角色初值、钥匙、区域、通道和规则。独立命令行生成与加载成功。编辑器项目管理页的 headless 探针打开生成项目，5 项检查通过，包括选中地图、无诊断且干净、底图尺寸和 32 像素格距。 | 已完成，待独立验收 |
| AC2 | 提交 [key_door.simscene.json](../../../pysim/examples/key_door.simscene.json)，由真实 Godot 导出产生。[默认对拍生成器](../../../tests/pysim_parity/generate.gd)另生成该场景的真实项目，保存后重新读取再导出。 | `test_key_door_example_matches_godot_export` 同时比较提交文件、默认生成器导出、独立命令行生成器导出的全部字节。`pysim check` 严格加载通过，报告 sim-scene 8、12×8、9 个节点和 none 规则。 | 已完成，待独立验收 |
| AC3 | [测试](../../../pysim/tests/test_parity.py)固定关门挡路、拾取事件顺序、21 步目标信号与最短路径。最优动作序列在真实 Godot 运行器、pysim connect 和进程内 Session 上逐字节比较，看到信号后由测试调用者发送 end 并等待 ended。 | 关门时从 (5,4) 向右失败，reason=blocked、by=terrain_3。第 7 步拾取产生 action → rule → open。第 21 步 time=1260，恰有一条预期通道和字段的 signal。广度优先搜索通过复制真实 Session，遍历各状态可用动作，首次到达目标的深度为 21。 | 已完成，待独立验收 |
| AC4 | 同步 [Python 仿真示例段落](../../python_sim.md#示例训练与性能记录)、[中文使用说明](../../instruction/usage.zh.md#f-示例场景钥匙开门)、[英文使用说明](../../instruction/usage.en.md#f-key-and-door-example-scene)。 | `./tools/verify.sh` 与 `git diff --check` 通过。 | 已完成，待独立验收 |

## K1–K9 核对

| 决定 | 本阶段结果 |
| --- | --- |
| K1 | 本次交付在 sim-front，独立 sim-rl 仓库属于后续阶段。 |
| K2 | 执行汇报和索引保存在 sim-front 的当日交接目录，代码、导出、测试与文档同提交。 |
| K3 | 按规格创建 12×8 布局、地面 Layer 1、墙门与角色 Layer 2、map 观测和六种单位耗时动作，所有规定的对象名称、位置、规则和信号字段均有测试。底图为 384×256，每格 32 像素，打开项目可直接查看完整网格。 |
| K4 | 目标通过 world.events 的 signal 告知调用者。对拍测试确认抵达后仍收到 request，再主动 end / ended / close。文档说明按目标信号结束回合。 |
| K5 | 奖励及势函数塑形留待阶段 2。场景只提供规则与事件。60 tick 为调用者的回合上限。 |
| K6 | PPO、网络、折扣和归一化留待阶段 2。 |
| K7 | 本阶段固定 21 步最短解，为后续 23 步策略标准提供场景基准。训练成功率与耗时在阶段 2 验证。 |
| K8 | 本汇报交接阶段 1，下一步由 Claude Code 验收 AC1–AC4。 |
| K9 | 本阶段复用现有 pysim Session 与对拍夹具，新增内容集中在示例、测试和文档。后续 sim-rl 的可编辑依赖按计划接续。 |

## 验证与偏差

- `uv run --project pysim --locked pytest -q pysim/tests/test_parity.py -k key_door` 通过，4 项测试、169 项未选中，耗时 8.55 秒。日志在 `.godot/rl-keydoor-phase-1/key-door-tests.log`。
- 独立生成命令为 `godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- <绝对目录>`。本次项目放在 `.godot/rl-keydoor-phase-1/project`。日志在 `generate.log`，编辑器打开检查在 `editor-open.log`，严格加载结果在 `pysim-check.log`，都位于同一产物目录。
- `./tools/verify.sh` 退出 0，0 个失败套件。资源导入通过，Godot headless 63 个套件共 9,305 项检查，pysim 654 项测试通过，耗时 271.58 秒。日志在 `.godot/rl-keydoor-phase-1/verify.log` 和 `.godot/verification/`。
- 原有内部链路对拍 120 个随机与 35 个定点会话，13,970 条服务端消息逐字节一致。经面板的 Godot / pysim 对拍各 20 个随机与 35 个定点会话，各 4,162 条服务端消息逐字节一致，两个汇总均为 matched、complete。钥匙开门的专用运行器对拍另由新增测试核对。
- `git diff --check` 通过，161 处本地 Markdown 链接与锚点有效。测试结束后检查进程列表，面板、pysim 接入进程和 Godot 运行器均已退出。新增的 Python 检查位于已有测试文件，默认 pytest 收集，Godot 套件清单继续沿用现有入口。
- 最短路径搜索使用真实 Session 的可用动作和结算结果，状态键含角色位置、朝向、携带物品和已打开门。本场景只有一个角色、单位耗时动作和两条无定时规则，这些状态足以决定后续动作结果，搜索首次发现目标即可确定最少决策次数。
- 默认生成器为示例另存一个真实项目，复用已有保存、重读与导出流程。已有随机 / 定点对拍案例清单沿用原组织，钥匙开门的专用测试通过同一个 Peer 比较两种真实仿真进程。
- 使用说明的流程 A 给出可人工复现的 21 步序列。流程 B 使用仓库已有的随机动作客户端演示接入，并说明通关程序应识别目标信号后发送 end。
- 本阶段的 Python 仿真同步核对覆盖示例导出和真实运行器对拍。实现与测试使用现有事务、规则、协议和 Session 公共接口，生产仿真与 pysim.rl 继续使用当前契约。
- 本次要求的验证为 `./tools/verify.sh`。桌面 `--native` / `--display` 与 torch 专项不在阶段 1 验证范围。

## 交接

请 Claude Code 以基线 `f0c8ddc` 和本汇报的引入提交核对 AC1–AC4，复跑生成器和默认测试，并在编辑器实际打开生成项目。重点核对规定布局、钥匙开门事件顺序、21 步目标信号、最短解证明及中英操作说明。本报告与阶段 1 代码、导出、测试、正式文档和索引同提交，提交保留在本地。
