# signal-gateway：对外信号 signalFormatOut 与监控中间件

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-29 确认 D1–D5 与默认处理 P1–P14，按 P13 分两阶段逐阶段验收）
- 依据：
  - 用户 2026-10-29 对话中的需求与答复（1.A、2.B、3.A、4.A，以及「信号来源可选 Godot 或 Python」），逐条记录在「需求与决策」。
  - 本计划取代以下记录中关于 noticeCli、signalCli 的部分：[logic-rules 计划](../2026-10-27/001-logic-rules-plan.md) 的 D5、P1、P12；[object-signals 计划](../2026-10-15/011-object-signals-plan.md) 的 D4（noticeCli 存在即启用终端输出）。
  - AGENTS.md「Python 仿真同步」「新增逻辑规则类型」。
- Git 基线：604ccfbe09470c877d2cefa61ea6963f5f093964
- 下一接手者：用户向 Codex 下达阶段 1 执行指令

## 需求与决策

现状有两个问题。

**通道重复，名字也不对。**
- signal 分类有 noticeCli 与 signalCli 两种通道，去向完全相同：规则发到任意一种，都进入协议的 world.events，同时写入编辑器的 Output 与运行页签，都不进入角色观测。
- 区别只在内容和数量：noticeCli 是一段文字、最多 1 个；signalCli 是信号名加字段、数量不限。
- noticeCli「存在即启用终端输出」来自早期的测试设计，现在没有任何终端打印。名字里的「Cli」已经不反映实际去向。

**外部收发看不到，后端也不能换。**
- 外部程序直接连 Godot（编辑器宿主或命令行运行器）的 127.0.0.1:5577。一个连接控制全部 formatInput 角色，第二个连接收到 busy 后被关闭，所以无法旁听，收发内容也没有地方集中查看。
- pysim 只提供进程内接口。外部程序想从 Godot 换到 pysim，就得改代码。

目标：

1. signal 分类只留一种对外通道 signalFormatOut，与角色的 formatInput 一出一进。通道声明固定字段，外部程序拿到结构稳定的信号。
2. 增加一个不属于 Godot 的中间件：外部程序只连中间件，中间件把会话交给所选后端（Godot 或 pysim），记录双向全部内容，并在本地网页上实时展示。

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | signal 分类只保留 signalFormatOut：删除 noticeCli，signalCli 改为 signalFormatOut，不再另加功能重复的类型 |
| D2 | signalFormatOut 在通道上声明固定字段，规则发送时只填值；同一通道的信号结构固定 |
| D3 | 中间件透明转发：外部程序只连中间件，Godot 来源下逐字节转发给 Godot 并记录；Godot 不为中间件或面板做改动 |
| D4 | 监控面板是本地网页，放在 pysim 中，只用 Python 标准库。内容包括：双向消息时间线（方向、类型、摘要、完整 JSON）；按方向 / 类型过滤与搜索；角色观测与回复的动作；世界事件表；信号表；错误高亮；记录与回放。面板只读，不发送消息 |
| D5 | 中间件可选择信号来源：Godot（转发到编辑器宿主或命令行运行器）或 Python（中间件用 pysim 直接承载会话）。外部程序只连中间件，不需要知道后端是哪一个 |

### 默认处理（确认计划时可改）

