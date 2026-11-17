# redblue-scenarios：阶段 1 生成器与场景族执行汇报

- 任务 ID：redblue-scenarios
- 日期：2026-11-18（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 已完成，待 Claude Code 验收；阶段 2 未开始
- 依据：[已确认计划](001-redblue-scenarios-plan.md)，交接提交 `10b70195c2a322dd1b4a471274c54a7631a131b6`；用户本次只授权阶段 1，D1–D5、D9、D10，验收 AC1–AC7。
- sim-front Git 基线：`10b70195c2a322dd1b4a471274c54a7631a131b6`。代码、测试、示例、正式文档、本报告与索引同提交，不预填自身 SHA；真实 head 由交接回复和本报告引入提交确定。
- sim-rl 基线及当前 HEAD：`323d326c72e1c23588399963adaac07a7df894db`，本阶段没有修改。保留原有未跟踪 `.DS_Store`、`scenarios/.DS_Store`，没有提交或删除。
- 下一接手者：Claude Code。

## 完成与证据

| AC / 决策 | 改动与实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 / D1–D3 | tools/redblue 提供三族三档、train / test、起始种子与 count / 排他 seed-end、输出目录及可选项目；非法输入非零退出；新建完整清单 | 默认数量实际生成 18 个集合；CLI 10 项拒绝回归；项目输出 / 读取测试 | 已完成 |
| AC2 / D2、D3 | 事务检查、目标 / 物品 / 撤离静态可达、路径长度范围、开局不被检测 / 不邻敌、巡逻可达、摄像头帧合法；保留避开检测的静态参考路径 | 默认套件对 5,400 张图逐图检查；独立 Python BFS 及 pysim 加载复核全部导出 | 已完成 |
| AC3 / D3、D4 | 生成器版本 1；UID 与子种子确定性派生；同种子导出字节固定；清单摘要按原文件计算；九份规范示例为 train seed=0 | 重复生成、项目开关不影响导出、项目回读、九份规范文件比对；5,400 个文件 SHA-256 全部匹配 | 已完成 |
| AC4 / D4 | 种子空间强制分离；布局摘要排除 UID / 名称 / 非空间参数；每组训练 500 / 测试 100，全部空间布局唯一；清单有统计频数分布 | 每组 600 张跨划分比较，训练去重率均 100%，跨划分交集为 0；另用独立空间投影复核 | 已完成 |
| AC5 / D5 | 九张生成图进入默认内部链路、Godot 经面板、pysim 经面板对拍；使用同一生成 API，不复制建图；所有实际消息行继续校验 | 27 个新增链路用例通过；每条链路覆盖 capture、attack、camera_alarm、detection_alarm、pick、evacuation；完整覆盖清单无缺失 | 已完成 |
| AC6 / D3 | --projects 写出真实 ProjectStorage 项目、底图资产；可在编辑器打开，由真实命令行运行器连接面板并完成回合 | 项目回读 / 再导出字节相同，真实应用 / ProjectController 打开无 error 且干净；九图真实面板回合通过 | 已完成 |
| AC7 / D9、D10 | 工具、族模块、公共布局 / 建图、测试、九份示例按计划位置；技术文档、导航、开发验证说明、中英使用说明同步 | 完整 verify.sh 与 git diff --check 通过 | 已完成 |

## 实现与边界

- `tools/redblue/generate.gd` 是 CLI；`generator.gd` 是共用 API 与清单 / 保存实现；`layout.gd` 负责静态布局、最短路、可达区域与确定性候选；`build.gd` 组合事务操作；三个 families 模块仅配置各族规则和对象。
- 初始化固定节点通过 NodeCodec.decode_scene，再由 SceneTransaction 设置地图和全部对象，统一 validate / commit。没有为了固定 UID 调用随机 UUID 工厂。布局 RNG 明确设种子；UID、子种子均由版本 / 族 / 档 / 种子的 SHA-256 派生，子种子再包含尝试编号。最多 64 次，retry 记录实际失败候选数。
- 入侵为 blue 捕方的 capture：易档到目标，中 / 难档目标物加撤离条件，摄像头 / 检测区 enemy_enter 发警报。追逃同样为 capture，到出口或存活到时限。攻防为 fps，蓝方自定义行为树优先攻击 / 追击，未发现敌人时回守 home。超时通过现有 every 信号表达，由外部任务判定；生成器不增加内核自动胜负。
- 训练种子固定允许 0–999999，测试允许 1000000–1999999。单图结果不依赖集合生成顺序；集合出现重复布局时明确失败，不用集合上下文改变种子结果。空间摘要含网格、位置、格集合、阵营、端点、巡逻点与检测帧；排除 UID、显示名称和停留 / 帧时长等参数，测试证明改这些元数据不会抬高去重率。
- 清单含生成器版本、族 / 档 / 划分 / 种子、retry、相对路径、导出字节 SHA-256、布局摘要、统计、角色 / 目标 / 通道 id；启用项目时增加相对项目路径。顶层给出尺寸、时限、路径范围和全部统计频数分布。
- 默认只写导出；可选项目通过 ProjectStorage.import_asset / save_project 保存。新目录或空目录才接受，不覆盖旧地图集，不自动删除失败产物。项目 revision / 临时文件名不属于导出确定性承诺。
- 只用现有摄像头、检测、capture、fps、行为树、拾取、规则与信号；没有修改 core、pysim/src、schema、协议、导出格式、观测、事件、仿真语义或 sim-rl。没有新增训练 / 奖励 / Gym 接口，没有开始阶段 2。

