# python-sim：阶段 1 验收与返工计划

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：返工（R1–R6；AC1.1、AC1.5、AC1.6 部分不满足，AC1.4 有一处偏差）
- 依据：[计划](002-python-sim-plan.md)（交接时的提交 d3596ee）；[Codex 阶段 1 执行汇报](003-python-sim-phase-1-execution.md)
- Git 基线：d3596ee001d5ec323b767dcdbd2faea64706f697
- 审查目标：427038048a7b41afcd79369006653ddb5f4b3e0f（python-sim 阶段 1 执行提交）
- 下一接手者：用户向 Codex 下达返工指令后由 Codex 修复，完成后交回 Claude Code 复审

## 审查范围

d3596ee..4270380 的 52 个文件：

- Godot：新增 StrictJson.stringify（D8），NodeCodec、项目清单、SimulationProtocol.encode 和 run_sim 的 ready 行改用它。仿真内核与协议语义未改。
- pysim：json_text、_numbers（Grisu2）、scene 与 schema.json、cells、kernel、observation、protocol、`__main__`；uv 工程文件、THIRD_PARTY_NOTICES 与 Apache 2.0 许可证。
- 测试：pysim/tests 共 254 项（71 项需要真实 Godot）；tests/pysim_parity 的生成器与编辑器导出互操作脚本；JsonControlFixture 与 5 个 Godot 套件的 D8 用例；verify.sh 接入 pysim。
- 文档：新增 python_sim.md；AGENTS.md「Python 仿真同步」一节，README、docs/README、architecture、development、roadmap、scene_format、sim_protocol。

逐行阅读 pysim 全部源码，与 Godot 的 Simulation、SimulationObservation、SimulationProtocol、SimulationServer、CharacterVision、PropertySpec、SceneRules、BehaviorTreeData、CellOccupancy 逐段对照，再对照计划的 D1–D8、P1–P10 与 AC1.1–AC1.9。另做七项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 独立对拍：用自己的生成器和客户端连接真实 run_sim.gd，与 pysim 逐行比对，见下文。
3. 加载校验差分：以 Godot 的 NodeCodec + SceneRules 为裁判，逐个比对 9,978 个变异导出的接受 / 拒绝判断。
4. 字节与边界探针：TCP 原始字节行、custom_properties key 的首尾空白、浮点极值格式、Godot 的浮点读回。
5. 在干净 clone 中运行 pytest；缺少 uv 时的 verify 门禁；`python -O`；`python -m pysim run` 与示例客户端对照。
6. D8 写出耗时。
7. 对拍门禁的检出能力：向 pysim 副本注入 10 种语义错误，运行仓库的 pytest。

## 结论

返工。pysim 的内核、观测与协议状态机和 Godot 一致：独立对拍 23,963 行服务端消息全部逐字节相同。加载校验与 Godot 的判定几乎完全一致，D8 的转义结果正确。有六个问题需要修复，范围都小，一并处理：

