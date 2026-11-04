# 仿真外部协议 v5

[文档导航](README.md) · [场景格式](scene_format.md) · [开发与验证](development.md)

协议名称 `sim-protocol`，版本 `5`，由命令行运行器与编辑器共用。项目与场景仍使用 sim-project / 9、sim-node / 9、sim-scene / 8，协议单独版本化；开发阶段不兼容的协议改动增加版本，不保留兼容分支。

Python 程序也可用 [pysim](python_sim.md) 直接读取导出场景，在进程内调用同一协议的字典 / JSON 行接口，无需 TCP 或 Godot。已支持行为树和 none / capture / fps 全部规则；错误代码、中文消息和全部服务端字段均由真实命令行对拍核对。

## 启动与连接

```sh
godot --headless --no-header --path /absolute/editor -s res://tools/run_sim.gd -- /absolute/project <scene-uid-or-unique-name> [--port 5577]
python3 /absolute/editor/tools/sim_client_example.py --port 5577 --steps 10 --seed 0
```

运行器从绝对项目目录经 ProjectStorage 读取磁盘清单和节点，按 uid 优先匹配，否则要求地图名称唯一。所选地图必须有效且至少有一个 formatInput 角色。错误参数、损坏 / 不存在的地图、无受控角色、无法监听端口均向 stderr 说明原因并以非零码退出。当前版本不直接读取导出文件，不应用编辑器内存草稿，也不写项目。warning 不阻止有效地图运行。

只监听 `127.0.0.1`，默认端口 `5577`，`--port` 为 1–65535 的整数。监听成功后 stdout 仅打印一行就绪信息；Godot 启动参数 `--no-header` 消除引擎横幅：

```json
{"type":"ready","host":"127.0.0.1","port":5577,"scene":"场景 uid"}
```

外部程序作为 TCP 客户端连接。一个连接控制全部 formatInput 角色；新连接先收到 hello，已有连接时另一个连接收到 busy 后被关闭。等待连接 / 回复不设超时，等待时让出 CPU；仿真按决策时刻直接跳转，不以每秒 4 tick 限速。directInput 角色在命令行中原地 wait，启动时向 stderr 提示一次；behaviorTree 角色由内核在请求阶段自动评估并行动，无占位提示，动作照常进入 world.events。

消息为 UTF-8 JSON 对象，一行一条，以 LF（`\n`）结束；CRLF 也可读取。TCP 分片会缓存到完整一行，合并收到的多行依次处理。JSON 严格解析：重复键、非法语法和无效 UTF-8 拒绝；字段缺失、类型不对、未知字段拒绝。字符列表不能重复。字符串中的换行必须使用 JSON 转义，信号字段不会被拆成额外消息。

### 编辑器宿主

在编辑器中打开地图，设置 formatInput 角色，点「运行」即开始监听；外部端口在设置窗口的「运行」分类（Run →「运行设置…」）设置 1–65535 的整数，默认 5577，保存到本机 `user://settings.cfg`，不进入项目，运行期间不能修改。端口不可用时拒绝启动；没有 formatInput 角色时不监听。「运行」页签显示端口和连接状态。网络收发不阻塞界面；一个客户端控制全部 formatInput，第二连接仍收到 busy。

