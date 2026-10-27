# logic-rules：规则化的事件与信号（当 / 如果 / 执行）

- 任务 ID：logic-rules
- 日期：2026-10-27（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：待用户确认
- 依据：用户 2026-10-27 对话中的评估与答复，逐条记录在「需求与决策」；本计划取代 [event-layer 计划](../2026-10-15/008-event-layer-plan.md) 的 D3 / D6（对象 → eventTrigger → Event → Signal 的链路）与 [object-signals 计划](../2026-10-15/011-object-signals-plan.md) 的 D3、D5、D7、D8（timer 与 signalEvent 的列表），保留其 D4（noticeCli 存在即启用终端输出）与 P6（信号格式由通道类型登记）；AGENTS.md「Python 仿真同步」
- Git 基线：2b293fb197614ac617929fe51c5d32970278a263
- 下一接手者：用户确认后由 Codex 执行

## 需求与决策

现状的问题：做一件简单的事要拆成多个节点、在场景树里反复跳转。例如「camera 发现敌人 → 开门并在终端提示」，要建 passEvent、noticeCli、signalEvent、eventTrigger 四个节点，再分别回到门和 camera 上填引用；建完后没有一个地方能看到整条逻辑。具体原因：

- 引用方向不一致：门反过来指向 passEvent。
- 触发时机写死在各实体的槽上：area 和角色没有槽，每加一种时机都要给实体加属性。
- 效果只有开门和终端文字两种，没有条件，也不能关门。
- 引用控件不能就地新建、不能跳转，也看不到反向引用。

目标：改成「规则」。一条规则在一个节点里写清「当……如果……就执行……」，读起来像一句话。时机、条件和动作都是登记的类型，以后扩展只需新增模块；作者可以自由组合，并能用自定义信号把自己定义的数据发给外部程序。

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 改为规则：一条规则 = 当（一个或多个触发时机，任一发生即可）+ 如果（可选条件）+ 执行（有序动作列表）。eventTrigger、passEvent、signalEvent、timer 合并进规则；实体上的事件槽（拾取、摧毁、敌人进入 / 离开、地形的 pass_event）移除 |
| D2 | 三种扩展性都要：编辑器里任意组合；以后新增时机 / 条件 / 动作类型只需写一个登记模块；作者能自定义发给外部程序的信号，不需要改代码 |
| D3 | 先做少量常用条件：触发者阵营、触发者是否携带某物品、只触发一次 / 次数上限 |
| D4 | 首批新增类型全部做：角色进入 / 离开 area（area 第一次有运行语义）、关门、角色出局、自定义信号 |
| D5 | 保留 signal 分类下的通道节点（noticeCli，以后的阵营情报箱等）；发送信号的动作选择发到哪个通道，格式按通道类型登记 |

### 默认处理（确认计划时可改）

