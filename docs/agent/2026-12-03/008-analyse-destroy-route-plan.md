# analyse-destroy-route：分析按场景判断能否破坏，路线显示改为连续线

- 任务 ID：analyse-destroy-route
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（单阶段；两项决定都按建议）
- 依据：
  1. 用户反馈：

     > 我在分析内核发现一些问题，当前的模拟路径时，能否destory是不是根据pd规则中是否添加了increase on destruction进行计算的？然后destory耗时tick似乎均是1tick?这是有问题的吧，实际上应该是要根据场景构建中对应terrain中是否勾选了destory以及对应的quotacost来判断的吧？  然后还有一个希望改进之处：以及推演出来的路线显示采用的是按目前时间链tick未走过的地方灰色+走过的地方蓝色，其中未走过的路线预览有点丑了，主要问题是由拐点边角显示没有优化导致的问题，目前看着像两段路线强行合起来，可能是因为路线较粗导致的。

  2. 用户确认：在提问中选择「Scene decides (Recommended)」和「Same width, rounded (Recommended)」，即下文的 D1、D2。
- Git 基线：aba4109
- 下一接手者：Codex

## 现状（检查结果）

### 能否破坏

- **当前条件：** editor/core/analysis/graph.gd:115–127 只在同时满足下面三点时，才把一个挡路格记为可破开（breach）：
  1. 入侵者的 Action 中有 destroy；
  2. 需要破坏的对象都勾选了 canBeDestoryed：既包括挡路对象，也包括按内核顺序（camera → object → terrain）排在它前面的对象；
  3. 每个挡路对象都匹配到一条「Increase on destruction」PD 规则：graph.gd:124 中的 `allowed = allowed and destroy_rules.has(target.source)`。
- **第 3 点的来历：** 这是 [analyse 计划](../2026-11-23/004-analyse-plan.md) 中用户确认过的 D2，理由是「否则没挂规则的墙可以零代价穿过，最隐蔽路径会直接穿墙」。
- **结果：** 仿真内核允许同一个角色破坏这些对象，但分析会漏掉这类路线。我的探针（3×1 地图，墙的 QuotaCost 为 5 且可破坏）：
  - 入侵者 Quota 1、挂破坏规则：tick 5 破坏完成，tick 6、7 移动；
  - 入侵者 Quota 1、不挂规则：报「Start cannot reach goal」。
- **测试中的同一条件：** 独立 oracle `tests/helpers/analysis_oracle.gd:160` 写着同样的条件（`not item.can or item.rule < 0`）。
- **文档中的说法：** usage.zh.md:369、usage.en.md:371。
- **默认值：**
  - wall_preset 和 entrance_preset 载入后 can_be_destroyed 为 true，QuotaCost 为 5；ground 和 floor 为 false。
  - 角色默认的 Action 不含 destroy；测试夹具的 SimulationFixture.ACTIONS 含 destroy。

### 破坏耗时

- **与内核一致：** 分析按 `destroy_quota_cost × 60 / Quota` 个时间单位计算（graph.gd:112，每 tick 60 个单位），与 scene_format.md「行动约定」中内核的规则相同（destroy 的耗时 c 取目标的 destroy_quota_cost，完成于 t + c/q）。
- **已有测试：** verify_analysis.gd:153–155 用真实内核核对了精确时间。
- **为什么会看到 1 tick：** 探针中 Quota 5、QuotaCost 5 时为 1 tick，Quota 1 时为 5 tick，耗时随两者变化，不是固定 1 tick。时间链显示的是每个动作的完成时刻，所以「Destroy」之后到下一项的间隔是走进该格的移动，不是破坏本身。
- **处理：** 不改计算，只在使用说明中写清楚。

### 路线显示

- **当前画法：** editor/ui/canvas/map_scene.gd:401–414 的 `_draw_analysis`：
  - 没有断点时，每一步格到格单独画一段（4 px）；
  - 有断点时，每个移动动作单独画一段：已走部分 3 px（50e3d2），未走部分 6 px（53727d）。
- **问题：** 粗线分段画时，每个拐角外侧都会缺一块；未走部分又是已走部分的两倍粗，看起来像两段线拼在一起。截图在 `.godot/probe/analyse/route_crop.png`（本地文件，不提交）。
- **不在本任务内：** 2D 模式下的巡逻路线（map_scene.gd:268–269，2 px）。

## 需求与决策

| ID | 问题 | 决定 | 理由 |
| --- | --- | --- | --- |
| D1 | 分析中哪些对象可以被破坏 | 由场景决定：入侵者的 Action 中有 destroy，且需要破坏的对象都勾选了 canBeDestoryed，就可以破开。耗时为 QuotaCost ÷ Quota。「Increase on destruction」规则只增加探测风险，没挂规则时这次破坏的 PD 为 0。取代 analyse 计划的 D2 | 分析应覆盖仿真实际允许的行动，风险由 PD 规则表达 |
| D2 | 推演路线的样式 | 已走部分蓝色（50e3d2），未走部分灰色（53727d），宽度相同（约 4 px，屏幕像素，不随缩放变化），各自画成一条连续的线，拐角和两端为圆角；没有断点时整条路线同样处理 | 消除拐角缺口和粗细突变 |

**D1 的已知影响（用户已知悉）：**

- 墙和门默认可以破坏。入侵者带 destroy 时，任何默认的墙都可以被破开。没挂破坏规则时，破坏不增加探测风险，所以最隐蔽和折中路线可能直接破墙。想让破坏有风险，就给它挂破坏规则（PD 大于 0）。
- 挡路的摄像头只要勾选了 canBeDestoryed，也可以直接破坏。过去它只能作为可破墙格上需要先摧毁的对象。动态分析的内核复核本来就按实际破坏重放。
- 可破开的格子变多，搜索空间增大，必须实测速度（AC-D4）。

