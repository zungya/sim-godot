# wander-faction-perception：阶段 2 验收

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 2）。AC4–AC7 通过；阶段 3 等待用户下达执行指令
- 依据：
  - [计划](004-wander-faction-perception-plan.md)（交接提交 bb9aed9，用户确认）；
  - [阶段 1 验收单](008-wander-faction-perception-phase-1-review.md)（b708d54）；
  - [阶段 2 执行汇报](009-wander-faction-perception-phase-2-execution.md)（Codex）。
- Git 基线：sim-front b708d54efe4acda9eba9e2902af1de81145b63b9
- 审查目标：sim-front ed3fb5ec94a2e2044713b5f035a1d647f3906b3b（实现、测试、对拍与文档）、91783a9（汇报与索引）
- 下一接手者：用户（决定何时下达阶段 3 执行指令）；阶段 3 由 Codex 在 sim-rl 执行

## 审查范围

逐行阅读 b708d54..91783a9 的全部 31 个文件：

- **两种内核：**
  - 观测生成（`simulation_observation.gd` / `observation.py`）中的共享格并集和 faction 块；
  - 行为树运行时合并共享敌人；
  - 内核补齐 faction_sharing 的默认值。
- **场景模型：** node_types 新增 faction_sharing（vision 组，沿用 `omit_default`），以及 Schema 副本。
- **pysim.rl：** 编码器把 faction 块合并进现有通道。
- **测试与对拍：**
  - pysim 的 `test_faction.py`、torch 的 `test_encoding.py`，以及 parity 和 gateway parity 的共享覆盖统计；
  - Godot 的观测、行为模拟、模型、编解码、存取、导出和角色视野 UI 套件；
  - 对拍随机用例的生成。
- **文档：** sim_protocol.md 及其 Schema 与反例、behavior_tree.md、scene_format.md、python_sim.md。

独立核对：

1. **完整验证：** `./tools/verify.sh` 与 pysim.rl 的 torch 测试。
2. **导出字节稳定：** 用新提交的生成器重新生成全部 27 组红蓝 v3 地图集，与 sim-rl 的正式地图集逐文件比对。
3. **跨仓库影响：** 在新 pysim 上运行 sim-rl 的 pytest、standard-envs 的逐步等价工具和检查点复现工具。

## 结论

**通过。** 两种内核按 D4 生成 faction 块，写法逐行对应：

- **信息来源：** 在场的同阵营角色（视野）、同阵营摄像头（当前帧）和同阵营检测区（覆盖格）；
- **块内容：**
  - visible_cells 取并集，按 y、x 排序；
  - characters 是并集格内的角色加所有在场队友，不含自己；
  - objects 是并集格内的物品；
  - cameras 是所有同阵营摄像头加并集格内的敌方摄像头；
  - 条目格式与 seen 相同，blocked 相对接收者计算；
- **未开启时：** 不输出 faction 块。

行为树按 id 去重，把只在共享中出现的敌人加在自己看到的敌人之后；地形和避障仍只用自己的感知。编码器把共享格并入 visible、把共享实体并入现有通道，同一角色只计一次，通道数和特征数不变。

## 验收项