| ID | 处理 |
| --- | --- |
| P1 | 命名：固定分类 trigger 改名为 `rule`（树中标题「Rule」），`rule` 成为保留 id，`trigger` 不再保留；固定分类 event 删除。规则的类型 id 也为 `rule`，标签「规则」，只能建在 rule 分类下。为避免第一条规则的 id 变成 `rule_2`，通用编号规则改为：类型名本身是保留 id 时从 `_1` 开始，规则 id 依次为 rule_1、rule_2……（现有类型都不受影响）。signal 分类下保留 noticeCli（终端文字，每场景最多 1 个），新增 `signalCli`（标签「自定义信号」，数量不限） |
| P2 | 条件在 D3 之外再加一种「触发者是指定角色」，用于「某个角色进入区域」这类常见写法。条件之间是「并且」；需要「或者」时写多条规则。没有触发者的时机（每隔 N tick）下，涉及触发者的条件一律不成立 |
| P3 | 「只触发一次 / 次数上限」做成规则自身的属性「最多执行次数」：0 表示不限，1 即只触发一次。每回合（start / reset）重新计数 |
| P4 | 区域进出对所有在场角色生效，不按阵营或 Layer 过滤，需要时用条件筛选；area 的 collision_mask 仍没有运行语义。开局就在区域内的角色在初始化时记一次进入；出局视为离开该区域 |
| P5 | 关门 = 把规则打开过的地形恢复占位。只有处于「被规则打开」状态的地形才会被关上；它剩余的格子上若有与它共享 Layer 位的在场占位者（角色或 camera），这次关闭失败，地形保持打开，世界事件记录失败及挡住它的占位者（按文档顺序取第一个）。对没有打开的地形执行关门不产生变化，也不记事件。开门与现在一样：只作用于正在占位的已加载地形，已经不占位时不产生变化、不记事件 |
| P6 | 「当前打开」取代「曾被打开」：观测与世界状态中 terrain.open 列出当前处于打开状态的地形格子。没有关门时与现在完全相同；有关门时列表会缩小。因此行为树的地图知识、pysim.rl 的通道和观测格式都不需要新增字段 |
| P7 | 「角色出局」时机在出局事件之后、掉落物品之前执行，所以「触发者携带」条件仍能看到出局者身上的物品；随后照常记录掉落和检测离开 |
| P8 | 本版本的动作都不会引发新的触发时机，因此没有规则之间的连锁。以后增加会引发时机的动作类型时，再在该任务中规定连锁顺序与上限 |
| P9 | 删除仍被规则行引用的节点时拒绝，沿用现有删除保护，提示「不能删除「X」：规则「Y」仍引用它。」，诊断定位到规则中的具体参数（如 properties.actions[1].terrain） |
| P10 | 这是不兼容变更：sim-node 8、sim-project 8、sim-scene 7、sim-protocol 4；旧版本文件明确拒绝，旧项目重建，不写迁移；F5 开发预览改用 `user://workspace_preview_v8` |
| P11 | 分两个阶段，逐阶段验收：① 格式、运行语义、协议与 pysim 同步，Inspector 先显示只读摘要、在 Script 中编辑（与 behavior-tree 阶段 1 的做法相同）；② 编辑体验：规则行编辑器、实体上的「规则」组、新建规则模板、转到和通道快速新建 |
| P12 | 自定义信号的格式为「信号名」（沿用 string 名称规则：单行、1–256 码位）加「字段」（沿用 key_values 规则：0–100 行文本键值，值只有文本）。通道格式字段因此从只支持 string 扩展到也支持 key_values |
| P13 | 规则的三个列表各 0–100 行，可以为空；没有触发时机的规则永远不会执行，Inspector 给出提示但不报错，方便边写边存。「最多执行次数」范围 0–2147483647，默认 0 |

## 范围与行为

### 做

- 规则节点 `rule` 与通道 `signalCli`；时机 / 条件 / 动作类型的登记表；新的属性 kind 及其校验、编解码、导出与 schema。
- trigger 分类改名为 rule；删除 event 分类及 eventTrigger、passEvent、signalEvent、timer 四种类型，以及实体上的全部事件槽和 terrain.pass_event。
- Simulation 中的规则执行、区域进出检测、关门、角色出局时机与自定义信号；世界事件与协议 v4。
- pysim 同步：加载校验、内核、世界事件，对拍覆盖新语义。
- 编辑器：阶段 1 的树菜单、只读摘要、运行页签与 Output 日志；阶段 2 的完整规则编辑体验。
- 文档：scene_format、sim_protocol、behavior_tree、interaction_rules、python_sim、README、architecture、development、roadmap、AGENTS.md。

### 不做

- 在画布上点选规则参数，以及在画布上画出规则连线。
- 规则之间的连锁（P8）、动作延迟执行、可复用的「动作组」。
- 更多条件（或、数值比较、计时状态等）与更多通道（阵营情报箱等）。它们都是以后通过登记模块增加的类型。
- 仿真内计算奖励（沿用 python-sim 的 D5）；自定义信号只负责把数据交给外部程序。

### 规则格式

导出与节点文本中的 rule 属性按 name、max_runs、when、conditions、actions 排列。每一行先写 type，再按登记顺序写参数；发送信号的行与现有信号列表的行相同（target 与 payload）。

