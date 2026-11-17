# 红蓝攻防场景与生成器

[文档导航](README.md) · [地图交互规则](interaction_rules.md) · [行为树](behavior_tree.md) · [使用说明](instruction/usage.zh.md)

本工具用现有地形、检测、capture / fps、行为树、拾取和信号搭建物理红蓝对抗场景，不增加仿真语义。生成器位于 `tools/redblue/`，规范示例位于 `pysim/examples/redblue/`。本阶段提供生成、校验、项目与双内核对拍；地图集训练、奖励、基线评估和难度校准属于后续阶段。

## 场景族与双方任务

每图一个红方 formatInput 角色，其余角色由内核行为树控制。外部程序从 `world.events` 读取信号、抓捕和出局，判断任务结果后发送 end；内核不会根据这些场景目标自动宣布胜负。全部外部角色出局时仍按既有协议自然结束。

| 族 | 规则 | 红方目标 | 蓝方任务及行为 |
| --- | --- | --- | --- |
| intrusion 入侵与巡逻 | capture，blue 为捕方 | 易档进入目标区；中 / 难档先拾取目标物，再到撤离区。被 camera / detection 报警或被抓则失败，时限内未完成也失败 | 发现 / 抓捕入侵者，或守到时限。巡逻守卫沿两点往返路线巡逻，发现敌人则追击，失去视野后按记忆搜索，再恢复巡逻 |
| pursuit 追逃 | capture，blue 为捕方 | 到达出口，或存活到时限；被抓失败 | 在红方逃脱或坚持到时限前抓住它；巡逻守卫追捕行为同上 |
| assault 据点攻防 | fps | 进入据点区，或消灭全部蓝方守卫；红方出局失败，时限内未完成也失败 | 阻止占领 / 歼灭并击倒红方，或守到时限。自定义树发现敌人后优先 attack，不可攻击则 chase，否则回到 home 等待 |

信号通过现有规则发出：

- `红方到达目标` / `红方撤离` / `红方逃脱` / `红方占领`：相应 area_enter，并要求触发者为 red；撤离还要求 actor_carries 目标物。
- `目标物已拾取`：红方触发 picked_up。easy 入侵没有目标物。
- `警报`：blue camera / detection 的 enemy_enter；不限制触发次数，停留不重复，离开后再进入会再次报警。
- `回合时限`：every 在该档时限触发一次。对追逃意味着红方存活成功，对另外两族用于外部超时判定。

所有信号 fields 为空。捕获使用 eliminated.cause=capture，fps 出局使用 cause=health；全灭判定读取在场角色 / 出局事件。信号与世界事件的先后顺序、同刻攻击及结束边界沿用[现有内核契约](interaction_rules.md)，本生成器不实现任务奖励或外部终止优先级。

## 版本 1 参数

| 参数 | easy 易 | medium 中 | hard 难 |
| --- | ---: | ---: | ---: |
| 网格（列 × 行） | 12 × 12 | 16 × 16 | 20 × 20 |
| 蓝方数量 | 1 | 2 | 3 |
| 入侵 camera 数量 | 1 | 2 | 3 |
| 入侵 detection 数量 | 0 | 1 | 2 |
| 内部障碍候选概率 | 0.10 | 0.16 | 0.20 |
| 红方观测等级 | map | map | local |
| 红 / 蓝视野范围（格） | 4 / 3 | 5 / 4 | 6 / 5 |
| 最短移动路径范围（步） | 18–36 | 26–64 | 34–80 |
| 回合时限（tick） | 60 | 100 | 160 |
| 回合时限（协议时间单位） | 3600 | 6000 | 9600 |

追逃和据点不含 camera / detection。各角色 quota=1，方向移动、wait 和红方 pick 耗时均为 1 quota；fps health=4、attack_quota=1、attack_damage=1。红方 360° 视野，蓝方 90°、初始向上，贴身感知沿用默认 1。蓝方用 map 观测；红方在 hard 使用 local。地图四周封墙，内部墙不可摧毁。红方出生在左下内侧，目标在右上内侧，中 / 难入侵的目标物在右下内侧。墙、蓝方位置 / 路线、检测区域和扫描帧由种子决定。

障碍密度统计只计内部格，不含固定边墙；它是通过可达性筛选后的实际比例，不一定等于候选概率。最短路径只计四向移动；需要拾取时为出生点→物品→撤离的两段最短路之和，不含 pick 本身。camera 两帧分别持续 2 / 3 tick，扫描不同的单格，均在机位曼哈顿距离 3 内。固定 detection 各监视一个格。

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
| --split | 必填，train / test |
| --seed-start | 起始种子；默认 train=0、test=1000000 |
| --count | 数量；默认 train=500、test=100 |
| --seed-end | 可替代 count，表示不包含的结束种子，不能与 count 同时给出 |
| --output | 必填，绝对路径，必须是新目录或空目录；不覆盖已有地图集 |
| --projects | 可选，在导出之外同时保存可直接打开的编辑器项目 |

