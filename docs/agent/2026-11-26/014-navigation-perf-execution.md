# navigation-perf：守卫寻路与视野提速执行汇报

- 任务 ID：navigation-perf
- 日期：2026-11-26（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现与验证完成，待 Claude Code 验收
- 依据：[计划](012-navigation-perf-plan.md)，计划交接提交 `d0a84ea`；用户确认并授权 K1–K6、AC-N1–AC-N6。
- Git 基线：`8fc1f0696c3a45679596f8f5b2cc66a16282fff2`；实现代码与 `9bfaaee` 相同，之后两份计划不修改。
- 审查目标：代码、测试、正式文档、工具和本报告同提交；实际 head 由本报告的引入提交确定。
- 下一接手者：Claude Code

## 完成与证据

| AC | 实现与证据 | 状态 |
| --- | --- | --- |
| AC-N1 | 新增默认 headless `navigation`：固定 seed `20261126`、1,000 张 3–12 格边长的随机地图，100,000 次寻路、10,000 次逃跑；与冻结旧 Navigation 零差异。覆盖全部 16 种方向子集、原地修改地图并增加版本、占位变化与集合重排、目标被占、起点在障碍中、不可达、同目标续算、超过目标上限后的重建。 | 已完成 |
| AC-N2 | `pysim/tests/test_navigation.py` 独立使用 Python Random 同样进行 110,000 次新旧查询，零差异；另测 local / map / global、重叠地形开关差量、运行路径与记忆、目标上限和视野缓存。 | 已完成 |
| AC-N3 | 在隔离的 `8fc1f06` worktree 生成固定项目与完整服务端参考流，基线 155 场景、314 份流、101,615,600 字节；最终实现全部逐字节相同，两张 AC4.13 地图三档的完整分析结果也全部相同；已有断言未修改。 | 已完成 |
| AC-N4 | 新增 `behavior_navigation` 场景，含全图路线、两名相互阻挡的守卫、定时开关门、追击和逃跑；内部链路 100 条消息、两种面板链路各 109 条消息全部匹配，独立覆盖统计 complete / matched 均为 true。 | 已完成 |
| AC-N5 | 两组规模 × 三档分析的完整结果相同，100×100 预演 / 复核均低于基线三分之一、搜索变化在 ±1.14% 内；pysim tick 为基线 22.71%，内存增量低于 50 MB，全部阈值通过。 | 已完成 |
| AC-N6 | 架构、开发文档和 Python 仿真文档已同步；verify.sh 零失败、pysim 704 项通过、torch 36 项通过、diff 检查通过。 | 已完成 |

## 实现边界

- `BehaviorNavigation` / Python `Navigation`：每角色最多保存 16 个目标，各有含占位 / 仅地形的反向 BFS 步数表，保留未扩展的队列；目标超限清空，地图版本或占位格集合变化清空。按上、下、左、右选第一个剩余步数递减的邻格；部分方向按有向图反向扩展。起点在障碍格时调用原正向搜索，目标格仍豁免占位；含占位不可达时保留原来的仅地形回退。flee 算法与平局顺序不变，只去掉整图并集复制。
- `BehaviorRuntime` / Python `Behavior`：持有同一个导航实例与已知地图。local / map 只处理可见格变化；global 按各地形移除格的差量累加逐格覆盖数，先合并同格增减，再判断阻挡并集是否真的改变，避免重叠地形互换时产生无效版本变化。角色间不共享路线、占位或地图知识。
- `Simulation` / Python `Kernel`：视野障碍按碰撞层缓存；地形单格破坏、打开、成功关闭时失效，关门被挡或无变化不失效。角色视野缓存改为姿态 / 参数 / 层 / 地形版本，不每次重建或比较整张障碍图。
- 冻结参照来自 `8fc1f06`：`tests/helpers/navigation_reference.gd`、`behavior_reference.gd` 与 `pysim/tests/navigation_reference.py`。仅改类名 / 导入以并存，不把参照接入生产。
- 分析核心、场景模型、UI、schema、协议、导出格式和格数 / 角色数上限不改。`tools/measure_analysis_dynamic.gd` 仅增加完整结果快照与源码哈希记录；原有生成顺序、分析参数和计时口径不变。

## 新旧逐字节核对

参考项目固定在 `.godot/navigation-perf/fixtures/`，避免重新生成项目 UUID 造成无关差异。`tools/capture_navigation_reference.py` 复用原有真实 CLI 对拍驱动，分别保存 Godot 和 Python CLI 每条完整物理行，原驱动同时与进程内 Session 核对。基线目录 `.godot/navigation-perf/baseline-streams/`，最终目录 `.godot/navigation-perf/new-streams/`；逐文件长度和 SHA-256 清单在各自 `manifest.json`，摘要见 `summary.json`。

分析工具新增可选 `--snapshot=<绝对路径>`，流式写出完整结果（包含所有路线、事件、PD / PI / CDP、复核轨迹、失败和修正记录）；排序键并将 Vector2i 规范化，以免字典遍历或表示方式影响比较。计时与内存取值在快照写盘前完成。六份基线在 `.godot/navigation-perf/baseline-artifacts/*.full.json`，最终实现在 `new-artifacts/`，比较清单为 `new-artifacts/comparisons.json`。