```json
{
	"name": "警报",
	"max_runs": 0,
	"when": [{"type": "enemy_enter", "detector": "camera"}],
	"conditions": [{"type": "actor_faction", "faction": "red"}],
	"actions": [
		{"type": "open", "terrain": "terrain_2"},
		{"type": "signal", "target": "noticeCli", "payload": {"message": "警报！"}}
	]
}
```

触发时机（when）：

| type | 中文 | 参数 | 发生时点 | 触发者 |
| --- | --- | --- | --- | --- |
| picked_up | 物品被拾取 | object → object | pick 成功结算后 | 拾取者 |
| destroyed | 被摧毁 | target → object / camera / terrain | destroy 成功结算后；地形每被摧毁一格发生一次 | 摧毁者 |
| enemy_enter | 敌人进入检测 | detector → camera / detection | 检测更新中，敌方角色由范围外进入范围内 | 该敌方角色 |
| enemy_exit | 敌人离开检测 | detector → camera / detection | 由范围内离开（含出局）；camera 被摧毁不算离开，与现在相同 | 该敌方角色 |
| area_enter | 角色进入区域 | area → area | 检测更新中，任一角色进入区域格子（P4） | 该角色 |
| area_exit | 角色离开区域 | area → area | 离开区域格子，出局视为离开 | 该角色 |
| eliminated | 角色出局 | character → character，可为空表示任意角色 | 出局事件之后、掉落之前（P7） | 出局角色 |
| every | 每隔 N tick | ticks，1–2147483647 | 第 N、2N… 个整数 tick；在切帧与检测之后、动作结算之前，与现在 timer 的时点相同 | 无 |

条件（conditions，全部成立才执行）：

| type | 中文 | 参数 |
| --- | --- | --- |
| actor_faction | 触发者阵营为 | faction：red / blue |
| actor_is | 触发者是 | character → character |
| actor_carries | 触发者携带 | object → object |

动作（actions，按顺序执行）：

| type | 中文 | 参数 | 效果 |
| --- | --- | --- | --- |
| open | 打开地形 | terrain → terrain（已加载） | 见 P5 |
| close | 关闭地形 | terrain → terrain（已加载） | 见 P5 |
| signal | 发送信号 | target → noticeCli / signalCli；payload 恰含目标通道登记的字段 | noticeCli 记 notice，signalCli 记 signal |

除「角色出局」的 character 外，参数中的引用都必须非空，目标存在且类型符合。通道格式：

| 通道 | 格式字段 | 数量 |
| --- | --- | --- |
| noticeCli | message：string（文字） | 每场景最多 1 个（不变） |
| signalCli | name：string（信号名）；fields：key_values（字段） | 不限 |

### 执行语义

- 发生一次触发时机时，按规则的文档顺序检查所有规则。一条规则对同一次发生最多执行一次，即使它有多行时机同时匹配。
- 执行一条规则前依次检查：未达到最多执行次数，所有条件成立。通过后计数加一，记录 rule 世界事件，再按顺序执行动作。
- 日志顺序就是执行顺序。例如：pick 动作 → rule → open / notice；enter → rule → 动作；eliminated → rule → 动作 → drop → 检测离开。
- 区域与 camera / detection 共用同一次检测更新：检测源（camera、detection、area）按文档顺序，角色按 action_priority 升序。camera / detection 只检测敌方角色，area 检测所有角色。
- every 在同一整数 tick 内按规则文档顺序执行；一条规则有多个 every 行同时到期时只执行一次。
- reset 后执行次数、打开状态、检测与区域状态全部重建。

### 世界事件（协议 v4）

删除 event_trigger、event、timer 三种；角色观测不变（只含自己的 action、enter、exit）。

| kind | 字段 |
| --- | --- |
| action、enter、exit、eliminated、drop | 不变 |
| area_enter、area_exit | actor、source（area） |
| rule | actor、source（规则）、cause（匹配的时机 type） |
| open | actor、source（地形）、rule |
| close | actor、source（地形）、rule、success；失败时附 by（挡住的占位者） |
| notice | actor、source（noticeCli）、rule、message |
| signal | actor、source（signalCli）、rule、name、fields（按行顺序的 key / value 数组） |