| AC | 复核与证据 | 结论 |
| --- | --- | --- |
| AC4 | **属性：**<br>- faction_sharing 是布尔值，默认 false，放在 vision 组；<br>- 取默认值时导出省略，节点文件仍保存；<br>- 有模型、编解码、存取、导出、Schema 和原生复选框的测试。<br>**两种内核的测试：** 共享格并集、实体顺序、队友出局、摄像头换帧，以及未开启时不输出 faction 块。<br>**协议：** 仍为 v5，Schema 新增 factionObservation，并有示例和反例 | 通过 |
| AC5 | **行为树：** 敌人只被摄像头、检测区或队友看到时，开启共享的守卫会发现、追击并记住最后位置；不开启时等待。pysim 另外验证了逃离；Godot 测试覆盖同样的情形 | 通过 |
| AC6 | **编码：**<br>- 共享格并入 visible，共享实体并入敌我、物品、摄像头、阻挡和生命值通道；<br>- 同一角色只计一次；<br>- 仍为 36 个通道、108 个特征，动作掩码不变；<br>- 关闭共享时编码逐项相同；<br>- torch 测试 40 passed | 通过 |
| AC7 | **对拍：** 我复跑 `./tools/verify.sh`，66 个套件全部 PASS，pysim 765 passed。<br>- 内部链路有 30 个共享会话，外部控制和行为树控制两种接收者都覆盖到，共 1,703 次共享观测，其中 1,241 次在 faction 中报告了接收者自己没看到的敌人；<br>- 两条面板链路各 5 个会话、288 次共享观测、181 次远端敌情，三条链路逐字节一致；<br>- 阶段 1 的游走覆盖数没变（793 / 96 / 96）。<br>**旧场景：** 我重新生成的 27 组 v3 地图集与正式地图集逐字节相同；执行者用基线重放 165 张旧场景，11,874 行消息全部一致 | 通过 |

## 独立实测

| 核对 | 结果 |
| --- | --- |
| `./tools/verify.sh` | 66 个套件全部 PASS，0 个失败；pysim 765 passed；用时 225 秒 |
| pysim.rl torch 测试 | 40 passed |
| 重新生成 27 组 v3 地图集 | 6,327 个文件与 sim-rl 正式地图集逐字节相同 |
| 新 pysim 上的 sim-rl pytest | 236 passed |
| standard-envs 逐步等价工具 | 180 张正式测试图、11,359 步与 Gymnasium 相同（sim-front 91783a9） |
| 检查点复现工具 | c1 三族易档 300 行与正式评估相同，成功数 2 / 4 / 49 |

`./tools/verify.sh --native character_vision_ui` 没有复跑；这一项只新增了一个复选框，执行者已运行 headless 60 项、native 68 项检查。

## 非阻塞后续项

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N1 | **检测区的覆盖格也会「看到」物品：** 按 D4，检测区的覆盖格并入共享格，所以格内的物品也会出现在 faction 块中。现实中检测区更接近只报告有人进入的传感器，这里给的信息稍多 | 第 3 步设计蓝方观测时再决定是否只让检测区报告角色；改动需要升级观测语义并重新对拍 |
| N2 | **共享开启后观测变慢：** 执行者测得 Python 观测生成从约 49,700 次 / 秒降到约 26,300 次 / 秒；共享只在显式开启时生效 | 第 3 步测吞吐时一并记录 |
| 沿用 | 阶段 1 验收单的 N1：默认种子在批量副本之间相同 | 在阶段 3 落实 |

## 验收证据与交接

审查脚本与日志在 `.godot/review-wander-faction-perception/phase2/`，都不入库：

| 核对 | 脚本 | 日志 / 产物 |
| --- | --- | --- |
| 完整验证、torch 测试、地图集重新生成、sim-rl 的测试和两个工具 | `rerun.sh` | `rerun.log`、`verify.log`、`torch-tests.log`、`regen-compare.json`、`sim-rl-pytest.log`、`sim-rl-equivalence.json`、`sim-rl-checkpoints.json` |

对拍覆盖汇总在 `.godot/pysim-parity/summary.json` 和 `.godot/pysim-gateway-parity/summary.json`，由本轮 `verify.sh` 生成。

- **测试环境：** 测试使用空闲端口；没有打开浏览器，也没有写入真实设置；没有关闭用户的编辑器或面板。
- **卫生检查：** 没有残留进程；sim-rl 只有 Finder 生成的 .DS_Store 未跟踪文件；sim-front 工作区只有本验收单和索引的改动。

**交接：** 阶段 2 验收通过。阶段 3（sim-rl 接入种子与共享感知）等待用户下达执行指令，由 Codex 在 sim-rl 执行。两个仓库都没有推送。