| 分组 | 完整结果字节数 | 新旧相同的 SHA-256 |
| --- | --- | --- |
| small-low | 758,579 | `41dc854b2e38ab3a32f8216ce4851b001ba33c62d3d34b6571d7c7aa501d7094` |
| small-medium | 2,433,496 | `e6fbf52f36f9545911de46a516352aae76f0f5cec385f09d5037a34fe68c2b7c` |
| small-high | 2,434,591 | `c0954254b117f7c8295facecb4d275cf3d605db264f9359b8333c9b93052a584` |
| large-low | 12,586,702 | `0eacd2e45d30f2426076c4969c28282301ef4e088c446fe48a783e3b0646a39b` |
| large-medium | 12,586,705 | `ce97f080c2c818b89e2f1a4c4d53c1b90b567d8533f7037a1b7163121a3fdcc9` |
| large-high | 12,586,703 | `3ccbe78649830978ced2161d4729ba0a16388a2b01583c442c11d2a1cb009999` |

六组结果全部逐字节相同，包含动态路线的完整内核轨迹；未仅比较耗时 / PD 摘要。

## 性能

环境：Mac17,4、10 个物理核心、24 GiB 内存，macOS 26.5（25F71），Godot 4.7.2 stable official ed1daf0bf，Python 3.12.13。使用同一台空闲机器，先顺序完成基线六组分析及两个内核，再顺序测最终实现，不与 verify / pytest 或其他测量并行；未关闭用户编辑器。测量代码源哈希在 `new-artifacts/sources.json`，分析 JSON 还包含相关源码逐文件哈希；测量期间不修改实现，交付前复核哈希与最终文件一致。

分析使用原 AC4.13 工具的两组地图、相同 RNG 种子 `20261126` 和生成顺序：40×30（3 守卫、3 摄像头）与 100×100（9 守卫、8 摄像头），分别 low / medium / high。`wall_usec` 为既有工具口径，排除快照写盘；RSS 另由 `/usr/bin/time -l` 记录。基线日志在 `baseline-artifacts/`，最终日志在 `new-artifacts/`，顺序与完成情况见 `baseline-sequence.log`、`new-sequence.log`，完整调用参数在 `.godot/navigation-perf/run_baseline.py`、`run_new.py`。基线五份实现文件保持 `8fc1f06` 原文，仅复制相同版本的测量工具以记录完整快照和内存；两侧的分析算法、地图夹具与测量工具版本相同。

| 规模 / 强度 | 总耗时（秒，基线 → 新） | 预演（秒） | 复核（秒） | 搜索（秒） | 搜索变化 |
| --- | --- | --- | --- | --- | --- |
| small-low | 0.809 → 0.463 | 0.303 → 0.110 | 0.271 → 0.116 | 0.195 → 0.197 | +0.73% |
| small-medium | 9.320 → 8.335 | 0.301 → 0.111 | 1.297 → 0.473 | 7.676 → 7.705 | +0.39% |
| small-high | 36.877 → 34.596 | 0.306 → 0.111 | 3.432 → 1.199 | 33.075 → 33.223 | +0.45% |
| large-low | 42.423 → 10.738 | 15.339 → 3.237 | 22.603 → 2.999 | 4.111 → 4.142 | +0.74% |
| large-medium | 109.503 → 71.297 | 15.440 → 3.293 | 30.932 → 4.173 | 62.724 → 63.435 | +1.13% |
| large-high | 468.258 → 405.415 | 15.429 → 3.268 | 55.155 → 7.641 | 397.103 → 393.950 | -0.79% |

| 测量 | Godot 静态内存峰值（MB，基线 → 新） | RSS 峰值（MB） |
| --- | --- | --- |
| small-low | 80.78 → 80.86 | 164.81 → 164.87 |
| small-medium | 96.98 → 97.04 | 196.31 → 196.18 |
| small-high | 117.55 → 117.61 | 237.68 → 237.72 |
| large-low | 286.70 → 285.59 | 404.14 → 401.31 |
| large-medium | 375.11 → 375.17 | 516.03 → 513.67 |
| large-high | 645.28 → 645.35 | 832.70 → 828.16 |

| 内核 | ms / tick（基线 → 新） | 新 / 基线 | 峰值内存（MB，基线 → 新） |
| --- | --- | --- | --- |
| godot | 35.863 → 7.463 | 20.81% | 75.49 → 73.89 |
| python | 16.572 → 3.763 | 22.71% | 33.75 → 31.93 |

MB 按 1,000,000 字节计算；Godot 内核的 RSS 峰值另为 158.81 → 156.94 MB。100×100 低 / 中 / 高三档的预演为基线的 21.10% / 21.33% / 21.18%，复核为 13.27% / 13.49% / 13.85%，均小于三分之一；搜索变化均在 ±10% 内，三档总耗时均下降。小图三档总耗时也下降。所有内存峰值增量均小于 50 MB；pysim 每 tick 为基线的 22.71%，满足二分之一上限。机器可读判定见 `.godot/navigation-perf/performance-summary.json`（`all_thresholds_passed=true`）。