没有触发者时 actor 为空字符串。world.state 与 global.terrain 的 open 改为「当前打开」（P6）。

### 编辑器

阶段 1：

- 树菜单：rule 分类只能新建规则；signal 可新建 noticeCli（已有时置灰）与自定义信号。
- 规则 Inspector：名称与「最多执行次数」可编辑；当 / 如果 / 执行三项显示只读的一句话摘要（如「当「camera」发现敌人」），并提示在 Script 中编辑。Script 中修改规则，错误定位到具体行与参数。
- 运行页签与 Output 用中文记录：规则执行、开门 / 关门（含关门失败及占位者）、终端文字、自定义信号（信号名与字段）、区域进出。关门后画布恢复门的显示。

阶段 2：

- 规则编辑器：三段各有「+ 添加」菜单，按类别列出登记类型的中文名。每行按参数声明生成控件：引用下拉只列允许的类型并带「转到」；阵营下拉；tick 输入；发送信号的行选择通道后显示该通道的格式字段。每行可上移、下移、删除，收起时显示一句话摘要。每次修改一个撤销步骤，连续数字输入合并为一步；展开状态不写入文件。
- 实体上的「规则」组：被规则引用的节点（物品、camera、detection、区域、角色、地形、通道）在 Inspector 末尾列出引用它的规则及其角色，例如「警报 · 打开此地形」。点击可选中该规则，编辑与撤销后实时更新。
- 新建规则模板：在可作为时机来源或动作目标的节点上提供「新建规则」菜单。
  - 物品：被拾取时、被摧毁时。
  - camera：敌人进入时、敌人离开时、被摧毁时。
  - detection：敌人进入时、敌人离开时。
  - 区域：角色进入时、角色离开时。
  - 角色：出局时。
  - 已加载地形：被摧毁时、打开此地形、关闭此地形。
  - 通道：发送到此通道。

  选择后在一个撤销步骤内于 rule 分类下创建预填的规则并选中它，名称形如「钥匙·被拾取时」，重名时加序号。
- 转到与快速新建：所有引用控件（规则参数、角色的行为树等）提供「转到」。发送信号的通道下拉提供「新建 noticeCli」「新建自定义信号」，已有 noticeCli 时置灰并说明原因。

### 用户流程（全部阶段完成后）

1. **拾取钥匙开门：** 选中钥匙 →「规则」组 → 新建规则「被拾取时」→ 在规则的「执行」中添加「打开地形」，选门。
2. **监控报警：** 选中 camera → 新建规则「敌人进入时」→ 添加「发送信号」，在通道下拉中直接新建 noticeCli，填写文字。
3. **只对红方、只一次：** 在「如果」中添加「触发者阵营为 红方」，把「最多执行次数」设为 1。
4. **定时：** 在 rule 分类右键新建规则，「当」添加「每隔 N tick」。
5. **自定义信号：** 在 signal 新建「自定义信号」通道；规则中「发送信号」选它，填写信号名 objective 与字段 team=red，外部程序在 world.events 中收到 signal 事件。
6. **查看与清理：** 选中门，「规则」组列出所有开关它的规则，点击即可跳转。删除仍被引用的门时被拒绝，提示是哪条规则在引用它。

## 实现与阶段

### 模块要点

- **登记表：** 仿照 InteractionRules，用可信模块登记时机 / 条件 / 动作类型。每个模块声明 id、类别、中文标签、参数（PropertySpec）和运行钩子，不加载用户脚本。NodeTypes、PropertySpec、SceneRules、SceneExport.schema 都从登记表取类型与参数，不复制类型名单。
- **新 kind：** 规则的三个列表使用一种新 kind（例如 `logic_rows`，PropertySpec 带类别）。解码 / 编码 / 检查按行的 type 查登记表，校验参数；引用与通道格式属于场景约束，由 SceneRules 检查。删除保护与引用路径支持规则行内的参数。
- **schema：** 增加 logic 段，按类别列出每种类型的 type、标签和参数描述，供外部读取方与 pysim 校验。
- **Simulation：**
  - 用规则分派取代 `_execute_trigger` / `_execute_event` / `_run_timers`；区域并入检测更新。
  - 出局时机接在 eliminate 中（P7），关门检查占位冲突（P5）。
  - 「当前打开」状态同时供观测、世界状态和画布显示使用。