- R1：行接口处理原始 NUL 字节和行首 BOM 的方式与 run_sim 不同，违反 D2。
- R2：干净检出、且本机装有 Godot 时，pytest 不能直接运行。
- R3：D8 的写出实现让 Godot 写 JSON 慢约 6 倍，命令行每条消息的服务端耗时约变为 1.8 倍。
- R4：`python -O` 下会话不推进。
- R5：custom_properties 的 key 首尾空白少判断 U+180E。
- R6：默认对拍覆盖不到不可拾取的物品和 destroy 的目标优先级，向 pysim 注入这两种错误时 verify 仍然通过。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | **部分满足**，见 R2。工程按 P1 建立：pysim/、导入名 pysim、`.python-version` 3.12、requires-python >=3.12、核心零依赖、pytest 开发组、uv.lock、`.gdignore`、`.gitignore`。导入后的 Godot 文件系统缓存与全局类缓存都没有 pysim 条目。但干净 clone 中直接运行 `uv run --project pysim --locked pytest`，对拍报 `Could not find base class "VerifySuite"`。汇报中的 AC1.1 证据只换了全新的 Python 环境，仓库仍是已导入过 `.godot/` 的工作区 |
| AC1.2 | 满足，但同一修改带来性能回退，见 R3。名称、notice 文字等字符串含任一控制字符时，节点文本可以读回，第二次保存稳定；导出、协议消息与项目清单能被 StrictJson、pysim 和 Python json 严格解析。无控制字符时输出与修复前逐字节相同；版本未变 |
| AC1.3 | 满足。StrictJson 的拒绝规则逐条有用例。编码与 Godot 逐字节相同：生成器的 1,010 个浮点位模式，我补测的极值（1e+300、1.7976931348623157e+308、9.007199254740994e+15、1e+21、5e-07 等）也相同，中文、emoji、控制字符也已覆盖 |
| AC1.4 | **基本满足**，有一处偏差，见 R5。加载校验覆盖「外部读取与校验」的每类规则，错误带稳定代码与路径；不认识的版本、类型、字段提示需要更新；编辑器 Mod+E 与 export_scene.gd 的导出能读取；schema 副本逐字节相同。差分结果见下文 |
| AC1.5 | **部分满足**，见 R6。默认对拍有 60 个随机和 7 个定点会话，共 134 回合、3,617 条消息，全部一致；独立对拍结果见下文。文档的完整示例逐字节相同；行为树角色与 capture / fps 会话报 STAGE_2_REQUIRED。eliminated 只有出局才会触发，阶段 1 的无规则内核不会产生出局，同意汇报的解释，留到 AC2.2 对拍。但默认对拍没有覆盖本阶段的全部功能：不可拾取的物品和 destroy 的目标优先级都没有被检验 |
| AC1.6 | **部分满足**，见 R1、R4。字典接口、行接口、便捷方法以及 receive / advance 批量边界与命令行宿主一致（独立对拍包含 393 次批量发送）；check / run 能处理编辑器的真实导出。同一场景、同一种子下，run 与示例客户端连接 Godot 的结果一致（25 次决策，tick 4）。错误文件给出路径 |
| AC1.7 | 满足。默认流程和单独指定 `pysim` 都运行 pytest；PATH 中没有 uv 时，`./tools/verify.sh pysim` 打印原因并以 2 退出，不选 pysim 时其他套件不受影响；PYSIM_REQUIRE_GODOT=1 使对拍不能被跳过 |
| AC1.8 | 满足。AGENTS.md 新增「Python 仿真同步」一节，「新增对象类型与属性」第 6 步与「验证与资源」各补一句；python_sim.md 写明安装、加载、接口、控制方式、对拍、版本和模块对应；其余文档已同步，变更文档的 228 个本地链接与锚点全部有效。R1、R5 修复时需同步说明 |
| AC1.9 | 满足。见「验收证据」 |

### 独立对拍

- 场景：`.godot/python-sim-review/p1/make_projects.gd` 随机生成 150 个无规则、无行为树控制的项目，结构随机。地图 4–14 格；角色 1–7 个，位置、Priority、Layer（含 1、2³¹、全 32 位）、占位、视野、Quota、动作栏均随机；0–3 个 camera（1–4 帧）、0–3 个 detection、0–6 个物品、0–2 面墙、0–2 道门（pass_event 随机），还有不占位的墙、ground / floor、未加载地形、0–3 个 jump、area，以及未被引用的 behaviorTree。名称和 notice 含中文、emoji、引号、反斜杠和控制字符；cell_m 包括 1e-15、1e15 与 17 位有效数字的小数。各项目经事务保存、读回，再从读回的文档导出。
- 客户端：`parity_driver.py` 每会话打 1–3 回合，每回合 20–200 步，随机穿插 observe（子集、未知角色、重复）、不可用 / 未列出动作、缺漏批次、字段错误、actions 与 observe 同次发送、中途 end / reset、episode_ended 和 close；每行先由 pysim 生成期望，再与 run_sim.gd 实际返回的字节比较。
- 结果：150 个会话全部一致，共 23,963 行：hello 150、request 20,697、error 1,945（7 种代码）、observation 881、ended 290。世界事件覆盖全部 8 类，共 97,638 条。8 种动作都有：移动成功 12,589 次、blocked 1,365 次、out_of_grid 3,251 次，destroy 成功 1,156 次、target_missing 3 次，jump 成功 115 次、destination_blocked 56 次，pick 107 次。角色观测等级分布为 local 197、map 181、global 154，Quota 1–5 各约 100；13,402 条消息处在分数时刻；最远推进到 346 tick。

### 加载校验差分

`loader_diff.py` 从 50 个导出生成 9,978 个变异：每种 kind 的边界与错误类型（含 4,179 个名称变异、528 个行为树、470 个 node_refs、240 个 signal_list）、1,127 个跨节点变异（重复名称 / 大小写名称、大小写 id、保留 id、非法 id、parent、Priority、角色压到他人或障碍上、11 个角色、两个 noticeCli、删除被引用节点、未知类型）以及 500 个 cell_m 变异。`export_oracle.gd` 把每份导出改写成节点文本，交给 NodeCodec.decode_scene 和 SceneRules 判定，再与 pysim 比较。只有三组判断不同：

- 19 个未排序 cells：导出契约要求按 y、x 排序，节点文本不要求，属于设计上的严格。
- 12 个 terrain.kind 改为空、条件属性却仍留在导出中：导出契约要求此时只有 name / kind / cells，属于设计上的严格。
- 4 个 key 首尾为 U+180E：Godot 拒绝，pysim 接受，即 R5。

### 对拍门禁的检出能力