## 最终默认参数

| 参数 | easy | medium | hard |
| --- | ---: | ---: | ---: |
| 网格 | 12×12 | 16×16 | 20×20 |
| 蓝方数量 | 1 | 2 | 3 |
| 入侵 camera / detection | 1 / 0 | 2 / 1 | 3 / 2 |
| 内部障碍候选概率 | 0.10 | 0.16 | 0.20 |
| 红方观测 | map | map | local |
| 红 / 蓝视野范围 | 4 / 3 | 5 / 4 | 6 / 5 |
| 最短移动路程范围 | 18–36 | 26–64 | 34–80 |
| 时限 tick / 协议单位 | 60 / 3600 | 100 / 6000 | 160 / 9600 |

角色 quota=1；红方标准方向 / wait / pick 耗时均为 1 quota。红方视角 360°，蓝方 90°、初始向上，贴身感知默认 1；蓝方观测为 map。fps 为 health=4、attack_quota=1、attack_damage=1。摄像头在机位曼哈顿距离 3 内轮转两个不同的单格帧，持续 2 / 3 tick；固定检测区每个一格。所有检测格避开静态参考路径。入侵 camera 数取计划允许范围上沿，其他族没有这些检测源。

时限、障碍概率、路径范围及上述辅助参数是本版本的明确值，未修改计划。这里保证静态可达和开局安全，不声称守卫移动下任意策略能赢；D8 的难度校准和可学习性留给阶段 2。

## 全量地图集复核