- **编辑器：** 树菜单、Inspector 的只读摘要（阶段 1）与规则编辑器、实体「规则」组、模板、转到、通道快速新建（阶段 2）；运行日志的中文消息。
- **测试与夹具：** 现有使用 eventTrigger / timer / 事件槽的夹具和套件改写为规则（JsonControlFixture、SimulationFixture 与约 20 个套件）。新增规则相关的模型、编解码、导出、仿真与 UI 套件，同步 verify.sh。

### Python 仿真同步

阶段 1 改变了导出格式与 schema、仿真语义和世界事件，按 AGENTS.md 必须在同一阶段同步 pysim：

- 加载校验按 schema 的 logic 段检查规则行；不认识的类型仍报「pysim 需要更新」。
- 内核实现全部时机、条件、动作与执行顺序。
- 世界事件与 Godot 命令行逐字节一致。

默认对拍（不少于 120 个随机会话加定点场景）必须实际覆盖：

- 每种时机、条件、动作；
- 同一规则的多行时机，以及最多执行次数；
- 关门的成功、冲突失败、无变化三种结果；
- capture 与 fps 下的出局规则（含「触发者携带」）；
- 区域的开局进入与出局离开；
- 同一次发生触发多条规则时的顺序；
- every 的多个间隔；
- 含中文、emoji 与控制字符的自定义信号字段。

另需定点场景守住上述每条顺序规则；验收时 Claude Code 会用错误注入检查默认对拍能否发现违反。

行为树与 pysim.rl 的输入格式不变（P6），只需随新语义保持对拍一致；附带的 rl 示例场景按新格式重新生成，torch 测试按文档命令通过。

阶段 2 只改编辑器，不涉及 Python 仿真。

### 阶段 1：格式、运行语义、协议与 pysim

- 版本与固定结构（P10）；类型增删；新 kind、登记表、校验、编解码、导出与 schema。
- Simulation 的全部语义与世界事件 v4；编辑器运行日志与关门后的画布显示。
- Inspector 只读摘要与 Script 编辑；树菜单。
- pysim 同步与对拍扩展；文档全部更新为新模型。

### 阶段 2：编辑体验