| ID | 处理 |
| --- | --- |
| P1 | **命名：** 类型 id 为 `signalFormatOut`，标签「对外信号」，数量不限。中间件模块为 `pysim.gateway`，文档中称「中间件」；网页称「监控面板」 |
| P2 | **通道字段：** 属性 `fields` 使用 key_values，每行是「字段名 + 默认值」，沿用 key_values 的限制：0–100 行；字段名为 1–64 码位的单行文本，首尾无空白，不重复；值为 0–256 码位的单行文本，可以为空。新建通道默认没有字段 |
| P3 | **发送格式：** payload 恰为 `{"fields": [...]}`，key 序列与目标通道的 fields 完全相同（含顺序），值沿用 key_values 的值规则。动作上不再有「信号名」；signal 事件的 name 改为通道名称 |
| P4 | **字段同步：** 在 Inspector 修改通道字段时，同一事务同步全部引用它的规则动作：新增字段按位置插入并填默认值；删除字段移除对应值；改名保留值；调整顺序时随之调整；只改默认值不影响已有动作。在 Script 中修改通道字段而规则没有同步时整体拒绝，诊断定位到规则 payload 的具体路径 |
| P5 | **切换通道：** 规则中切换发送目标时，同名字段保留已填的值，其他字段取新通道的默认值，顺序跟随新通道；一个撤销步骤 |
| P6 | **日志：** Output 与运行页签显示「规则「X」→「通道」：key=value, …」，没有字段时只显示到通道名。协议仍不含中文 message |
| P7 | **版本：** 这是不兼容变更。sim-node 9、sim-project 9、sim-scene 8、sim-protocol 5；旧版本明确拒绝，旧项目重建，不写迁移；F5 开发预览改用 `user://workspace_preview_v9`；协议删除 notice 事件 |
| P8 | **中间件端口：** 只监听 127.0.0.1。外部程序连接的端口默认 5578，面板默认 8765，Godot 目标默认 5577，都可用参数修改。启动成功后 stdout 打印一行 JSON 就绪信息，含外部端口、面板地址与来源 |
| P9 | **来源切换：** 启动参数给出初始来源，不给时默认 Godot 5577。没有外部连接时可在面板切换，下一个连接生效；有连接时切换控件置灰并说明原因。Python 来源在每个新连接时重新读取导出文件，重新导出后不用重启中间件；读取失败或没有 formatInput 角色时关闭该连接，面板显示稳定代码、路径与原因 |
| P10 | **透明与检查：** 中间件不修改、不注入、不重排消息，也不做第三套协议校验。协议判定由后端完成，Godot 与 pysim 的判定已逐字节一致。面板高亮 error 回复、无法解析的行、busy、后端不可用和意外断开。后端不可用时直接关闭外部连接，不伪造协议消息 |
| P11 | **会话生命周期：** Godot 来源下由 Godot 决定。命令行运行器在会话结束后退出，需要重新启动；编辑器宿主需要再次点「运行」，暂停、每秒 4 tick、编辑器结束等行为照常经中间件转发。Python 来源下中间件常驻，按命令行运行器的语义承载会话，每个连接得到新会话；并发的第二个连接收到与 Godot 相同的 busy |
| P12 | **记录：** 内存保留最近的记录，供之后打开的面板查看。`--record` 把双向每一行的原文、方向、时间、连接、来源以及连接事件持续写成 JSONL。面板可以保存当前记录，也可以打开记录文件离线浏览。面板未打开或处理慢时，转发不等待面板 |
| P13 | **阶段：** 两个阶段，逐阶段验收：① 通道与格式（Godot 与 pysim 同步）；② 中间件与面板 |
| P14 | **顺带处理：** 处理 logic-rules 阶段 2 验收的非阻塞项，给规则参数补中文标签（如「地形」「目标」「物品」「阵营」）。schema 的参数 label 随之改变，与本阶段的 schema 改动一起同步 pysim |

## 范围与行为

### 做

- **阶段 1：**
  - signalFormatOut 类型：字段声明、发送格式、跨节点校验、编辑器同步。
  - 删除 noticeCli、signalCli 与 notice 事件；协议 v5 与版本升级。
  - pysim 与对拍同步；规则参数中文标签；文档。
- **阶段 2：**
  - `pysim.gateway` 中间件：两种来源、Godot 来源的透明转发、Python 来源的 TCP 服务端、记录与回放。
  - 监控面板；测试与文档。

### 不做

