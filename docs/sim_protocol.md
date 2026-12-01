# 仿真外部协议 v5

[文档导航](README.md) · [场景格式](scene_format.md) · [开发与验证](development.md)

这份文档是仿真外部协议的正式定义：编码、连接方式、回合控制、角色观测、世界事件和错误处理。它写给编写外部程序、用其他语言实现客户端或修改内核的人。初次接入建议先读按时间顺序讲解的 [formatInput 信息接口规范](instruction/formatinput-interface.zh.md)。

- 协议名称 `sim-protocol`，版本 `5`，命令行运行器与编辑器共用。
- 项目与场景的格式另有版本：sim-project / 10、sim-node / 9、sim-scene / 8。协议单独定版本；开发阶段不兼容的协议改动增加版本，不保留兼容分支。
- Python 程序也可以用 [pysim](python_sim.md) 直接读取导出的场景，在进程内调用同一协议的字典 / JSON 行接口，不需要 TCP 或 Godot。pysim 支持行为树和 none / capture / fps 全部规则；它的错误代码、中文消息和全部服务端字段，都与真实的 Godot 命令行运行器逐字节比较过（这类测试称为「对拍」）。

## 编码规则

服务端写出的每一条 v5 消息都满足以下规则。外部程序可以使用任何符合标准的 JSON 解析器，不必复刻 pysim 的严格解析器或浮点编码器。

