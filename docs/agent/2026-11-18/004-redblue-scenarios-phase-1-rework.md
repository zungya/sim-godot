# redblue-scenarios：阶段 1 R1–R3 返工汇报

- 任务 ID：redblue-scenarios
- 日期：2026-11-18（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者（返工）
- 状态：R1–R3 已修复并验证，待 Claude Code 复审；阶段 2 未开始
- 依据：[返工单](003-redblue-scenarios-phase-1-rework-plan.md)，提交 `2457245f8e567344e529c8a3002faed53ddf18c2`；[原计划](001-redblue-scenarios-plan.md)，提交 `10b70195c2a322dd1b4a471274c54a7631a131b6`；[原执行汇报](002-redblue-scenarios-phase-1-execution.md)。
- Git 基线：sim-front `2457245f8e567344e529c8a3002faed53ddf18c2`。代码、示例、测试、文档、本报告及索引同提交，不预填自身 SHA。
- sim-rl：HEAD 保持 `323d326c72e1c23588399963adaac07a7df894db`，未修改；原有未跟踪 `.DS_Store`、`scenarios/.DS_Store` 保留。
- 范围：只修 R1–R3 的生成器布局、配置及相应统计 / 示例 / 测试 / 文档。不修改仿真、协议、导出格式，不实施 sim-rl 或阶段 2。
- 下一接手者：Claude Code。

## 问题与结果

| 问题 | 修复 | 实际验证 | 状态 |
| --- | --- | --- | --- |
| R1 据点守卫不守点 | assault 守卫出生点只从距据点曼哈顿距离 ≤3 的可达格选取；其 home 仍由原行为树使用出生点。所有蓝方出生点排除红方初始视野半径，并保持非相邻 | 1,800 张据点图、3,600 个守卫全部满足 home 距离 ≤3；全量默认测试和独立导出复核通过 | 已修复，待复审 |
| R2 固定起终点 | 出生点、目标、需要时的物品按种子放置，检查两两最小间距、整段路程；清单给出位置分布、位置组合数与路程分布 | 九组训练集的组合数 412–500，最短路程有 8–33 个取值，均超过 ≥100 / ≥5 的要求；两划分布局无重复 | 已修复，待复审 |
| R3 检测不构成约束 | camera 两帧和 detection 均为 2–3 格扫描段；先布检测，再以全部检测格并集计算安全最短路，要求移动加拾取能在时限前完成；部分种子强制安全路径更长 | 全部 1,800 张入侵图均有安全路线；易 / 中 / 难 train 绕路比例 26.8% / 59.8% / 78.6%，test 为 23% / 59% / 76%，均达标；逐帧 / 逐区格数已入清单 | 已修复，待复审 |

## v2 布局与配置

生成器版本升为 **2**，UID / 子种子使用 redblue/v2 命名空间；清单结构版本仍为 1，新增统计字段。原 v1 地图集与审查产物没有覆盖。

| 参数 | easy | medium | hard |
| --- | ---: | ---: | ---: |
| 网格 | 12×12 | 16×16 | 20×20 |
| 出生点 / 目标 / 物品最小曼哈顿间距 | 4 | 5 | 6 |
| 忽略检测的最短移动路径范围 | 10–28 | 14–44 | 18–60 |
| 入侵预留必须绕路的种子比例 | 20% | 40% | 60% |
| 时限 tick | 60 | 100 | 160 |

其余原有全局参数保持：守卫 1 / 2 / 3，入侵 camera 1 / 2 / 3、detection 0 / 1 / 2，障碍概率 0.10 / 0.16 / 0.20，红 / 蓝视野范围 4/3、5/4、6/5；角色 quota=1，fps health / attack_quota / attack_damage=4/1/1。没有调训练算法、网络或奖励。

具体构造：