`mutation_check.py` 把 pysim 复制一份，每次注入一种语义错误，再用仓库的 pytest（含 60 个随机和 7 个定点会话）运行。10 种中有 8 种被检出：地形 blocked 恒为 false、检测不分阵营、timer 先于切帧、elapsed 从回合开始算、视野角度去掉 1e-9 容差、global 角色缺 carried、打开的门仍挡视野、触发器丢失 actor，失败项 16–67 个。没有检出的两种是 pick 忽略 can_be_picked 和 destroy 先选 terrain（原顺序为 camera、object、terrain），254 项全部通过。原因是生成器的物品都可拾取，角色面前也从不同时出现可摧毁的 camera / 物品与地形。用独立对拍运行这两份注入后的 pysim，60 个会话中分别有 13 个和 5 个不一致，说明二者都是可观察的语义差异，即 R6。

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R1 | `pysim/src/pysim/protocol.py:42` 的 `_receive_text` 与 `json_text.py:173` 的 `loads`。Godot 的 SimulationServer 先校验整行 UTF-8，再用 `get_string_from_utf8` 解码（`simulation_server.gd:97`）：该方法去掉一个行首 BOM，并在第一个 NUL 字节处截断。pysim 两者都不做。探针 `.godot/python-sim-review/p1/nul_probe.py` 的 16 种字节行中有 6 种不一致：`{"type":"start","world_state":false}\0` 在 Godot 中正常开始回合，pysim 报 malformed_json；`{"type":"end"}\0garbage` 和行首 BOM 的 `{"type":"end"}` 在 Godot 中得到 not_started，pysim 报 malformed_json；`{"type":"close"}\0…` 在 Godot 中关闭会话，pysim 报错；字符串内的 NUL 在两边都报 malformed_json，但 message 不同。回车、行尾 BOM、两个 BOM、非法 UTF-8 等其余 10 种一致 | 行接口（bytes 与 str）对任何字节都与 run_sim 相同：先整行校验 UTF-8，去掉一个行首 BOM（str 为 U+FEFF），在第一个 NUL 处截断。这延续用户对 `\u0000` 的决定（复现 Godot，并在文档说明）；若用户改为修改 Godot，需另行交 PM 决定。test_parity 的非法行列表加入以上 NUL 与 BOM 用例并通过 TCP 逐字节比对；nul_probe.py 的 16 种全部一致；python_sim.md 写明行边界的解码规则 | Codex | 待修复 |
| R2 | `pysim/tests/conftest.py:29` 的 `generated` 夹具直接用 `-s` 运行生成器。干净 clone 没有 `.godot/` 的全局类缓存，本机 Godot 在默认位置时，对拍报 `SCRIPT ERROR: Parse Error: Could not find base class "VerifySuite"` 而失败。补一次 `--headless --editor --import --quit`（约 1.6 秒）后，同一 clone 中 254 项全部通过 | pytest 会话在生成前自行完成 Godot 资源导入（与 verify.sh 的导入步骤相同），导入失败时给出明确原因。全新 `git clone` 后直接运行 `uv run --project pysim --locked pytest` 全部通过；没有 Godot 时对拍跳过并说明原因。汇报附干净 clone 的实际运行记录 | Codex | 待修复 |
| R3 | `editor/core/scene/strict_json.gd:14` 的 stringify 对 JSON.stringify 的输出逐个字符循环，无论是否含控制字符。探针 `edge_probe.gd`：119 KB 的无控制字符数据，JSON.stringify 1,655 µs，StrictJson.stringify 10,635 µs（6.4 倍）。探针 `perf_probe.gd`：40 个场景、6,080 条真实协议消息（平均 3.4 KB），每条消息的仿真推进 326 µs，编码从 57 µs 增至 353 µs，服务端每条消息耗时约变为 1.8 倍。NodeCodec 写每个标量、导出和清单都经过这段循环 | 不含原样控制字符和 `\v` 的输出直接返回 JSON.stringify 的结果（例如先在 C++ 层做一次查找），只在需要时修复。edge_probe.gd 的 119 KB 数据上 StrictJson.stringify 不超过 JSON.stringify 的 1.3 倍；含控制字符时输出不变，D8 的全部现有用例和对拍通过；汇报给出修复前后的耗时 | Codex | 待修复 |
| R4 | `pysim/src/pysim/kernel.py:165` 的 `assert self.submit(id, 'wait')` 与 `protocol.py:147` 的 `assert self.kernel.submit(id, actions[id])` 把有副作用的提交写在 assert 中。`python -O` 或 PYTHONOPTIMIZE 会删掉整条语句：实测五次 actions 后时间仍为 0，每次都返回同一批 4 个角色的 request；不加 -O 时时间依次为 15、20、24、30、40 | 先保存 submit 的返回值再断言（与 Godot 的 `var accepted := submit(...)` 相同），pysim 中没有带副作用的 assert。补一条测试：以 `-O` 子进程运行一段会话，输出与不加 -O 时逐字节相同 | Codex | 待修复 |
| R5 | `pysim/src/pysim/scene.py:237` 的 `space()`。Godot 的 key 首尾检查使用 `(*UCP)(^\s\|\s$)`（`property_spec.gd:9`）。逐个扫描 U+0001–U+FFFF，Godot 认定的空白共 26 个：U+0009–U+000D、U+0020、U+0085、U+00A0、U+1680、U+180E、U+2000–U+200A、U+2028、U+2029、U+202F、U+205F、U+3000。pysim 只少 U+180E（Unicode 6.3 起归入 Cf，但 PCRE2 的 `\h` 仍包含它）。差分中 4 个首尾为 U+180E 的 key 被 Godot 拒绝、被 pysim 接受 | key 首尾空白判断与上述 26 个字符完全一致，单元测试逐个覆盖首、尾两种位置；python_sim.md 写明这一字符集与 Godot 相同；重跑 loader_diff.py 只剩设计上的两组严格差异 | Codex | 待修复 |
| R6 | `tests/pysim_parity/generate.gd` 的随机场景从不设置 can_be_picked=false，三个物品固定在 (1,1)、(2,1)、(3,1)，camera 固定在 (2,1)，角色面前从不同时出现可摧毁的 camera / 物品与已加载地形。向 pysim 注入「pick 忽略 can_be_picked」或「destroy 先选 terrain」后，默认 pytest 254 项全部通过；独立对拍可检出（60 个会话中 13 个、5 个不一致）。计划要求随机场景覆盖本阶段全部功能，这两条拾取 / 摧毁规则没有覆盖到 | 生成器覆盖不可拾取的物品，以及同一目标格同时有可摧毁的 camera、物品与地形的情况（随机化或定点场景均可）。复跑 `.godot/python-sim-review/p1/mutation_check.py`，10 种注入全部被默认 pytest 检出；汇报列出新增覆盖 | Codex | 待修复 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 4270380）：56 个 headless、34 个 native 共 90 个 Godot 套件 10,817 项检查，pytest 254 项（50.0 秒）全部通过，与汇报一致；日志中没有 SCRIPT ERROR / ERROR，整轮 5 分 45 秒。日志在 `.godot/python-sim-review/p1/full-native.log`。现有测试没有覆盖 R1–R6，所以全量通过。
- 独立对拍、加载差分、各项探针和注入检查的脚本与日志都在 `.godot/python-sim-review/p1/`，不纳入 Git。
- `git diff --check d3596ee..4270380` 通过。