- 中间件不启动或管理 Godot 进程。Godot 来源只连接已经在监听的编辑器宿主或命令行运行器。
- 中间件不修改、不注入、不拦截消息，不做协议校验；面板不发送协议消息，也不控制仿真。
- 地图视图（未选 4.B）。
- Godot 来源下同时用 pysim 影子运行并实时比对。
- 远程访问：只监听 127.0.0.1。
- 数值或布尔类型的字段，值仍只有文本；仿真内计算奖励。
- Python 来源读取项目目录：沿用 pysim 现有边界，只读导出文件。

### 通道与发送格式

signalFormatOut 的属性按 name、fields 排列，两项都 sim=true 并导出：

```json
{"name": "目标", "fields": [{"key": "team", "value": "red"}, {"key": "points", "value": "0"}]}
```

发送信号的规则行：

```json
{"type": "signal", "target": "signalFormatOut_1", "payload": {"fields": [{"key": "team", "value": "blue"}, {"key": "points", "value": "10"}]}}
```

payload.fields 的 key 必须与目标通道 fields 的 key 完全相同且顺序一致。不符时拒绝：诊断定位到第一个不一致的位置（如 `properties.actions[1].payload.fields[0].key`），并说明通道名称，以及缺少、多出或顺序不对的字段。

### 协议 v5 的世界事件

删除 notice。signal 的字段依次为：

- actor；
- source（signalFormatOut）；
- rule；
- name（通道名称）；
- fields（按通道声明顺序的 key / value 数组）。

其他事件、角色观测与消息类型不变。

### 用户流程

**阶段 1：**

1. 在 Signal 分类新建「对外信号」，命名为「目标」，在「字段」中添加 team（默认 red）与 points（默认 0）。
2. 在规则的「执行」中添加「发送信号」并选择「目标」。行内显示 team、points 两个值输入框，填写 blue、10。
3. 回到通道，把 points 改名为 score，再加一个字段 note。所有发到「目标」的规则动作同步改名并补上 note 的默认值；一次撤销全部恢复。
4. 运行时，Output 显示「规则「得分」→「目标」：team=blue, score=10, note=」，外部程序在 world.events 中收到 signal 事件。

**阶段 2：**

1. **Godot 来源：** 在编辑器点「运行」（监听 5577），启动中间件。外部程序改连 5578，代码不变；面板实时显示收发。
2. **Python 来源：** 在编辑器按 Mod+E 导出场景，以 Python 来源启动中间件，或在面板切换来源。同一个外部程序连 5578，得到与 Godot 命令行运行器逐字节相同的消息。
3. **事后查看：** 用 `--record` 或面板保存记录，之后在面板中打开记录离线浏览。

```sh
uv run --project pysim python -m pysim.gateway --godot 5577
uv run --project pysim python -m pysim.gateway --scene /absolute/scene.simscene.json
# 可选：--listen 5578 --panel 8765 --record /absolute/session.jsonl
```

## 实现与阶段

### 模块要点

**阶段 1：**

- **NodeTypes：** 删除 noticeCli、signalCli，新增 signalFormatOut（parent 为 signal，属性 name、fields）；类型层的 signal_payload 为 `fields: key_values`。
- **SceneRules：** signal 行的 payload 除符合类型登记的格式外，key 序列还要与目标通道实例的 fields 一致；删除保护照旧。schema 在 signal_payload 的描述中标明 key 序列取自目标通道的 fields，具体写法写入 scene_format「外部读取与校验」。
- **SceneOps：** 通道字段修改与引用规则的同步（P4）、切换目标通道（P5）、快速新建通道，各在一个事务内完成。
- **编辑器：**
  - KeyValuesEditor 增加「字段名固定、只改值」的模式，供发送信号的行使用；通道 Inspector 用现有字段列表编辑声明。
  - 反向引用、「发送到此通道」模板与快速新建沿用 logic-rules 阶段 2 的控件；树菜单与模板自动只剩「对外信号」。
- **Simulation：** send_signal 只处理 signalFormatOut，事件 name 取通道名称；SimulationObservation 去掉 notice 相关的过滤；日志按 P6 显示。
- **规则参数：** 各 LogicType 模块的参数补中文标签（P14）。
- **pysim：**
  - schema 副本；加载校验，含 payload 与通道字段的跨节点检查；内核事件；测试。
  - 对拍生成器与定点场景。
  - `pysim/examples/fps.simscene.json` 等示例按导出版本 8 重新生成。