- 从内部格按种子取出生点，再按最小间距 / 路程选择目标和物品；四周仍封墙，路径与连通性不合格时确定性重试。
- assault 的守卫候选额外限制在目标周围三格；红方视野安全按实际红方视野半径的平方距离排除，保持原有非相邻检查。
- 每台 camera 两帧持续 2 / 3 tick，分别为机位附近的横、竖扫描段；固定检测区为竖向扫描段。每段经墙、网格和任务点裁剪后必须至少两格，最多三格；camera 扫描格距机位不超过三格。
- seed%10 的余数在 easy 0–1、medium 0–3、hard 0–5 时，第一台 camera 监视第一个必经目标朝出生点的两侧，并要求安全路径严格更长。其余 camera / detection 按种子分布，仍可能自然产生绕路。分层只依赖版本 / 种子 / 档，训练与测试使用相同规则。
- 以墙和全部扫描格的并集重新寻路，逐段到物品 / 目标；completion_ticks 为安全路程加必要的 pick，要求严格小于时限。最大尝试数由 64 调为 256，实际全量最大 retry=22，无失败种子。

清单新增 start / goal / item、safe_path、completion_ticks、detour_steps、逐帧 camera_frame_cells / 逐区 detection_cells；summary 给出各项频数、position_combinations 与 detour_ratio。没有通过名称 / UID 或停留时长制造布局差异。

## 5,400 张图独立自查

在 `.godot/redblue-scenarios/rework-v2/datasets/` 新生成九组各 500 张 train、100 张 test，保留旧 `.godot/redblue-scenarios/datasets/`。命令仍为既有 CLI，省略 count / seed-start 验证默认值。独立 Python 脚本逐图加载导出、核对 SHA-256、空间投影去重、任务点间距、守卫位置、检测格数、普通 / 安全 BFS 路程、拾取后完成预算及清单频数。

| 族 / 档 | 位置组合数 train / test | 路程取值数 train / test | 绕路比例 train / test | 普通路程范围 train / test |
| --- | ---: | ---: | ---: | --- |
| intrusion/easy | 423 / 98 | 8 / 7 | 26.8% / 23.0% | 10–17 / 10–17 |
| intrusion/medium | 500 / 100 | 27 / 23 | 59.8% / 59.0% | 14–42 / 14–39 |
| intrusion/hard | 500 / 100 | 33 / 27 | 78.6% / 76.0% | 18–54 / 19–54 |
| pursuit/easy | 412 / 96 | 8 / 8 | 0 / 0 | 10–17 / 10–17 |
| pursuit/medium | 472 / 99 | 11 / 9 | 0 / 0 | 14–24 / 14–22 |
| pursuit/hard | 484 / 100 | 15 / 12 | 0 / 0 | 18–32 / 18–29 |
| assault/easy | 421 / 96 | 9 / 8 | 0 / 0 | 10–18 / 10–17 |
| assault/medium | 458 / 98 | 13 / 10 | 0 / 0 | 14–26 / 14–26 |
| assault/hard | 491 / 99 | 14 / 13 | 0 / 0 | 18–31 / 18–30 |

九组各 600 张空间布局互异，训练 / 测试种子和布局交集均为 0；5,400 个原文件摘要、全部新增统计及导出加载均匹配。7,200 个 camera 帧和 1,800 个 detection 区逐一满足 2–3 格；全部安全路线均在时限内完成。实际生成和独立自查合计约 47.86 秒，不作为内核性能基准。

## 直冲 / 随机摸底

沿用审查者的 `.godot/review-redblue-scenarios/phase1/probe_baselines.py`，复制至本轮产物目录，仅将 ROOT 指向 v2 全量地图集；策略、动作 RNG seed 和结果口径保持原样。每组使用全部 100 张测试图，两个策略共 1,800 次对局：直冲为忽略敌人 / 检测的静态 BFS，物品处先 pick；随机在 enabled 动作中均匀选择。以下是本轮 Codex 实际运行结果。