训练种子只允许 0–999999，测试种子只允许 1000000–1999999，整个范围须处于指定划分内。非法参数、不可解种子超出重试上限或 IO 失败以非零码退出，并在 stderr 说明；成功 stdout 为一行 generated JSON，含清单路径和数量。失败可能留下本次已经写出的文件；工具不自动删除它们，重跑请选新目录。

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

正式地图集按研究计划放在同级 sim-rl 的 `data/redblue/v1/<族>/<档>/<train或test>/`，不入库。本阶段不修改 sim-rl；生成器测试与开发产物使用 `.godot/redblue-scenarios/`。原有 runs / .godot 产物不移动。

## 清单与确定性

清单 format=`redblue-mapset`、version=1、generator_version=1。生成结果改变时必须升 generator_version，旧清单不能冒充新数据。生成器 API 是 `RedblueGenerator.create(...)` 与 `generate(...)`，CLI、测试、示例和对拍共用这份实现。

| 清单字段 | 内容 |
| --- | --- |
| family、tier、split、seed_start、count | 本次生成参数与实际种子序列 |
| grid | columns、rows，同一档固定尺寸 |
| limit_ticks、path_range | 时限和本版本的静态路径检查范围 |
| maps | 按种子升序排列的地图条目 |
| summary.unique_layouts、unique_ratio | 布局数量与去重比例；完成的地图集不会含重复布局 |
| summary.distributions | shortest_path、obstacle_density、guards、cameras、detectors、retry 的频数表；密度按两位小数分箱 |

每个 maps 条目含 generator_version、family、tier、split、seed、retry、file（相对导出路径）、sha256（原文件字节摘要）、layout_sha256、statistics 和 roles。statistics 包含 shortest_path、obstacle_density、guards、cameras、detectors。roles 提供 red、blue、goal、success、timeout，以及入侵所需的 item / picked / cameras / detectors / alarm 稳定节点 id。启用项目输出时另有 project 相对目录。

布局摘要投影网格及各节点的空间属性：位置、格集合、阵营、跳跃端点、巡逻点和检测帧格集合；排除 UID、所有显示名称、巡逻停留时长、帧 tick 和其他非空间参数。单纯改名或修改停留时长不会抬高布局去重率。生成器遇到集合内重复布局时明确失败，不通过依赖集合顺序的重试改变同一种子的结果。训练 / 测试的独立全量检查还会比较两者的空间投影。

布局只使用明确设 seed 的 RandomNumberGenerator。子种子来自 `redblue/v<版本>/<族>/<档>/<种子>/<尝试编号>` 的 SHA-256 前 15 个十六进制位；最多 64 次尝试，retry=0 表示首次成功。UID 也从版本 / 族 / 档 / 种子确定性派生，并设置 UUID v4 的版本 / variant 位。初始固定节点经 NodeCodec.decode_scene 建立，再由 SceneTransaction 设置地图和对象，不调用随机 UUID 工厂。

同一版本、族、档和种子的导出字节固定，与输出路径、生成数量及 --projects 开关无关。导出使用现有 sim-scene v8 / NodeCodec 编码，清单摘要按原文件计算。可选项目内部的保存 revision / 临时文件名属于 ProjectStorage 的 IO 实现，不属于导出字节确定性承诺。

## 合法性、可达性与运行

候选布局会检查：出生点到目标可达；需要物品时两段路径都可达；路径长在该档范围内；蓝方出生点不相邻，也不在开局视野距离内；所有巡逻点在同一可达区域。camera / detection 的所有帧避开出生点和一条参考路径，因此至少有一条静态避检测路线。建图统一经 SceneTransaction.validate / commit，不跳过登记属性、引用或占位校验。

这些是静态可达性保证，行为树守卫仍会移动、发现和抓捕，不能据此声称任意策略必胜。不同档的直冲成功率、PPO 可学习性与奖励参数在阶段 2 校准，不在生成阶段宣称已验证。

仅需 Python 内核时直接加载 maps 下的导出文件。要在编辑器查看，生成时加 --projects，打开其 project.sim.json；用「运行」接入仿真网关后由外部程序控制红方。Godot 命令行运行器同样使用项目目录和清单中的 uid，主动连接一个空闲的面板仿真端口。这里不启动浏览器，也不占用固定端口。

## 验证

```sh
SIM_FRONT_NODE=/absolute/path/to/node ./tools/verify.sh redblue_scenarios
SIM_FRONT_NODE=/absolute/path/to/node ./tools/verify.sh
```

生成器套件检查九组各 500 个训练种子 / 100 个测试种子、跨划分空间去重、重复生成、九张规范示例、事务、开局安全、巡逻、帧范围、摘要、清单、项目回读及真实编辑器打开。Python 默认测试还检查 CLI 非法输入，以及九张生成图的真实 Godot / pysim 内部链路和两种进程经真实面板的字节对拍。

固定图没有为测试改动角色或规则。相同脚本回合在原图 reset 后探测目标、检测区域及对抗，覆盖 capture、attack、camera / detection 的 enemy_enter 警报、pick 和撤离信号。每张图进入协议覆盖的实际用例清单；完整 verify 缺任何一条链路用例会失败。专用事件覆盖汇总在 `.godot/redblue-scenarios/parity-summary.json`；原有随机 / 定点场景的汇总继续独立保留。