**阶段 2：**

- **pysim.gateway：** 包含命令行入口；两种来源（Godot 转发、Python 会话）；记录；HTTP 面板（静态页面加事件流接口），静态资源随包提供。
- **Python 来源的 TCP 服务端：** 复现 SimulationServer 的行为：
  - 连接即发 hello；并发的第二个连接收到 busy；
  - 按 LF 分帧；一次读取到的多行先全部 receive_line，再统一 advance；
  - close 后把消息发完再断开。
- **面板页面只负责渲染。** 消息解析、摘要、事件与信号提取、id 到名称的解析都在 Python 中完成，便于 pytest 覆盖。
- **记录格式：** JSONL 的字段与无效 UTF-8 的保存方式由执行者确定，写入 python_sim.md。

### Python 仿真同步

阶段 1 改变导出 / schema、世界事件和协议，必须在同一阶段同步 pysim：

- 加载校验按 schema 检查 signalFormatOut 与 payload，跨节点字段一致性的判定与 Godot 一致。
- 内核产生的 signal 事件与 Godot 命令行逐字节一致。
- 默认对拍（不少于 120 个随机会话，加定点场景）必须实际覆盖：
  - 多个通道；0 个与多个字段；字段顺序；
  - 含中文、emoji 与控制字符的字段名和值；
  - 同一规则向多个通道发送。
- 验收时 Claude Code 会做两项独立检查：
  - 加载差分：覆盖 payload 缺字段、多字段、顺序错、key 不同、目标通道字段已变等情况；
  - 错误注入：检查默认对拍能否发现违反。
- 行为树与 pysim.rl 的输入不变；rl 示例场景按新格式重新生成，torch 测试按文档命令通过。