实际执行了 18 条 CLI 命令，省略 count / seed-start，以验证 train 默认 500、test 默认 100 及不重叠的起点。例如：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --no-header --path . -s res://tools/redblue/generate.gd -- --family intrusion --tier easy --split train --output /Users/zungya/Project/godotProject/sim-front/.godot/redblue-scenarios/datasets/intrusion/easy/train
```

实际产物全部放 sim-front 的 `.godot/redblue-scenarios/datasets/`，没有写入 sim-rl。独立脚本逐图校验 SHA-256、pysim 加载、BFS 路程、空间投影去重，以及每份清单的分布频数。5,400 张 / 18 份清单全部通过，生成及这些复核合计约 45.95 秒，数据约 74 MiB；这不是内核性能基准。

| 族 / 档 | train / test 数量 | 两划分唯一布局 | 实测最短路程范围 | train / test 平均内部障碍密度 | 最大 retry |
| --- | ---: | ---: | ---: | ---: | ---: |
| intrusion/easy | 500 / 100 | 600 | 18–18 | 0.0974 / 0.0920 | 2 |
| intrusion/medium | 500 / 100 | 600 | 26–48 | 0.1564 / 0.1563 | 3 |
| intrusion/hard | 500 / 100 | 600 | 34–68 | 0.1959 / 0.1946 | 4 |
| pursuit/easy | 500 / 100 | 600 | 18–18 | 0.0953 / 0.0944 | 1 |
| pursuit/medium | 500 / 100 | 600 | 26–28 | 0.1577 / 0.1573 | 2 |
| pursuit/hard | 500 / 100 | 600 | 34–40 | 0.1978 / 0.1955 | 3 |
| assault/easy | 500 / 100 | 600 | 18–18 | 0.0974 / 0.0943 | 1 |
| assault/medium | 500 / 100 | 600 | 26–34 | 0.1573 / 0.1520 | 2 |
| assault/hard | 500 / 100 | 600 | 34–38 | 0.1981 / 0.1963 | 3 |

全部训练集空间去重率 100%，每组 train / test 空间交集为 0。共 556 张使用过确定性重试，最大 retry=4，即第五次候选成功，没有失败种子。统计密度排除外围固定墙；需要物品的路径包含物品前后两段，不含 pick 本身。

## 对拍与覆盖

对拍生成器调用 RedblueGenerator.create / save_project，每组使用 train seed=0，产出与九份提交示例完全相同的项目 / 导出。红方脚本在未改动的生成图上依次探测目标、检测和对抗；每次 reset 恢复原图，不替换角色位置、规则或行为树。

| 链路 | 新增场景数 | 任务消息数 | 新场景事件覆盖 | 结果 |
| --- | ---: | ---: | --- | --- |
| 内部链路：Godot / pysim connect / Session | 9 | 841 | attack、camera_alarm、capture、detection_alarm、evacuation、goal、health、pick | 全部字节一致 |
| Godot 进程经真实面板 | 9 | 841 | 同上 | 全部字节一致 |
| pysim 进程经真实面板 | 9 | 841 | 同上 | 全部字节一致 |

协议覆盖清单从真实 cases.json 推导，新增九图都在 expected / actual 集合中：内部链路 **165 / 165**，panel-godot **64 / 64**，panel-python **64 / 64**；missing / unexpected 都为空，complete=true。完整 verify 的覆盖完整性断言仍然强制执行。新场景的专用汇总与旧随机 / 定点场景汇总分开保存，原有 120 随机、35 定点覆盖保持通过。

`test_redblue.py` 提供 27 个链路用例和 10 个 CLI 拒绝用例；每条真实服务端行和已接受客户端行仍走既有协议规范检查。没有发生双内核分歧，也没有修改仿真实现来让结果对齐。

## 项目与文档

`--projects` 的三个批量测试项目经 ProjectStorage 回读、再导出，字节与同种子的纯导出相同；用真实 EditorApplication / ProjectController 打开，模型、树、底图无 error，项目保持干净。默认对拍中的九个项目由 run_sim.gd 在空闲端口接入面板，执行完整脚本回合并正常退出。

另保留一个便于审查的当前项目：`.godot/redblue-scenarios/project-example/projects/0000000/`（intrusion / medium / train / 0），其导出与规范 intrusion_medium.simscene.json 字节相同。生成命令与清单位于其父目录。

文档逐项同步：

- `docs/redblue_scenarios.md`：双方目标、族 / 档参数、信号、CLI、目录、清单字段、子种子 / UID、空间摘要、静态可达保证、项目和验证方式。
- `docs/README.md`：新增技术文档导航。
- `docs/development.md`：新增 redblue_scenarios 套件条目，说明默认对拍新增九图。
- `docs/instruction/usage.zh.md`、`usage.en.md`：各新增 G 节，给出短命令、输出、双方控制、可复现和后续阶段边界。

## 最终验证、偏差与交接

- `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh`：**通过，0 failed suites**。新增 Godot 套件 **99,074 checks / 0 failures**；Python **734 passed，181.71 秒**。完整日志为 `.godot/redblue-scenarios/verify-full.log`，逐套件日志及覆盖副本见 verification-evidence/。
- 单独生成器套件通过，顺序执行 5,400 图及项目 / 编辑器检查约 21.04 秒；独立 redblue Python 测试最终局部运行 **37 passed，24.78 秒**，之后完整 verify 又全部通过。另手动验证 --seed-start 1000000 / --seed-end 1000002 恰生成两个种子，不包含结束值（range-example/ 及 .log）。
- `git diff --check`：通过。没有 UI 实现修改，按计划未运行 native / display，也没有训练、基线评估或难度校准。测试不开真实浏览器、不改真实用户设置；所有网络夹具使用空闲端口，不占用 5577 / 5578 / 8765 / 8766；保留用户原有进程。
- 开发中修正了 CLI 构造函数返回写法、GDScript 常量 / 类型推断、面板夹具导入和编辑器检查接口；失败检查结束后修复重跑。摄像头扫描也在本次首次发布前收紧为机位附近不同帧。最终九份示例、全量集合与覆盖均以当前版本 1 的实现核对通过。没有语义 / 格式偏差，无须交 PM 处理新语义。

所有新临时产物都在 `.godot/redblue-scenarios/`，不入库：`check-datasets.py`、dataset-validation.json / .log、datasets/、project-example/、generator-tests-3.log、parity-third.log、parity-summary.json、parity/、verify-full.log，以及 verification-evidence/ 的 redblue_scenarios.log、pysim.log、protocol-coverage.json、redblue-parity-summary.json 和旧覆盖汇总副本。旧 .godot / runs 产物保持原位。

代码、九张示例、测试、文档、本报告与索引在 sim-front 同次 `[Codex][execute]` 提交；没有推送，没有改计划，sim-rl 未修改。请 Claude Code 验收阶段 1 的 AC1–AC7；执行者提交后停止，阶段 2 需用户另行授权。