## 范围与行为

### 能否破坏（D1）

- **生产代码：**
  - graph.gd 去掉对破坏规则的要求，其余不变：需要 destroy 动作，按内核顺序破坏全部需要破坏的对象，转向规则和耗时都不变。破坏事件仍来自匹配到的破坏规则，动态规则（视野、摄像头）照旧不产生破坏事件。
  - 静态 / 动态搜索、走廊、修正和自定义路线都读取 graph.breach。我检查过，只有 graph.gd:124 用规则判断能否破坏；执行时再确认没有别处重复这个条件。
  - 规则匹配不变：优先级为 node > kind > all，被忽略规则的列表不变。
- **独立 oracle：** 按新规则独立修改 tests/helpers/analysis_oracle.gd:160，不复制生产代码。
- **按旧规则写的测试：** 更新时保留原来要验证的目的，逐条在汇报中列出：
  - **verify_analysis.gd:162（没有规则 → 拒绝）：** 改为可以到达，这次破坏的 PD 为 0，精确时间与内核一致。
  - **verify_analysis.gd:163–171 的「camera」情况（挡路且可破坏的摄像头）：** 改为可以到达。另加一项：摄像头不可破坏时拒绝。
  - **verify_analysis.gd:173–176 的地形占位检查：** 夹具的入侵者带 destroy，墙和门会变成可破开。改为用不带 destroy 的入侵者或不可破坏的地形，保留「哪些种类挡路」的检查目的。
  - **verify_analysis.gd:194 不连通的自定义路线：** 同上，保留「不连通」的目的。
  - **其他套件：** analysis_dynamic、analysis_settings、analysis_ui、analysis_timeline_ui、analysis_polish 和 analysis_thread 等如有期望变化，逐条说明原因。不得为了通过而放宽断言。
- **新增检查：**
  1. 没挂规则的可破坏挡路格：路线穿过它，这次破坏的 PD 为 0，时间为 QuotaCost ÷ Quota，内核重放一致；
  2. 挂了规则时，PD 按规则计算；
  3. 对象不可破坏，或入侵者没有 destroy：不能破开；
  4. 动态分析：只能靠无规则破坏到达的场景能通过内核复核。

### 路线显示（D2）

- **画法：**
  - map_scene.gd `_draw_analysis` 按连续的格子组成点列：没有断点时用 path.cells；有断点时以当前断点位置为界，分为已走和未走两部分。
  - 每部分画成一条抗锯齿的连续线：宽度相同（约 4 px），拐角和两端为圆角，颜色不变。
  - 跳跃仍是线中的一段直线。先画未走部分，再把已走部分画在上面。
- **其他元素：** 起终点、破坏叉、PD 圈、CDP、等待标记和断点圈仍画在路线上方，点击和选择行为不变。
- **范围外：** 巡逻路线和自定义路线的路点标记不在本任务内。

### Python 仿真

不涉及。分析只在编辑器中运行，pysim 没有分析模块；仿真语义、导出、协议和 schema 都不变。

### 文档

两份使用说明（中英）更新以下内容：

- 「破坏」一条：改为由场景决定，规则只计风险，并说明耗时为 QuotaCost ÷ Quota、时间链显示动作的完成时刻；删除「挂了破坏规则才能破开」「动态规则不允许破坏」等旧说法。
- 路线显示的颜色与样式说明。

## 验收标准

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC-D1 | 入侵者有 destroy、且需要破坏的对象都可破坏时，挡路格可以破开，与是否挂破坏规则无关；缺 destroy，或任一需要破坏的对象不可破坏时，不能破开；破坏顺序与转向和内核一致 | verify_analysis 定点测试、独立 oracle 随机对照、内核重放 |
| AC-D2 | 破坏耗时为 QuotaCost ÷ Quota，精确到 1/60 tick，与内核一致；没挂规则的破坏 PD 为 0，挂了规则时按规则计 PD；PI / CDP 的含义不变 | 定点测试与 kernel_replay |
| AC-D3 | 静态分析、动态分析和自定义路线都使用新规则；动态分析在只能靠无规则破坏到达的场景中通过内核复核 | analysis、analysis_dynamic 测试 |
| AC-D4 | 给出改动前后的耗时对比（low / medium / high）：用 measure_analysis_dynamic 的场景和一张大地图静态场景，入侵者带 destroy，墙按默认可破、不挂破坏规则。明显变慢（超过 1.5 倍）或触发已有的规模上限 / 降级提示时，在汇报中列出，交 PM 决定，不自行增加限制 | 实测记录放 `.godot/`，汇报给出数字 |
| AC-D5 | 按旧规则写的测试都按新语义更新，并逐条说明；不放宽断言 | 审查 |
| AC-R1 | 有断点时，已走和未走部分各为一条连续的线，宽度相同（约 4 px，缩放时不变），拐角和两端为圆角，拐角外侧没有缺口；没有断点时整条路线同样处理；跳跃仍为直线段 | 原生 UI 测试（在拐角外侧采样像素）、截图 |
| AC-R2 | 起终点、破坏叉、PD 圈、CDP、等待标记和断点圈仍在路线上方，点击与选择行为不变 | 原生 UI 测试、截图 |
| AC-G1 | `./tools/verify.sh --native` 全部通过，`git diff --check` 通过 | 实际运行 |
| AC-G2 | 两份使用说明按「文档」一节更新 | 审查 |

## 交接

- 由用户把本计划交给 Codex 执行。Codex 写执行汇报，用 `[Codex][execute] analyse-destroy-route: …` 提交，交 Claude Code 验收。
- 测试和测量使用临时项目与临时设置，不写真实设置；测量产物放 `.godot/`。
- 不推送。