- 规则编辑器、实体「规则」组、新建规则模板、转到、通道快速新建。
- native UI 套件用真实操作覆盖上述流程；README 的用户流程与开发文档。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | sim-node 8、sim-project 8、sim-scene 7、sim-protocol 4；旧版本文件明确拒绝且不打开；F5 预览使用 `user://workspace_preview_v8`；schema 的 node_version=8、export_version=7 并含 logic 段；固定节点不再有 event，trigger 改名为 rule（保留 id 随之改变），第一条规则的 id 为 rule_1 | 存储 / 编解码 / 项目管理 / 导出用例 |
| AC1.2 | eventTrigger、passEvent、signalEvent、timer 及全部 `*_event_trigger`、pass_event 从登记、菜单、schema、导出与文档中消失；rule（trigger 下）与 signalCli（signal 下）的属性、默认值、sim 符合计划；noticeCli 不变 | 模型 / 编解码 / 导出用例；文档审查 |
| AC1.3 | 规则行校验：type 必须是该类别登记的类型，字段恰为 type 加登记参数；参数按 PropertySpec 校验（引用存在且类型符合、必填引用非空、出局的角色可空、ticks 范围、阵营选项、payload 恰符合通道格式，含 key_values 字段）；三个列表各 0–100 行，最多执行次数 0–2147483647。错误给出完整路径（如 properties.actions[1].terrain）与行号；未知类型 / 字段拒绝；Script 往返与第二次保存字节稳定；失败不改模型与历史 | 模型 / 编解码 / 事务用例 |
| AC1.4 | 删除被规则行引用的节点被拒绝，状态栏、画布提示与 Output 显示「不能删除「X」：规则「Y」仍引用它。」，诊断定位到行参数 | 模型 / 状态用例 |
| AC1.5 | 运行语义符合「执行语义」与 P2–P8：八种时机在规定时点发生且触发者正确；多条规则按文档顺序，同一次发生最多执行一次；条件全部成立、无触发者时不成立；最多执行次数；开门 / 关门（成功、冲突失败、无变化）；出局规则在掉落之前；区域开局进入与出局离开；every 多间隔；reset 重建；动作不连锁 | simulation 等套件逐项断言 |
| AC1.6 | 世界事件种类与字段顺序符合协议 v4 表格；角色观测不变；open 表示当前打开；sim_protocol.md 示例与行为树文档同步 | 协议用例；文档审查 |
| AC1.7 | 树菜单符合计划；规则 Inspector 显示只读摘要与 Script 编辑提示，最多执行次数可编辑；运行页签与 Output 用中文记录规则执行、开 / 关门（含失败原因）、终端文字、自定义信号与区域进出；关门后画布恢复门的显示 | UI 套件；native 检查 |
| AC1.8 | pysim 同步：按 schema 的 logic 段校验，内核实现全部类型与顺序，世界事件与 Godot 逐字节一致；默认对拍覆盖「Python 仿真同步」列出的每项，定点场景守住各条顺序规则；rl 示例场景重新生成，torch 测试按文档命令通过 | 对拍日志；pytest；torch 测试 |
| AC1.9 | scene_format（Event / Trigger / Signal 一节改写为规则与通道）、sim_protocol、behavior_tree、interaction_rules、python_sim、README、architecture、development、roadmap 更新；AGENTS.md 写明新增时机 / 条件 / 动作类型的步骤（登记模块、内核钩子、pysim、对拍与文档）；链接有效 | 文档审查 |
| AC1.10 | `./tools/verify.sh --native` 全部通过，新增 / 删除的套件同步 verify.sh；汇报附检查数与对拍规模；`git diff --check` 通过 | 日志 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | 规则编辑器：三段的「+ 添加」菜单按类别列出登记类型；每行按参数声明生成控件；上移 / 下移 / 删除；收起时显示一句话摘要；每次修改一个撤销步骤，连续数字输入合并；非法输入恢复原值且不改模型与历史；展开状态不写入文件 | UI 套件；native 真实操作 |
| AC2.2 | 被规则引用的节点在 Inspector 末尾列出引用它的规则及其角色，点击选中该规则；编辑、撤销、重做后实时更新 | UI 套件 |
| AC2.3 | 新建规则模板覆盖计划列出的各类节点；一个撤销步骤内于 rule 分类下创建预填规则并选中，名称不重复 | UI 套件；native 真实操作 |
| AC2.4 | 规则参数与其他引用控件提供「转到」；发送信号的通道下拉提供新建 noticeCli / 自定义信号，已有 noticeCli 时置灰并说明原因 | UI 套件 |
| AC2.5 | native 套件用真实点击与键入覆盖「用户流程」1–6，960×600 与 1440×900 不溢出；README 与开发文档更新 | native 日志；文档审查 |
| AC2.6 | 本阶段不涉及 Python 仿真（无格式、语义或观测变化）；`./tools/verify.sh --native` 全部通过 | 日志 |

## 交接

- 交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 1 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收，上一阶段通过后由用户下达下一阶段指令。格式契约、语义或范围需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native` 与 `git diff --check`；执行汇报逐项对应 AC。
- 风险：
  - 改动面大：约 20 个测试套件与多个夹具要改写，旧的事件链测试应删除而不是保留兼容。
  - 关门引入「打开 → 关闭」的状态往返，要确保占位、视线、检测、画布显示与观测中的 open 列表同时更新。
  - 执行顺序是对外契约（协议与 pysim 逐字节一致），多规则、多检测源与出局 / 掉落的顺序必须由定点场景守住。
  - 通道格式扩展到 key_values，要同步校验、编码、导出与 pysim。
  - 协议 v4 会让依赖旧世界事件的外部程序失效；仓库内的示例客户端与文档需一并更新。