hello / start / request / actions / observe 使用下方相同字段与错误代码。hello.scene.rule 只含所选规则设置，所有等级均可使用。初始 hello.scene 来自编辑器的有效内存场景，包含未保存修改。directInput 同刻到期时在界面逐个请求，formatInput 同时向客户端请求；双方全部提交后才按每秒 4 tick 推进，等待连接或任一输入时冻结。behaviorTree 在同一内核中自动执行，使用角色自己的观测等级、静态属性与独立运行状态，规则见[行为树](behavior_tree.md#执行与复位)。暂停冻结运行并拒绝 actions，回复 not_waiting、中文 message 说明已暂停，原 request 保留；点「运行」继续后可重发。存在待回复 request 时，暂停期间仍可 observe，也可 end / reset / close。reset 从初始场景重建所有规则 health / 存在状态、世界和所有行为树状态（记忆、地图知识、节点进度 / 计时、巡逻索引 / 方向）并恢复运行，episode 加 1，time / elapsed 和游标归零。

编辑器收到 end 或 close 后发 reason=client 的 ended，结束运行并断开，编辑器本身保持打开；要再次运行需在编辑器点「运行」并建立新连接。编辑器点「结束」、切地图或关闭项目时，先发 reason=editor 的 ended 再断开。客户端已连接但尚未 start 时也可收到编辑器结束通知，此时 episode=0、time=0。

意外断开时编辑器保留内核、已提交意图、当前待回复批次与事件游标，并暂停、提示。新连接先收到相同初始场景的 hello，再发送 start（带 world_state 选择）：若有待回复批次，重发该 request 的 episode、time、agents、elapsed 与 events；只按新选择增减 world.state，不消耗游标。若断开前外部动作已接受，则无需重发，等待仍未提交的 directInput，或继续尚未完成的动作，到下一决策时刻再发 request。重连不增加 episode，也不重置世界。因断线自动暂停的运行在 start 后继续；断线前已手动暂停则保留暂停。

以下回合表和完整交换示例以命令行宿主为准；编辑器结束与断线行为按本节执行。Python 示例默认演示同一连接内 end / reset，适用于命令行；`python3 tools/sim_client_example.py --editor --port 5577 --steps 10` 只执行一回合，end 后等待编辑器断开。有 directInput 时需同时在界面提交本地动作。

### 经中间件连接

外部程序可统一连接 `127.0.0.1:5578`；[中间件与监控面板](python_sim.md#中间件与监控面板)可选择 Godot 或 Python 来源：

```sh
uv run --project pysim python -m pysim.gateway --godot 5577
# 或以导出文件承载 Python 会话
uv run --project pysim python -m pysim.gateway --scene /absolute/scene.simscene.json
python3 tools/sim_client_example.py --port 5578 --steps 10
```

Godot 来源先启动命令行运行器或编辑器宿主；转发字节原样，busy、暂停、结束与重连语义均由 Godot 决定，连接断开或后端不可用时不添加协议消息。Python 来源每个连接重新读取导出并建立全新的命令行式 Session；busy、LF / CRLF、分片、同次读取的多行先 receive 再 advance，以及 close 后发完再断开，与真实命令行运行器逐字节对拍。中间件常驻，Python 的下一连接得到新会话；Godot 来源仍需按宿主生命周期重新运行。编辑器示例经中间件同样加 `--editor`。编辑器的「监控面板」按钮可直接以 Godot 来源启动中间件并指向本编辑器的外部端口，协议与转发行为不变。

面板默认在 `http://127.0.0.1:8765/`，只读消息、观测、世界事件与信号；空闲时可切换下次连接的来源。`--listen`、`--panel`、`--record` 与离线 JSONL 浏览见上述文档。节点 / 项目 / 导出 / 协议版本仍为 9 / 9 / 8 / 5。

## 时间、顺序与事件游标

所有 time、elapsed 都是整数单位，每 tick **60** 份。time 从本回合开始计，顶层 request.time 与每个 observation.time 相同。Quota 固定 1–5；角色在自己的决策时刻经过的机会数为 `time × quota ÷ 60`，总是整数。elapsed 是该角色距上一条请求经过的时间，首次为 0。

内核按[行动约定](scene_format.md#行动约定)及[交互规则](interaction_rules.md#动作与结算顺序)推进：整数时刻切全部 camera 帧并检测 → every 规则 → 按 Priority 逐个完成动作、执行规则判定并检测 → fps 同刻统一出局并检测 → 判定自动结束或请求全部到期在场角色。同一时刻的 formatInput 角色合成一条 request，按 Priority 升序；全部动作合法才统一提交，提交意图不会改变世界。执行中的动作不能替换或排队。

每个角色有独立事件游标，只在向它发出 request 时前移；world.events 的游标只在发出 request 或自动出局的 ended 时前移。observe 不改变运行状态或任一游标。第一次请求包含 tick 0 初始化产生的事件；后续请求覆盖两次请求之间的全部对应事件，无重复、无遗漏。非 formatInput 角色没有请求游标推进，observe 可查看它本回合以来的相关事件。

## 服务端消息

以下字段按表中顺序输出，省略标明为可选的字段。同样的初始场景和动作序列产生逐字节相同的服务端消息记录。JSON 使用紧凑格式，字典保留固定插入顺序，不按字母重排；节点数组按文档顺序，controlled / request.agents 按 Priority，动作按 Action 栏顺序，格子按 y、x。客户端 actions 字典的键顺序不影响执行。

| type | 字段（含 type，按顺序） | 含义 |
| --- | --- | --- |
| hello | type、protocol、version、units_per_tick、scene、controlled | scene 为完整初始 SceneExport.encode 结果；controlled 为 formatInput 角色 id |
| request | type、episode、time、world、agents | episode 从 1 开始；world 先 events，协商要求时再 state；每项 agent 为 character、elapsed、observation |
| observation | type、agents | observe 的回复；每项为 character、observation，按查询列表顺序 |
| ended | type、episode、time、reason，eliminated 时追加 world | client 表示客户端结束；editor 表示编辑器结束运行；eliminated 表示所有原始 formatInput 角色出局，world 为终局增量事件及按 start 选择的 state |
| error | type、code、message、相关字段 | message 供人阅读；程序判断 code 和附加稳定代码，不解析中文说明 |

## 客户端消息与回合

| type | 额外必需字段 | 效果 |
| --- | --- | --- |
| start | world_state：bool | 收到 hello 后开始第 1 回合，立即发第一条 request；true 才在每条 request 中附带 world.state |
| actions | actions：对象，角色 id → 动作名字符串 | 必须恰好覆盖当前 request 全部角色；全部校验通过才调度任何动作 |
| observe | characters：角色 id 字符串数组 | 仅有待回复 request 时可查询任意角色，包括非 formatInput；回复 observation，不消耗事件 |
| end | 无 | 活跃回合结束，回复 ended，连接保留；之后只接受 reset 或 close |
| reset | 无 | start 后任何时候丢弃当前回合，episode 加 1，从完整初始场景重新开始并发第一条 request；保留 world_state 选择 |
| close | 无 | 任意时刻关闭运行器；活跃回合先回复 reason=client 的 ended，随后断开并以 0 退出；尚未 start 或已 ended 时不重复发 ended |

end 可以在等待动作或动作执行期间发送。已结束后不得重新 start，应使用 reset。连接断开时命令行运行器以 0 退出。start / reset 后第一条 request 的 time、elapsed 都为 0，动作结果为空，规则执行次数、检测 / 区域状态、携带物品、目标移除和所有事件游标都重置。

有效 actions 不另发确认；宿主推进后发下一条 request。批量消息在一轮收取中依次处理，因此在已接受 actions、下一条 request 尚未生成时再次发送 actions 或 observe，会收到 not_waiting。客户端应收到下一条 request 后再回复。

所有原始 formatInput 角色都出局时，在最后出局的整个时刻结算完毕后自动发送 ended，字段顺序为 type、episode、time、reason=eliminated、world。world.events 自上次 request 的世界游标开始，start 要求时附 world.state。之后只接受 reset 或 close；命令行保留连接，编辑器发送终局消息后结束并断开。没有 formatInput 的编辑器场景不自动结束。掉落、检测退出和同刻攻击顺序见[交互规则](interaction_rules.md)。

## 角色观测

顶层按 `time`、`self`、`visible_cells`、`seen`、`global`（仅 global 等级）、`actions`、`events` 排列。

角色 observation_level 默认为 local。local 策略只使用公共的 hello.scene.rule、网格大小、自身静态属性与每次自身观测；map 策略再可读取 hello.scene 中的开局地图，但排除其他全部角色（敌我都不包含）；global 策略再使用每次的 global 字段。hello.scene 仍为完整初始场景，供奖励或集中式 critic，客户端负责按每个角色等级限制策略输入。[pysim.rl](python_sim.md#权限与网格通道) 的编码器按此权限隔离策略张量，world 仅供奖励或集中式 critic 使用。formatInput 与行为树角色采用同一观测函数。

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

seen 的四类字段按 characters、objects、cameras、terrain 排列。已摧毁地形格不再出现，未加载地形省略；未变化的已加载地形也报告，已打开的门 blocked=false。blocked 表示是否挡住当前观察者：双方 independent_occupy=true 且 collision_layer 位交集非零才为 true。显隐、Mask、阵营不改变阻挡判断；打开的门不挡。

global.characters 是全部其他在场角色，按 id、faction、position、facing、carried、blocked 输出，fps 在 carried 后增加 health；carried 为携带物品 id。global.objects 是现存物品（id、position）；global.cameras 是现存 camera（id、faction、position、frame、blocked），各数组按文档顺序。global.terrain 是全图相对初始场景的 destroyed / open 变化，与 world.state.terrain 相同；区别于 seen.terrain 的当前格列表。global 不受视野与编辑器显隐限制，不包括角色自己或已移除的物品 / camera。world.state 的所有角色均带 exists（出局为 false），fps 再带 health，不因观测等级而变。

last_action 按 action、success 排列；失败时依次附 reason、by 或 target。角色 events 的 action 字段同 last_action；enter / exit 附 source（检测源 id）。角色观测仅含自己的 action / enter / exit，不包含规则、区域或信号文字；这些只进入世界事件。

| 失败 reason | 附加字段 |
| --- | --- |
| out_of_grid | 无 |
| blocked | by：挡住移动的对象 id；移动照样转向并消耗全部耗时 |
| target_missing | target：已被其他动作移除的锁定目标 id |
| destination_blocked | by：占据 jump 终点的对象 id |

fps 的 attack 耗时固定来自 rule.attack_quota，视野内有在场敌人才可用；在决策时锁定最近敌人，规则详见[交互规则](interaction_rules.md#fps)。方向和 wait 在 Action 栏内就可用；被挡住的移动和当时 E 被占的 jump 仍可提交，之后按完成时状态决定成败。无目标的 pick / destroy 用 no_target，不位于 jump 起点用 not_on_jump；destroy / jump 缺少目标时 cost=0（没有可确定的目标耗时），不能提交。目标存在时耗时来自其 destroy_quota_cost / quota_cost，pick 用动作行 quota。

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

每个 signal 的 fields 恰好符合 hello.scene 中该通道的字段声明（key 与顺序一致）；动作只提供每个字段的文本值，通道改名后 name 跟随名称，身份仍取 source。字段为空时 fields=[]。这些事件只进入 world.events，角色观测保持自己的 action / enter / exit；协议不添加中文 message。

无角色的 every 规则使用空字符串 actor。世界 action 的 target 仍保留成功交互的稳定目标 id；目标消失失败时只出现一次 target。角色 action 不含全局目标详情，失败所需 target / by 除外。规则动作先于该动作结算后的检测，日志顺序就是实际执行顺序。

world.state 按 characters、objects、cameras、terrain 排列：

- characters：每项 id、exists、position、facing、carried；fps 追加 health。出局角色保留最后位置和朝向、carried 因掉落而为空。
- objects：每项 id、exists、position，保留已移除身份。
- cameras：每项 id、exists、frame，被移除后的帧冻结在最后状态。
- terrain：destroyed、open，每项 terrain、cell，包含视野外变化。open 是当前由规则打开的剩余格子，成功关门后移除；初始即不占位不列入 open。

出局处理顺序为 eliminated → 匹配规则及其动作 → 按携带顺序 drop → 检测 / 区域离开；fps 同刻全部出局 / 掉落完成后统一检测。每次时机的规则文档顺序、去重、条件和次数限制见[规则与通道](scene_format.md#规则与通道)。

完整初始场景只在 hello 给出。各角色自己的观测供策略使用；world 中的全局信息供外部计算奖励或集中式 critic 使用，本程序不计算奖励或胜负。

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
| busy | 已有客户端连接，新连接被拒绝后关闭 |

先做 JSON / 消息结构校验，再处理回合状态与动作语义。消息错误不会消耗时间、事件游标或部分调度动作；request 保持等待，客户端必须重发完整合法批次。同时到期角色抢占同一格、目标在完成前消失等属于动作结果，不产生协议 error。

## 完整交互示例

下例是一张 2×1 地图：一名 Quota=1、朝右、Action 栏只有 wait 的 formatInput 角色，无检测源。消息按 hello → start → request → actions → request → end → reset → close 完整列出，客户端与服务端消息交错显示。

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

随后服务端断开并退出。world_state=true、observe 和错误重发见上方字段表；[Python 示例客户端](../tools/sim_client_example.py)仅使用标准库，随机选择可用动作，运行一回合后 end / reset，再运行一回合后 close。每回合重新使用相同 seed，便于对照重置后的结果。