1. **字节与分帧：** UTF-8，无 BOM；一行一个 JSON 对象，以单个 LF（U+000A）结束。不在行外附加空白或其他内容。字符串内的换行必须转义，不能成为物理行终止符。
2. **分隔符与顺序：** 紧凑分隔符 `,` 和 `:`，两侧不加空格。字段按下文的顺序输出，不按字母排序；条件字段只在适用时出现。数组顺序按文档规定。客户端对象键顺序不影响语义，actions 角色键顺序不改变执行顺序。
3. **整数与时间：** 整数使用十进制整数记号，不带小数点或指数，范围为 −9223372036854775808 至 9223372036854775807；布尔值不能充当整数。time 从回合起点计，elapsed 是该角色距上次请求的时间差；两者都是非负整数单位，每 tick 恰为 60 单位，首次请求均为 0。
4. **浮点：** 必须有限，使用 Godot 4.7 的 Grisu2 数字及科学计数阈值，保留浮点记号。负零统一写为 `0.0`；例如 `1.0`、`1e+15`、`1e-05`、`100000000000000.0`。指数使用小写 e 和符号；需要时保留指数前导零。算法与位模式对照见 [Python 编码说明](python_sim.md#严格加载编码与错误)及默认浮点对拍。接收方按标准双精度 JSON 数字读取即可，不要求重新编码得到同样文本。
5. **字符串：** 保留非 ASCII 文本，不把它普遍转换成 Unicode 转义。双引号、反斜杠转义为 `\"`、`\\`；U+0000–U+001F 中，退格、换页、换行、回车、制表分别使用 `\b \f \n \r \t`，其余使用小写 `\u00xx`（垂直制表为 `\u000b`，不使用非标准 `\v`）。不写出未转义控制字符或 Unicode 代理项。
6. **严格 JSON：** 不出现 NaN、Infinity、重复键、注释或尾随逗号。字段名区分大小写。

客户端建议使用同样的 UTF-8 / JSON 行编码。接收时也接受 CRLF、JSON 空白和任意的对象键顺序，未知的客户端字段一律拒绝；行首 BOM 和原始 NUL 的接收处理见 [Python 行接口](python_sim.md#进程内消息接口)。本文中的换行、缩进和 jsonc 注释只为方便阅读，服务端实际写出的格式按本节规则。

## 机器可读规范与兼容策略

[sim_protocol.schema.json](sim_protocol.schema.json) 使用 [JSON Schema 2020-12](https://json-schema.org/draft/2020-12/schema)，覆盖五种服务端消息和六种客户端消息，以及观测、动作、世界事件、世界状态等共用结构。

- `$defs.serverMessage` / `$defs.clientMessage` 分别校验两个方向的消息。
- `hello.scene` 只检查 format=sim-scene、version=8，完整内容遵循[场景导出格式](scene_format.md#场景导出对外格式)，这里不重复导出的 schema。
- `runnerReady` / `linkResult` 只用来说明内部链路和运行器的 stdout，不在外部消息集合里。

**Schema 表达不了的部分：**

- local 与 map 的观测结构相同，不含 global；global 等级的观测要求有 global 字段。观测本身没有等级字段，等级来自 hello.scene。
- health 只适用于 fps，这类跨消息的条件，以及角色引用、actions 恰好覆盖当前请求、按 character 唯一、信号字段与通道声明一致，都由内核和对拍测试检查。JSON Schema 的 uniqueItems 能检查字符串列表或完整条目的重复，但不能表达「按条目的某个属性唯一」。
- Schema 校验的是解码后的结构，检查不了 UTF-8、BOM、LF、键顺序、重复键或数字的原始写法；标准 JSON Schema 的 integer 也无法区分数学上相等的 `1` 与 `1.0`。编码规则由写出端的实现和逐字节的对拍保证，不能用一次 json.loads 后的 Schema 校验代替对行边界的检查。

**兼容策略：**

- **服务端只新增字段：** 不增加协议版本。外部程序应忽略未知字段；已有字段的含义不变。
- **客户端消息：** 字段集合保持严格，缺少、类型错误和未知字段都拒绝，不静默忽略。
- **不兼容变更：** 删除字段、改名、改变含义或收紧范围时增加协议版本；开发阶段不预建迁移或兼容分支。
- **同步维护：** Schema、文档和实现必须在同一任务内更新。当前 Schema 的对象使用 additionalProperties=false，是已发布结构的精确快照，用来发现没有登记的输出；这不表示外部程序应拒绝将来同版本服务端新增的字段。用严格的 Schema 校验时，要与当前实现的版本配套使用，不要把旧快照当作运行时的向前兼容过滤器。

**测试：** 默认测试用 Schema 校验两种真实内核在内部链路和经面板时的消息、内核接受的客户端消息、文档中的示例和[反例](sim_protocol.invalid.json)，并核对枚举以及代码和运行的覆盖。JSON 代码块前的 protocol-schema 注释指明它对应的定义；jsonc 块只去掉解释用的注释，不补齐也不跳过内容。

## 连接方式

外部程序和仿真进程都只与面板（`pysim.gateway`）通信，彼此不直接连接；面板也不区分仿真进程是 Godot 还是 pysim。面板只在 `127.0.0.1` 上监听三个端口：

| 端口 | 默认 | 用途 |
| --- | --- | --- |
| 仿真端口 | 5577 | 仿真进程主动接入 |
| 外部程序端口 | 5578 | 外部程序连接 |
| 网页端口 | 8765 | 浏览器 |

仿真进程自己不监听任何端口，所以外部程序不能直接连 5577，要连面板的外部程序端口。

```sh
uv run --project pysim python -m pysim.gateway [--sim-port 5577] [--listen 5578] [--panel 8765] [--mode manual|external] [--record 文件] [--config 文件]
godot --headless --no-header --path /absolute/editor -s res://tools/run_sim.gd -- /absolute/project <scene-uid-or-unique-name> [--connect 5577]
uv run --project pysim python -m pysim connect /absolute/scene.simscene.json [--port 5577]
python3 /absolute/editor/tools/sim_client_example.py --port 5578 --steps 10 --seed 0
```

面板的界面、记录与启动参数见 [Python 仿真 · 面板](python_sim.md#面板中间件)。批量训练直接在进程内使用 pysim.rl，不经过面板。

### 内部链路（仿真进程 ↔ 面板）

1. 仿真进程连上面板的仿真端口后立即发送 hello，内容与下文的 hello 相同。
2. 面板先回一行接入结果：`{"type":"link","status":"accepted"}`。已有仿真接入时改回 `{"type":"link","status":"busy","message":"A simulation is already attached to the panel."}` 并关闭连接。仿真进程收到 accepted 之前不处理其他行；收到 busy 时报告原因并结束。
3. 之后面板发送 v5 客户端消息，仿真进程发送 v5 服务端消息，内容和字节都不变。link 行只出现在内部链路上，不转发给外部程序。
4. 任一方关闭连接，链路即结束，不重连、不重发。

### 仿真进程

- **Godot 命令行运行器**从绝对路径的项目目录经 ProjectStorage 读取磁盘上的清单和节点，优先按 uid 匹配地图，否则要求地图名称唯一。所选地图必须有效，且至少有一个 formatInput 角色。它不直接读取导出文件，不应用编辑器内存中的草稿，也不写项目；warning 不阻止有效的地图运行。
- **`python -m pysim connect`** 对导出文件做同样的事，内部仍是进程内的 Session。
- 两者的 `--connect` / `--port` 都是 1–65535 的整数，默认 5577。

两种仿真进程的行为一致：接入被接受后，stdout 打印一行就绪信息；无法连接、收到 busy、参数或文件 / 地图出错时，stdout 为空，stderr 说明原因，以非零码退出；接入后链路关闭（包括 close 之后）以 0 退出。Godot 的启动参数 `--no-header` 去掉引擎的横幅：

<!-- protocol-schema: runnerReady -->
```json
{"type":"ready","host":"127.0.0.1","port":5577,"scene":"场景 uid"}
```

**运行方式：**

- 仿真按决策时刻直接跳转，不受每秒 4 tick 的限速；等待回复不设超时，等待时让出 CPU。
- 一次读到的多行先全部接收，再推进一次；close 的回复全部发完才断开。
- directInput 角色在命令行中原地 wait，启动时向 stderr 提示一次；behaviorTree 角色由内核在请求阶段自动评估并行动，没有提示，动作照常进入 world.events。
- Godot 命令行运行器在 headless 模式下关闭引擎默认的每帧休眠，只用自己的自适应等待：没有输入时等待 20 µs 加连续空闲时长的 1/14，上限 2 ms；读入或成功写出数据（包括部分写入）后重新计时，输出没排空时始终只等 20 µs。等待策略不影响接收、推进和排空输出的顺序，长时间等外部程序时也不会一直忙轮询。这只在 `tools/run_sim.gd` 中生效，编辑器宿主仍按每秒 4 tick 播放。吞吐和连接后 10 秒的空闲 CPU 可以用[传输基准](python_sim.md#传输性能)复测。

**消息分帧：** 消息为 UTF-8 的 JSON 对象，一行一条，以 LF（`\n`）结束，也接受 CRLF。TCP 分片会缓存到完整的一行，一次收到的多行依次处理。JSON 严格解析：重复键、非法语法和无效 UTF-8 都拒绝；字段缺失、类型不对、未知字段也拒绝。角色列表不能有重复。字符串中的换行必须用 JSON 转义，所以信号字段不会被拆成额外的消息。

### 外部程序与面板

外部程序作为 TCP 客户端连接面板的外部程序端口，连上即收到面板保存的 hello（还没有仿真接入时，等接入后再收到）。面板一次只服务一个外部程序，多余的连接收到 `{"type":"error","code":"busy","message":"A client is already connected."}` 后被关闭。

面板有「人工输入」（默认，可用 `--mode external` 改）和「外部程序」两种模式，可以在网页上随时切换。一条消息是否转发，按它到达面板时的模式判定：

| 情况 | 人工输入模式 | 外部程序模式 |
| --- | --- | --- |
| 内核输出（request / observation / ended / error） | 只记录；request 生成人工表单 | 记录并转发给外部程序；没有外部程序时标为「未转发」 |
| 外部程序的 start（会话未开始） | 只记录，「未转发」 | 原样转发 |
| 外部程序的 start（会话已开始） | 只记录，「未转发」 | 吸收：不转发也不回复，标为「已吸收」，它的 world_state 不生效 |
| 外部程序的其他消息 | 只记录，「未转发」 | 原样转发，一次读到的多行一起转发。能确定会被拒绝时在记录中附预检标注 |
| 面板的「开始 / 结束 / 重置 / 关闭」与人工提交 | 转给内核 | 控制按钮转给内核；人工提交不可用 |

**手动转发：** 切到外部程序模式后，之后到达的内核输出会自动转发。外部程序已连接时，也可以在实时记录里选中当前这次仿真接入的一条内核消息，点「转发给外部程序」补发它的原始字节。

- 正在等待回复的 request 标为「当前待回复」，同一次接入的其他 request 标为「已过期」；发送已过期的 request 需要确认。
- 外部程序的回复总是作用于内核当前待回复的请求（actions 不带请求编号）。

**预检：** 检查消息是否是合法的 JSON 对象和已知类型、回合是否已开始或已结束，以及有明确待回复的 request 时，角色和可用动作是否正确。

- 只有内核必然回 error 时，才标「预计被拒」并显示代码和原因。消息照常按原字节、原顺序转发，由内核裁决。
- 在外部程序模式下，面板唯一会吸收的消息是重复的 start。
- 批量发送后正在推进、请求在途，或链路可能已经结束时，面板只标注仍能确定的错误。

**断开：**

- 外部程序断开后，仿真继续等待，之后的内核输出标为「未转发」；新连上的外部程序只收到 hello。
- 只关闭写方向（半关闭）同样算断开：面板读到 EOF 就记录外部程序断开并关闭这条连接，之后到达的内核输出不再转发，所以收不到刚发出的 close / end 的 ended 回复。需要这些回复的程序应保持连接继续读：end 读到 ended，close 一直读到 EOF，然后再关闭连接。
- 仿真进程断开时，面板先按当前模式处理完最后的内核输出，再关闭外部程序的连接，所以 end / close 之后客户端照样会看到断开。
- 所有回复都由内核按协议给出，面板不伪造协议消息。

### 编辑器宿主

**接入面板：** 有 formatInput 角色的地图点「运行」时，编辑器建好内核、停在 tick 0，并接入设置中的「Simulation port」（Run →「运行设置…」，1–65535，默认 5577，保存在本机的 `user://settings.cfg`，运行期间不能修改）。

- 连接被拒绝时，用设置中的 uv 启动面板，就绪后再接入，并打开一次浏览器；面板已经在运行（不论是谁启动的）就直接接入。
- uv 未设置、面板启动失败、收到 busy，或编辑器启动的面板仍在使用另一个仿真端口时，拒绝运行并说明原因。
- 没有 formatInput 角色的场景照常在本地运行，不接入面板，也不受面板及其端口影响。
- 「运行」页签依次显示「正在接入面板…」「已接入面板 · 等待开始」「等待回复：「角色名」」「已接入面板」，并提示面板地址和「外部程序端口请在面板中查看」。

**消息与推进：** hello / start / request / actions / observe 使用下文相同的字段和错误代码。

- hello.scene.rule 只含所选规则的设置，所有观测等级都可以使用。初始的 hello.scene 来自编辑器内存中的有效场景，包含未保存的修改。
- 同一时刻到期的 directInput 角色在界面上逐个请求，formatInput 角色同时向面板请求；双方全部提交后才按每秒 4 tick 推进。面板「开始」之前，或任一方的输入还没到时，时间冻结。每个决策时刻的 request 只发送一次。
- behaviorTree 角色在同一内核中自动执行，使用角色自己的观测等级、静态属性和独立的运行状态，规则见[行为树](behavior_tree.md#执行与复位)。

**暂停与 reset：**

- 暂停冻结运行并拒绝 actions：回复 not_waiting，固定英文 message 说明已暂停，原 request 保留；点「运行」继续后可以重发。有待回复的 request 时，暂停期间仍可以 observe，也可以 end / reset / close。
- reset 从初始场景重建所有规则的 health 和存在状态、世界和所有行为树状态（记忆、地图知识、节点进度与计时、巡逻索引与方向）并恢复运行；episode 加 1，time / elapsed 和游标归零。

**结束：**

- 编辑器收到 end 或 close 后，发送 reason=client 的 ended，结束运行并断开链路，编辑器本身保持打开；要再次运行，需要在编辑器里重新点「运行」接入。
- 编辑器点「结束」、切换地图或关闭项目时，先发 reason=editor 的 ended 再断开。已接入但尚未开始时，也可能收到编辑器的结束通知，此时 episode=0、time=0。
- 链路因其他原因断开时，编辑器结束本次运行并说明原因，不续跑、不重连、不重发。

**与命令行的差别：** 下文的回合表和完整交换示例以命令行宿主为准，编辑器的结束行为按本节。Python 示例客户端默认演示在同一连接里 end / reset，适用于命令行；`python3 tools/sim_client_example.py --editor --port 5578 --steps 10` 只执行一回合，end 后等待断开，需要在面板处于外部程序模式、会话尚未开始时连接。有 directInput 角色时，还要同时在界面上提交本地动作。

当前版本：节点 9、项目 10、导出 8、协议 5。

## 时间、顺序与事件游标

**时间：**

- 所有 time、elapsed 都是整数单位，每 tick **60** 份。time 从本回合开始计，顶层的 request.time 与每个 observation.time 相同。
- Quota 固定为 1–5；角色在自己的决策时刻经过的机会数为 `time × quota ÷ 60`，总是整数。
- elapsed 是该角色距上一条请求经过的时间，第一次为 0。

**推进顺序：** 内核按[行动约定](scene_format.md#行动约定)和[交互规则](interaction_rules.md#动作与结算顺序)推进：整数时刻切换全部 camera 帧并检测 → every 规则 → 按 Priority 逐个完成动作、执行规则判定并检测 → fps 同刻统一出局并检测 → 判定是否自动结束，否则请求全部到期且在场的角色。

- 同一时刻的 formatInput 角色合成一条 request，按 Priority 升序。
- 全部动作合法才统一提交；提交意图不会改变世界。执行中的动作不能替换，也不能排队。

**事件游标：**

- 每个角色有独立的事件游标，只在向它发出 request 时前移；world.events 的游标只在发出 request 或自动出局的 ended 时前移。observe 不改变运行状态或任何游标。
- 第一次请求包含 tick 0 初始化产生的事件；之后的请求覆盖两次请求之间的全部对应事件，不重复、不遗漏。
- 非 formatInput 角色的请求游标不前移，用 observe 可以查看它本回合以来的相关事件。

## 服务端消息

字段按表中的顺序输出，标明可选的字段在不适用时省略。同样的初始场景和动作序列，产生逐字节相同的服务端消息。

- JSON 使用紧凑格式，字典保留固定的插入顺序，不按字母重排。
- 节点数组按文档顺序，controlled / request.agents 按 Priority，动作按 Action 栏顺序，格子按 y、x。
- 客户端 actions 字典的键顺序不影响执行。

| type | 字段（含 type，按顺序） | 含义 |
| --- | --- | --- |
| hello | type、protocol、version、units_per_tick、scene、controlled | scene 为完整初始 SceneExport.encode 结果；controlled 为 formatInput 角色 id |
| request | type、episode、time、world、agents | episode 从 1 开始；world 先 events，协商要求时再 state；每项 agent 为 character、elapsed、observation |
| observation | type、agents | observe 的回复；每项为 character、observation，按查询列表顺序 |
| ended | type、episode、time、reason，eliminated 时追加 world | client 表示客户端结束；editor 表示编辑器结束运行；eliminated 表示所有原始 formatInput 角色出局，world 为终局增量事件及按 start 选择的 state |
| error | type、code、message、相关字段 | message 供人阅读；程序判断 code 和附加稳定代码，不解析 message 原文 |

## 客户端消息与回合

| type | 额外必需字段 | 效果 |
| --- | --- | --- |
| start | world_state：bool | 收到 hello 后开始第 1 回合，立即发第一条 request；true 才在每条 request 中附带 world.state |
| actions | actions：对象，角色 id → 动作名字符串 | 必须恰好覆盖当前 request 全部角色；全部校验通过才调度任何动作 |
| observe | characters：角色 id 字符串数组 | 仅有待回复 request 时可查询任意角色，包括非 formatInput；回复 observation，不消耗事件 |
| end | 无 | 活跃回合结束，回复 ended，连接保留；之后只接受 reset 或 close |
| reset | 无 | start 后任何时候丢弃当前回合，episode 加 1，从完整初始场景重新开始并发第一条 request；保留 world_state 选择 |
| close | 无 | 任意时刻关闭运行器；活跃回合先回复 reason=client 的 ended，随后断开并以 0 退出；尚未 start 或已 ended 时不重复发 ended |

**回合：**

- end 可以在等待动作或动作执行期间发送。回合结束后不能重新 start，应使用 reset。链路断开时，命令行运行器以 0 退出。
- start / reset 之后第一条 request 的 time、elapsed 都为 0，动作结果为空；规则执行次数、检测和区域状态、携带物品、目标移除和所有事件游标都重置。

**动作的确认：** 有效的 actions 不另发确认，宿主推进后发下一条 request。一轮收到的多条消息依次处理，所以在 actions 已被接受、下一条 request 还没生成时再发 actions 或 observe，会收到 not_waiting。客户端应收到下一条 request 后再回复。

**自动结束：** 所有原来的 formatInput 角色都出局时，在最后一次出局所在的整个时刻结算完后，自动发送 ended，字段顺序为 type、episode、time、reason=eliminated、world。

- world.events 从上次 request 时的世界游标开始；start 要求时附 world.state。
- 之后只接受 reset 或 close；命令行保留连接，编辑器发送终局消息后结束并断开。
- 没有 formatInput 角色的编辑器场景不会自动结束。掉落、检测退出和同刻攻击的顺序见[交互规则](interaction_rules.md)。

## 角色观测

顶层按 `time`、`self`、`visible_cells`、`seen`、`global`（仅 global 等级）、`actions`、`events` 排列。

**观测等级与策略能用的信息：** 角色的 observation_level 默认为 local。

| 等级 | 策略可以使用 |
| --- | --- |
| local | 公共的 hello.scene.rule、网格大小、自身的静态属性，以及每次的自身观测 |
| map | 另外可以读取 hello.scene 中的开局地图，但排除其他所有角色（敌我都不含） |
| global | 另外使用每次观测中的 global 字段 |

- hello.scene 始终是完整的初始场景，供计算奖励或集中式 critic 使用；按每个角色的等级限制策略输入，是客户端的责任。[pysim.rl](python_sim.md#权限与网格通道) 的编码器就按这套权限隔离策略张量，world 只供奖励或集中式 critic 使用。
- formatInput 角色与行为树角色使用同一个观测函数。

| 字段 | 内容与顺序 |
| --- | --- |
| time | 当前场景时间，整数单位 |
| self | id、faction、position、facing、quota、carried、last_action；fps 在 quota 后增加 health；carried 是按拾取顺序的稳定物品 id；尚无完成动作时 last_action 为 `{}` |
| visible_cells | 当前角色视野内格子 `[x,y]`，按 y、x 排序 |
| seen.characters | 视野内其他角色：id、faction、position、facing、blocked；fps 在 facing 后增加 health；不包括自己、已出局角色，同阵营也报告 |
| seen.objects | 视野内仍存在物品：id、position |
| seen.cameras | 视野内仍存在 camera：id、faction、position、frame（从 0 开始）、blocked |
| seen.terrain | 当前视野内现有的已加载地形格数组，每项 terrain、kind、cell、blocked；按 y、x，再按地形文档顺序 |
| global | 仅 global 等级含此字段；按 characters、objects、cameras、terrain 排列，具体见下文 |
| actions | 标准 Action 栏后追加所选规则动作（fps 的 attack）：name、cost（quota）、enabled；不可用才附 reason：no_target 或 not_on_jump |
| events | 上次向该角色请求之后的 action、enter、exit，按发生顺序；每项先 time、kind，再下述字段 |

**seen：** 四类字段按 characters、objects、cameras、terrain 排列。

- 已摧毁的地形格不再出现，未加载的地形省略；没有变化的已加载地形也照常报告，已打开的门 blocked=false。
- blocked 表示是否挡住当前观察者：双方都是 independent_occupy=true、且 collision_layer 的位交集非零时才为 true。显隐、Mask、阵营不改变阻挡判断；打开的门不挡。

**global：**

- global.characters 是其他所有在场角色，按 id、faction、position、facing、carried、blocked 输出，fps 在 carried 之后增加 health；carried 为携带物品的 id。
- global.objects 是现存的物品（id、position）；global.cameras 是现存的 camera（id、faction、position、frame、blocked）。各数组按文档顺序。
- global.terrain 是全图相对初始场景的 destroyed / open 变化，与 world.state.terrain 相同；而 seen.terrain 是当前视野内的格子列表，两者不同。
- global 不受视野和编辑器显隐的限制，不包括角色自己，也不包括已移除的物品和 camera。
- world.state 中所有角色都带 exists（出局为 false），fps 再带 health，与观测等级无关。

**last_action 与角色事件：**

- last_action 按 action、success 排列；失败时依次附 reason、by 或 target。
- 角色 events 中 action 事件的字段与 last_action 相同；enter / exit 附 source（检测源的 id）。
- 角色观测只含自己的 action / enter / exit，不含规则、区域或信号的内容；这些只进入世界事件。

| 失败 reason | 附加字段 |
| --- | --- |
| out_of_grid | 无 |
| blocked | by：挡住移动的对象 id；移动照样转向并消耗全部耗时 |
| target_missing | target：已被其他动作移除的锁定目标 id |
| destination_blocked | by：占据 jump 终点的对象 id |

**动作的可用性与耗时：**

- fps 的 attack 耗时固定取 rule.attack_quota，视野内有在场的敌人时才可用；决策时锁定最近的敌人，规则见[交互规则](interaction_rules.md#fps)。
- 方向和 wait 只要在 Action 栏里就可用；会被挡住的移动、以及 E 当时被占的 jump 仍可提交，按完成时的状态决定成败。
- 没有目标的 pick / destroy 报 no_target，不站在 jump 起点报 not_on_jump。destroy / jump 缺少目标时 cost=0（没有可以确定的目标耗时），不能提交。
- 目标存在时，耗时取目标的 destroy_quota_cost / quota_cost；pick 用动作行的 quota。

## 世界事件与完整状态

world 先 events，start 指定 world_state=true 时再 state。世界事件每项先 time、kind，随后按下表排列字段；包括所有角色的动作、初始化检测及无角色触发的 every 规则事件。

| kind | 字段 |
| --- | --- |
| action | actor、action、success；失败附 reason、by（如有）；交互附 target，地形 destroy 另附 cell |
| enter、exit | actor、source（camera / detection） |
| area_enter、area_exit | actor、source（area） |
| rule | actor、source（规则）、cause（匹配的时机 type） |
| open | actor、source（地形）、rule |
| close | actor、source（地形）、rule、success；失败时追加 by（挡住的占位者） |
| signal | actor、source（signalFormatOut）、rule、name（通道名称）、fields（按通道声明顺序的 key / value 数组） |
| eliminated | actor（出局者）、by（致其出局的角色）、cause（capture / health） |
| drop | actor（出局者）、source（掉落物品） |

**signal：** 每个 signal 的 fields 恰好符合 hello.scene 中该通道的字段声明（key 和顺序一致）；动作只提供每个字段的文本值。通道改名后 name 跟着变，身份仍以 source 为准。没有字段时 fields=[]。这些事件只进入 world.events，角色观测只有自己的 action / enter / exit；协议不添加人读 message。

**其他约定：**

- 没有角色触发的 every 规则，actor 为空字符串。
- 世界 action 的 target 保留成功交互的稳定目标 id；目标消失导致失败时，target 只出现一次。角色的 action 不含全局的目标详情，失败所需的 target / by 除外。
- 规则动作先于该动作结算后的检测执行，日志顺序就是实际的执行顺序。

world.state 按 characters、objects、cameras、terrain 排列：

- characters：每项 id、exists、position、facing、carried；fps 追加 health。出局角色保留最后位置和朝向、carried 因掉落而为空。
- objects：每项 id、exists、position，保留已移除身份。
- cameras：每项 id、exists、frame，被移除后的帧冻结在最后状态。
- terrain：destroyed、open，每项 terrain、cell，包含视野外变化。open 是当前由规则打开的剩余格子，成功关门后移除；初始即不占位不列入 open。

出局的处理顺序为 eliminated → 匹配的规则及其动作 → 按携带顺序 drop → 检测和区域离开；fps 在同一时刻的全部出局和掉落完成后统一检测。每次时机的规则文档顺序、去重、条件和次数限制见[规则与通道](scene_format.md#规则与通道)。

完整的初始场景只在 hello 中给出。各角色自己的观测供策略使用；world 中的全局信息供外部计算奖励或集中式 critic 使用。仿真本身不计算奖励或胜负。

## 错误与重发

| code | 触发条件 |
| --- | --- |
| malformed_json | 非法 JSON、重复键或无效 UTF-8 |
| unknown_type | 字符串 type 不受支持 |
| invalid_message | 消息不是对象、type 缺失 / 类型错、字段或字段类型错误、未知字段、查询角色重复，或已 start 后再次 start |
| not_started | start 前发送 actions、observe、end 或 reset |
| not_waiting | 活跃回合当前没有待回复 request，却发 actions 或 observe |
| missing_actions | actions 的键集合不是当前 request 角色的完整集合，包括漏项、已知但非当前待决策角色的额外项 |
| unknown_character | actions / observe 引用不存在的角色，附 character |
| eliminated | observe 查询已出局角色，附 character |
| invalid_action | 动作不在该角色的可用动作列表：reason=not_listed；已标不可用：reason=unavailable。附 character、action、reason |
| episode_ended | 回合结束后发 reset / close 之外的已知有效消息 |
| busy | 面板已有外部程序连接，新连接收到后被关闭；由面板发送，不是内核回复 |

先做 JSON 和消息结构的校验，再处理回合状态和动作语义。消息错误不消耗时间或事件游标，也不会只调度一部分动作；request 保持等待，客户端必须重发完整的合法批次。同时到期的角色抢同一格、目标在完成前消失等，属于动作的结果，不产生协议 error。

## 完整交互示例

下例是一张 2×1 地图：一名 Quota=1、朝右、Action 栏只有 wait 的 formatInput 角色，无检测源。消息按 hello → start → request → actions → request → end → reset → close 完整列出，客户端与服务端消息交错显示。

<!-- protocol-schema: message -->
<!-- protocol-example -->

```json
{"type":"hello","protocol":"sim-protocol","version":5,"units_per_tick":60,"scene":{"format":"sim-scene","version":8,"uid":"11111111-1111-4111-8111-111111111111","name":"Interface","grid":{"columns":2,"rows":1,"cell_m":1.0},"rule":{"type":"none"},"nodes":[{"id":"character","type":"character","parent":"dynamicEntity","properties":{"name":"character","position":[0,0],"faction":"red","collision_layer":2,"collision_mask":0,"independent_occupy":true,"facing":"right","vision_range":5,"vision_angle":90,"awareness_range":0,"observation_level":"local","action_priority":1,"actions":[{"name":"wait","quota":1}],"quota":1,"controller":"formatInput","behavior":"","route":[],"route_mode":"loop"}}]},"controlled":["character"]}
{"type":"start","world_state":false}
{"type":"request","episode":1,"time":0,"world":{"events":[]},"agents":[{"character":"character","elapsed":0,"observation":{"time":0,"self":{"id":"character","faction":"red","position":[0,0],"facing":"right","quota":1,"carried":[],"last_action":{}},"visible_cells":[[0,0],[1,0]],"seen":{"characters":[],"objects":[],"cameras":[],"terrain":[]},"actions":[{"name":"wait","cost":1,"enabled":true}],"events":[]}}]}
{"type":"actions","actions":{"character":"wait"}}
{"type":"request","episode":1,"time":60,"world":{"events":[{"time":60,"kind":"action","actor":"character","action":"wait","success":true}]},"agents":[{"character":"character","elapsed":60,"observation":{"time":60,"self":{"id":"character","faction":"red","position":[0,0],"facing":"right","quota":1,"carried":[],"last_action":{"action":"wait","success":true}},"visible_cells":[[0,0],[1,0]],"seen":{"characters":[],"objects":[],"cameras":[],"terrain":[]},"actions":[{"name":"wait","cost":1,"enabled":true}],"events":[{"time":60,"kind":"action","action":"wait","success":true}]}}]}
{"type":"end"}
{"type":"ended","episode":1,"time":60,"reason":"client"}
{"type":"reset"}
{"type":"request","episode":2,"time":0,"world":{"events":[]},"agents":[{"character":"character","elapsed":0,"observation":{"time":0,"self":{"id":"character","faction":"red","position":[0,0],"facing":"right","quota":1,"carried":[],"last_action":{}},"visible_cells":[[0,0],[1,0]],"seen":{"characters":[],"objects":[],"cameras":[],"terrain":[]},"actions":[{"name":"wait","cost":1,"enabled":true}],"events":[]}}]}
{"type":"close"}
{"type":"ended","episode":2,"time":0,"reason":"client"}
```

随后仿真进程关闭链路并退出，面板再关闭外部程序连接。world_state=true、observe 和错误重发见上方字段表；[Python 示例客户端](../tools/sim_client_example.py)仅使用标准库，默认连接面板的外部程序端口 5578，随机选择可用动作，运行一回合后 end / reset，再运行一回合后 close。每回合重新使用相同 seed，便于对照重置后的结果。