阶段 2 不改仿真语义、导出或协议。Python 来源新增的 TCP 服务端必须与命令行运行器逐字节一致，由默认 pytest 用真实 Godot 对拍。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | sim-node 9、sim-project 9、sim-scene 8、sim-protocol 5；旧版本明确拒绝且不打开；F5 预览使用 `user://workspace_preview_v9`；schema 的 node_version=9、export_version=8 | 存储 / 编解码 / 项目管理 / 导出用例 |
| AC1.2 | noticeCli、signalCli 与 notice 事件从登记、菜单、模板、schema、导出、协议、pysim 与现行文档中消失；signal 分类只能新建 signalFormatOut，其属性、默认值与 sim 符合 P1–P2 | 模型 / 编解码 / 导出用例；文档审查 |
| AC1.3 | 发送信号的 target 只能是 signalFormatOut；payload 恰为 fields，key 序列与目标通道一致，值符合文本限制。缺少、多出、顺序错或改名未同步时拒绝，诊断定位到具体路径与行号；失败不改模型与历史；Script 往返与第二次保存字节稳定 | 模型 / 编解码 / 事务用例 |
| AC1.4 | 在 Inspector 增删、改名、排序通道字段或修改默认值时，按 P4 在一个事务内同步全部引用规则，一步撤销 / 重做；在 Script 修改通道而规则未同步时整体拒绝，并定位到规则行 | UI 套件；native 真实操作 |
| AC1.5 | 发送信号的行显示所选通道的字段名与值输入，不能增删或改名；切换通道按 P5；快速新建对外信号、「发送到此通道」模板、反向引用、转到与删除保护正常；规则参数显示中文标签；960×600 与 1440×900 不溢出 | UI 套件；native 真实操作 |
| AC1.6 | 运行与协议 v5：world.events 中没有 notice；signal 事件的字段与顺序符合本计划，name 为通道名称，fields 按通道声明顺序；角色观测不变；Output 与运行页签按 P6 显示；sim_protocol 的示例同步 | 仿真 / 协议用例；文档审查 |
| AC1.7 | pysim 同步：加载校验、内核与世界事件和 Godot 逐字节一致；默认对拍覆盖「Python 仿真同步」所列各项；rl 示例场景重新生成，torch 测试按文档命令通过 | 对拍日志；pytest；torch 测试 |
| AC1.8 | 更新 scene_format、sim_protocol、python_sim、README、architecture、development 与 roadmap；同步 AGENTS.md「新增逻辑规则类型」中关于通道字段的说明；链接有效 | 文档审查 |
| AC1.9 | `./tools/verify.sh --native` 全部通过，新增 / 删除的套件同步 verify.sh；汇报附检查数与对拍规模；`git diff --check` 通过 | 日志 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | `uv run --project pysim python -m pysim.gateway` 按 P8 监听并打印就绪信息；参数错误、端口不可用、Python 来源文件无效时向 stderr 说明原因，以非零码退出 | pytest |
| AC2.2 | 来源可由参数指定，也可在面板空闲时切换（P9），有连接时拒绝切换；Python 来源在每个新连接时重新读取导出文件，失败或没有 formatInput 角色时关闭该连接，面板显示代码、路径与原因 | pytest；面板人工检查 |
| AC2.3 | Godot 来源透明转发：每个外部连接对应一个到 Godot 的连接，字节原样立即转发，不注入、不修改、不重排，任一端断开即关闭另一端；Godot 不可达时关闭外部连接，不伪造消息。同一组客户端会话经中间件与直连命令行运行器相比，服务端消息逐字节相同 | pytest（真实 Godot） |
| AC2.4 | Python 来源复现命令行运行器的 TCP 行为：连接即 hello、并发 busy、LF / CRLF、分片、一次收到多行、无效 UTF-8 与 JSON、close 后发完再断开、意外断开；中间件常驻，新连接得到新会话。两种来源各不少于 20 个随机会话加全部定点场景，与直连 Godot 命令行运行器逐字节相同 | pytest（真实 Godot） |
| AC2.5 | 记录与回放：双向每一行按顺序记录原文、方向、时间、连接与来源，以及连接、断开、busy、后端不可用事件；`--record` 持续写 JSONL；面板能保存当前记录、打开记录离线浏览，内容与实时一致；面板未打开或很慢时转发不等待 | pytest |
| AC2.6 | 面板显示：来源与连接状态、协议版本、场景名称、episode / tick；消息时间线（方向、类型、摘要、完整 JSON），可按方向 / 类型过滤、搜索、暂停滚动；角色观测与回复动作；世界事件表；按通道分表的信号，列为通道声明的字段，名称取自 hello.scene；error、无法解析的行、busy、后端不可用与意外断开高亮。面板只读 | 解析与摘要的 pytest；审查者在浏览器人工检查 |
| AC2.7 | 更新 python_sim（中间件一节）、sim_protocol（经中间件连接）、README 与 development；`./tools/verify.sh` 通过；`git diff --check` 通过 | 日志；文档审查 |

## 交接

- **状态：** 用户已确认全部决策与默认处理，范围为阶段 1–2。
- **执行：** 由用户向 Codex 下达阶段 1 执行指令；阶段 1 验收通过后，再下达阶段 2。
- **验证：** 阶段 1 运行 `./tools/verify.sh --native`（含 pysim 与真实对拍）及 torch 测试；阶段 2 运行 `./tools/verify.sh`。
- **风险：**
  - 字段同步牵涉多个规则节点，必须是一个事务、一个撤销步骤，失败时不能留下只同步了一部分的状态。
  - Python 来源的 TCP 行为若与 SimulationServer 有细微差别（分帧、busy 时机、close 之后的处理），外部程序就能察觉后端不同。以真实对拍为准。
  - 大量消息不能拖慢转发；浏览器只渲染最近的若干条。
- **审查：** Claude Code 逐阶段验收。阶段 1 做独立对拍、加载差分与错误注入；阶段 2 复跑中间件对拍，并在浏览器中检查面板。