| 族 | 直冲成功率 easy / medium / hard | 随机成功率 easy / medium / hard | 直冲失败构成（每档 100 图） |
| --- | --- | --- | --- |
| intrusion | **47% / 11% / 10%** | 1% / 0% / 0% | 警报 25 / 57 / 68，被抓 28 / 32 / 22 |
| pursuit | **75% / 69% / 48%** | 39% / 27% / 23% | 被抓 25 / 31 / 52 |
| assault | **70% / 44% / 37%** | 2% / 0% / 0% | 出局 30 / 56 / 63 |

三个族易档直冲都在 10%–90% 内，每个族三档都不升高。初轮统一配置即满足本次口径，没有按测试种子逐图调参。随机各档的完整 alarm / eliminated / timeout 分布见 probe-baselines.json / .log。此次是计划要求的摸底；没有交付或运行 sim-rl 的正式训练 / 评估工具。

## 示例、对拍与测试

九份规范示例均已重新生成并与 v2 全量训练集对应文件逐字节比对。EXAMPLE_SEEDS 中 intrusion_medium 使用训练种子 **2**，其余使用 **0**；同一张图不另改配置。对拍生成器引用同一张种子表。

R3 后，目标探测轨迹增加对全部静态检测格的避让。首次局部运行 37 项测试本体通过，汇总缺少撤离：v2 的中 / 难 seed=0 没有触发撤离事件。保留全部事件断言，检查训练种子 0、1、2 后选取可演示拾取与撤离的中档 seed=2；生成规则、5,400 图和摸底结果不变。最终三条真实链路均完整覆盖 attack、camera_alarm、capture、detection_alarm、evacuation、goal、health、pick；每条链路九图共 **813** 条任务消息，全部字节相同。Peer / Through 比较器及覆盖完整性要求未改。

默认 GDScript 测试新增 / 更新：全部 5,400 图的守卫到据点距离、红方初始视野、任务点间距与元数据、训练位置组合 / 路程多样性、多格检测、静态检测并集最短路、拾取时间预算、绕路比例及逐帧 / 逐区统计；原有事务、确定性、去重、项目、编辑器检查保留。

## 最终验证与交接

- `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh`：**通过，0 failed suites**。生成器套件 **181,587 checks，0 failures**（完整运行约 27.23 秒）；Python **734 passed，186.88 秒**。
- 局部红蓝测试最终 **37 passed，24.18 秒**；完整 verify 随后再次运行通过。没有出现内核字节分歧。
- 协议覆盖 complete=true：内部 **165/165**、panel-godot **64/64**、panel-python **64/64**，missing / unexpected 均为空。
- `git diff --check`：通过。技术文档更新版本、参数、随机任务点、守点、检测 / 安全路程和清单；开发验证说明、中英使用说明同步。旧计划、返工单、原执行汇报保持冻结。
- 没有 UI 实现变化，未运行 native / display；没有训练、修改 sim-rl、推送、打开真实浏览器、写真实用户设置或占用保留端口。没有修改 core / pysim/src、仿真语义或导出 / 协议格式。

新产物均在 `.godot/redblue-scenarios/rework-v2/`，不入库：

- `check-datasets.py`、`dataset-validation.json` / .log、`datasets/`：5,400 图与 18 份清单的独立复核；
- `probe_baselines.py`、`probe-baselines.json` / .log：审查脚本的本轮执行；`pilot.py`、`pilot-1-results.json` / .log 为初轮直冲检查；
- `select-example.py` / .log、`write-examples.gd`、`parity-final.log`、`generator-tests.log`；
- `verify-full.log`、`verification-evidence/` 内的 redblue_scenarios.log、pysim.log、protocol-coverage.json、redblue-parity-summary.json。

本次代码、示例、测试、文档、本报告与索引在 sim-front 同次 `[Codex][rework]` 提交，交接回复给出真实 SHA。请 Claude Code 复审 R1–R3；执行者提交后停止，阶段 2 未开始。