## 非阻塞说明

1. **Godot 读取浮点不精确（既有问题，不属于本任务）。** StrictJson 用 `String.to_float()` 读数值，结果不是正确舍入。22,010 个随机 double 经 StrictJson 写出再读回，2,913 个（13%）差 1 ULP，例如 `911.2037353515625` 读成 911.2037353515624；30 万个三位以内的小数全部正确。影响是：cell_m、real_length_m 这类有效位数很多的值，保存后重开会漂移，再次保存时节点文本改变，编辑器内存导出与磁盘项目导出也会相差最后一位。pysim 按正确舍入读取，命令行和导出都来自同一份磁盘项目，所以对拍不受影响。要修需改 Godot 的解析，按 P6 不在本任务处理，留给 PM 决定是否另立任务。
2. eliminated 错误留到 AC2.2 对拍；busy 是连接层错误，按计划不模拟。
3. 默认生成器的随机场景结构固定（角色、物品、camera、jump 都在固定位置），覆盖面来自随机参数和动作。R6 只要求补上本阶段两条未覆盖的规则；阶段 1 的独立对拍已用结构随机的场景补核，没有发现差异。阶段 2 的行为树寻路与交互规则高度依赖几何，生成器应随机化位置与数量。
4. pytest 在 verify.sh 中受单套件 120 秒限制，当前约 50 秒。阶段 2 默认不少于 120 个随机会话，按现在的速度会接近或超过限制，需要并行运行对拍或给 pysim 单独的时限。

## 交接

- 执行者：Codex。只修复 R1–R6，按问题 ID 写返工汇报，以 `[Codex][rework]` 提交。
- 验证：运行 `./tools/verify.sh --native` 与 `git diff --check`；在全新 clone 中运行 pytest（R2）；给出 R3 修复前后的耗时；本单的 nul_probe.py、loader_diff.py、edge_probe.gd 与 mutation_check.py 可以直接复跑。
- 复审：Claude Code 聚焦 R1–R6 及受影响范围，复跑本单的探针、独立对拍、加载差分与注入检查。复审通过后阶段 1 结束，再由用户下达阶段 2 执行指令。