内核用基线 large-low 导出的同一份 `large-low.full.json.simscene.json`，预热 10 tick，再测 300 tick；directInput 按宿主口径等待，9 名行为树守卫自动运行。Godot / Python 各自的新旧完整内核事件文件逐字节相同，均包含 4,340 条事件，核对摘要与哈希在各自的 `kernel-*.log`。

## 文档同步

- `docs/architecture.md`：按角色的续算表、16 目标上限、首步顺序、地图版本 / 占位集合失效、global 重叠计数、按层的视野障碍缓存。
- `docs/development.md`：维护约定、新旧参照测试、默认新对拍场景，完整快照 / 内核计时 / 固定项目流比较命令及测量纪律。
- `docs/python_sim.md`：Python 对应缓存、地图差量、回合重建、语义 / 编码不变，以及新增测试与实际覆盖统计。
- `docs/agent/README.md`：任务状态与本报告索引。两份计划保持原文。

## 验证与偏差

开发中修正：首次测量工具的 Variant 推断导致 Godot 脚本解析失败，补充明确类型后重新跑完基线；Python 内核计时工具最初误传构造参数，按现有 Kernel(scene.export()) 接口修正后重跑，该失败未产生有效计时；新增 flee 断言最初误写为 right，按已有上 / 下 / 左 / 右平局规则改为 up，未动生产 flee 选择规则。第一次实现的大图低档预演为 6.93 秒，未达基线三分之一，因此中止后续测量，将 Godot 反向 BFS 热循环改为局部数组访问，再次通过 110,000 查询；自查大图低档预演 3.29 秒、复核 3.02 秒，完整结果不变。首次尝试留在 `attempt-1-artifacts/`，不作为最终验收数据。

首次完整验证的 704 项测试本体全部通过，但旧面板汇总在 fixture 收尾时报错：固定场景数断言仍为 35，加入新场景后为 36（pytest `704 passed, 1 error in 171.25s`）。按本任务“已有断言不修改”的约束，保留原 155 场景清单及原汇总口径，把新增场景登记为 `navigation-case.json`、由默认 `test_navigation.py` 独立跑内部 / Godot 面板 / Python 面板三条路径，统计写入 `.godot/navigation-perf/parity-summary.json`；全局协议覆盖的实际清单仍包括新增场景，完整运行缺任一路就失败。分拆后局部验证 `7 passed in 10.60s`；测量实现、地图夹具及八个测量源码哈希保持不变。首次失败日志为 `full-verify-first.log`、`pysim-first.log`。

最终验证（顺序运行）：

| 命令 / 核对 | 结果 | 耗时与日志 |
| --- | --- | --- |
| `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh` | 退出 0；73 条 PASS（含导入与 pysim），0 失败套件；pysim `704 passed in 171.56s` | 总计 243.36 秒；`.godot/navigation-perf/full-verify.log`、`.godot/verification/` |
| `uv run --project pysim --extra torch --locked pytest pysim/torch_tests` | `36 passed, 1 warning in 2.99s`；warning 为环境缺少 NumPy 时 PyTorch 的初始化提示 | 命令总计 3.76 秒；`.godot/navigation-perf/torch-tests.log` |
| `git diff --check` | 退出 0 | `.godot/navigation-perf/diff-check.log` |
| 参考流最终复核 | 155 场景、314 文件全部相同 | 68.49 秒；`.godot/navigation-perf/reference-compare.log` |
| 8 个测量相关源码哈希 | 与最终实现全部一致 | `new-artifacts/sources.json` |
| 受保护目录差异 | 为空；工作区全量差异与交付 HEAD 均核对 | 见下方命令 |

`.godot/protocol-schema/coverage.json` 为 `complete=true`：internal 157 / 157、panel-godot 56 / 56、panel-python 56 / 56，缺失与多余用例均为空，包含新增独立场景。`.godot/navigation-perf/parity-summary.json` 的三条路径均完整匹配，六项实际行为覆盖全部存在。最终验证的命令、退出码和总用时另存 `.godot/navigation-perf/verification-results.json`。

```sh
git diff 9bfaaee..HEAD -- editor/core/analysis editor/core/scene editor/ui pysim/src/pysim/schema.json docs/sim_protocol.schema.json
# 提交前还用 git diff 9bfaaee -- 相同路径核对工作区，结果同样为空。
```


已有测试断言未修改；只在已有登记和驱动中增加新场景、新分支与覆盖统计断言。测试使用临时项目和空闲端口，不打开真实浏览器、不写真实设置；生成项目、日志、快照和测量探针均放 `.godot/`，不入库。不涉及 sim-rl。

## 交接

实现、正式测量与最终验证全部完成，交 Claude Code 验收 AC-N1–AC-N6，无未完成项。代码与本报告同一 `[Codex][execute] navigation-perf: …` 提交；不推送，不开始 analyse-polish。
