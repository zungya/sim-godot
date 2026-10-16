# sim-interface：仿真外部接口与编辑器接入

- 任务 ID：sim-interface
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-16 确认全部范围，含 D1–D10、默认处理 P1–P16 和两个阶段；时间单位保持每 tick 60 份）
- 依据：用户 2026-10-16 对话中关于阶段 3 外部接口的答复，以及对前两次验收说明的处理意见，逐条记录在「需求与决策」；[simulation 计划](../2026-10-15/019-simulation-plan.md)的 D8、D9；[simulation 阶段 1 验收单](002-simulation-phase-1-review.md)与[阶段 2 验收单](004-simulation-phase-2-review.md)的非阻塞说明
- Git 基线：3bc34fdfd04d95155af0932242f3b414b0770d8f
- 下一接手者：用户向 Codex 下达阶段 3a 执行指令后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 连接使用 TCP，一行一个 JSON。编辑器或命令行运行器在本机端口监听，外部程序作为客户端连接。一个连接控制场景中所有 formatInput 角色，同一时刻到期的角色合并为一条请求 |
| D2 | 观测按之前的草稿：自身状态、视野内的格子、视野内的动态信息、各动作是否可用、上次决策以来与该角色有关的事件。暂时够用，以后可能增加阵营之间传递的信息（警报箱等） |
| D3 | 每条请求附带上次请求以来的全部世界事件；完整的世界状态由外部程序在开始时选择是否附带。策略只用各角色自己的观测，全局信息供外部计算奖励或做集中式 critic |
| D4 | 外部程序选了 Action 栏以外、或请求中标为不可用的动作时，回复 error，该请求继续等待，外部程序必须重发 |
| D5 | 回合控制：end 结束当前回合，reset 从初始场景重新开始，close 关闭命令行运行器；断开连接时命令行运行器退出，编辑器暂停运行并提示；编辑器中点结束会通知外部程序。每次请求都带上该角色上次行动以来发生的全部相关事件 |
| D6 | 分两个阶段、求稳：3a 先做内核侧（观测模块、协议模块、命令行运行器、协议文档、Python 示例客户端），3b 再接入编辑器 |
| D7 | 画布上可能重叠的图标分开摆放：例如角色和物品同格时，一个在左上角、一个在右下角，角色在上 |
| D8 | Quota 固定为 1–5，不再放宽，每个 tick 最多 10 个行动时刻（0、1/5、1/4、1/3、2/5、1/2、3/5、2/3、3/4、4/5）。这 10 个时刻间隔不均匀，时间单位保持每 tick 60 份：60 是能把它们都表示成整数的最小单位，内核在时刻之间直接跳转，不会逐个单位推进 |
| D9 | 以后根据导出文件在 Python 中实现仿真环境，另立任务，不在本计划内 |
| D10 | 每次提交给角色的观测都带当前场景时间。角色可以用场景时间乘以自己的 Quota，算出至今经过了多少次行动机会 |

### 默认处理（用户已随计划一并确认）

| ID | 处理 |
| --- | --- |
| P1 | 时间以整数单位表示，每 tick 60 份，hello 中给出 units_per_tick。观测中的 time 与请求顶层的 time 相同，都是本回合开始以来的时间；time × quota ÷ 60 就是该角色至今经过的行动机会数，在它自己的决策时刻总是整数。每个角色条目另给 elapsed（距它上一条请求经过的时间），供外部程序按时间折扣 |
| P2 | 同一时刻的冲突不是 error。例如两个角色同时移入同一格，Priority 小的成功，另一个照常失败：移动动作仍然转向，耗时照样消耗，它下一条观测中的上一个动作为失败，原因 blocked，并给出挡住它的对象 id。只有选择请求中已标为不可用、或 Action 栏中没有的动作才回复 error |
| P3 | 请求等待回复期间，外部程序可以随时用 observe 按角色查询观测，包括非 formatInput 角色。查询不改变运行状态，也不消耗「上次请求以来的事件」 |
| P4 | 事件种类、失败原因、不可用原因都使用稳定的英文代码；noticeCli 的文字原样放在世界事件里 |
| P5 | noticeCli 的文字只出现在世界事件中，不进入角色观测 |
| P6 | 只监听 127.0.0.1，不对外网开放。默认端口 5577：命令行用 `--port` 指定；编辑器在 Run 菜单中设置（3b），保存在本机设置中，不写入项目 |
| P7 | 命令行运行器的输入是项目目录加地图的 uid 或唯一名称，复用编辑器读取与校验项目的逻辑；直接读导出文件以后再做 |
| P8 | 命令行运行器不限速；directInput、patrolNpc、Algorithm 角色原地等待，并在标准错误输出提示；场景中没有 formatInput 角色时拒绝运行。开始监听后在标准输出打印一行就绪信息，供启动它的程序等待；收到 close 或连接断开后退出；启动阶段出错以非零码退出；等待客户端时不能空转占满 CPU |
| P9 | 外部程序不回复时一直等待，不设超时 |
| P10 | 消息以固定的键顺序输出：同样的场景和同样的动作序列，得到逐字节相同的消息记录 |
| P11 | 协议名称为 sim-protocol，版本从 1 开始，完整规格写入新的 `docs/sim_protocol.md`；按开发阶段规则，不兼容的改动升版本 |
| P12 | 已有一个客户端连接时，新的连接收到 busy 错误后被关闭 |
| P13 | 测试使用 GDScript 编写的客户端在 verify 中跑端到端；Python 示例客户端只用标准库，放在 `tools/`，不进 verify |
| P14 | 图标摆放规则（3b）：同一格只有一个图标时居中、尺寸不变；有多个时缩小并分到格内的角上，两个时占左上和右下，三个、四个时依次占左上、右下、右上、左下。位置和绘制顺序按类型：角色、camera、物品、jump 标记，同类型按文档顺序；角色占左上并画在最上层。超过四个时第四个位置显示剩余数量（如 +2）。点击小图标所在的区域选中对应对象，选中高亮围绕该小图标。编辑、运行和放置预览都按这个规则 |
| P15 | 编辑器接入（3b）：运行开始时，如果场景中有 formatInput 角色就开始监听；「运行」页签显示端口和连接状态（等待连接、已连接、等待外部程序为某个角色决策）。directInput 与 formatInput 同一时刻到期时分别向界面和外部程序请求，全部提交后才继续。外部程序发 end 时运行结束（同点结束按钮），发 reset 时从初始场景重新运行，发 close 时结束运行并断开。编辑器中点结束、切换地图或关闭项目时，向外部程序发 ended 后断开。连接断开时运行暂停并提示；重新连接的客户端在 start 后收到当前待回复的请求，可以接着运行 |
| P16 | 逐阶段验收 |

## 协议 v1（写入 docs/sim_protocol.md）

### 连接

TCP，UTF-8，每条消息是一个 JSON 对象，以换行结尾。服务端是编辑器或命令行运行器，只监听 127.0.0.1；同时只接受一个客户端。每条消息都有 type 字段。时间是整数单位，每 tick 60 个单位（hello 中给出）。

### 服务端发出

| type | 时机 | 字段 |
| --- | --- | --- |
| hello | 连接后立即 | protocol（"sim-protocol"）、version（1）、units_per_tick（60）、scene（导出格式的完整初始场景）、controlled（formatInput 角色 id，按 Priority 排序） |
| request | 有受控角色到期时 | episode（从 1 开始的回合序号）、time、world、agents。world 含 events（上一条请求以来的全部世界事件），以及 start 要求时才有的 state（完整世界状态）。agents 是到期的受控角色，按 Priority 排序，每项含 character、elapsed、observation |
| observation | 回复 observe | agents：每项含 character、observation |
| ended | 回合结束 | episode、time、reason（"client" 表示外部程序发了 end；"editor" 表示编辑器结束运行） |
| error | 出错 | code、message，以及相关字段（如 character、action） |

### 客户端发出

| type | 时机 | 效果 |
| --- | --- | --- |
| start | 收到 hello 后 | world_state 为 true 或 false。开始第 1 回合，服务端发出第一条 request |
| actions | 有待回复的 request 时 | actions：角色 id → 动作名，必须恰好覆盖该 request 的全部角色。全部合法才一起提交，否则回复 error，request 继续等待 |
| observe | 有待回复的 request 时 | characters：要查询的角色 id。不改变运行状态和事件游标 |
| end | 回合进行中 | 结束当前回合，服务端回复 ended；之后只接受 reset 或 close |
| reset | start 之后任何时候 | 丢弃当前回合，从初始场景开始新回合（episode 加 1），服务端发出新回合的第一条 request |
| close | 任何时候 | 命令行运行器结束回合并退出；编辑器结束运行并断开 |

### 角色观测

| 字段 | 内容 |
| --- | --- |
| time | 当前场景时间（整数单位，见 P1） |
| self | id、faction、position、facing、quota、carried（携带物品 id，按拾取顺序）、last_action（最近一次完成的动作：action、success；失败时附 reason，以及 by 或 target） |
| visible_cells | 当前视野内的格子，按 y、x 排序 |
| seen.characters | 视野内的其他角色：id、faction、position、facing |
| seen.objects | 视野内仍存在的物品：id、position |
| seen.cameras | 视野内仍存在的 camera：id、faction、position、frame（当前帧序号） |
| seen.terrain | 视野内与初始场景不同的地形格：destroyed 与 open，每项为 {terrain, cell}，分别表示被摧毁的格子和已打开的门 |
| actions | Action 栏中的每个动作：name、cost（quota）、enabled；不可用时附 reason（no_target、not_on_jump） |
| events | 上一条请求以来与该角色有关的事件，按发生顺序：action（它自己完成的动作，字段同 last_action）；enter、exit（进入、离开某个检测源的范围，source 为检测源 id） |

动作失败原因：out_of_grid、blocked（附 by）、target_missing（附 target）、destination_blocked（附 by）。

### 世界事件与世界状态

世界事件按执行顺序排列，每项含 time 和 kind：

| kind | 字段 |
| --- | --- |
| action | actor、action、success；按情况附 reason、by、target、cell |
| enter、exit | actor（角色）、source（camera 或 detection） |
| event_trigger | actor（可为空）、source（eventTrigger） |
| event | actor、source（passEvent 或 signalEvent） |
| open | actor、source（被打开的地形） |
| notice | actor、source（noticeCli）、event（signalEvent）、message |
| timer | source（timer） |

世界状态（start 时 world_state 为 true 才附带）：characters（id、position、facing、carried）、objects（id、exists、position）、cameras（id、exists、frame）、terrain（destroyed 与 open，每项为 {terrain, cell}）。

### 错误代码

malformed_json、unknown_type、invalid_message（字段缺失或类型不对）、not_started、not_waiting（当前没有待回复的请求）、missing_actions、unknown_character、invalid_action（附 character、action、reason：not_listed 或 unavailable）、episode_ended、busy。

### 命令行

```sh
godot --headless --no-header --path /absolute/editor -s res://tools/run_sim.gd -- /absolute/project <scene-uid-or-name> [--port 5577]
```

## 范围与行为

### 做

- 3a：core 中按角色的观测模块、协议模块；命令行运行器；`docs/sim_protocol.md`；Python 示例客户端；Quota 固定 1–5 写入格式文档。
- 3b：编辑器运行时接入外部程序；「运行」页签显示连接状态；外部指令控制编辑器中的运行；人机混合；画布图标的重叠摆放。

### 不做

- 在 Python 中实现仿真环境（D9）、多个连接、单进程多环境、直接读导出文件。
- 阵营之间传递的信息、警报箱等新的信号目标。
- 奖励、胜负条件、单步和调速。
- patrolNpc 与 Algorithm 的实现。

## 实现与阶段

### 阶段 3a：内核侧接口与命令行运行器

- 观测模块：放在 core，是纯函数，输入运行内核和角色 id，输出上述观测；每个角色单独记录事件游标，只有向它发出请求时才前移。
- 内核：动作结果和日志补充稳定的代码字段（actor、source、target、reason 等），界面仍显示中文说明；增加由外部决策的控制方式，被协议模块托管时，formatInput 角色进入等待列表，不再自动 wait。
- 协议模块：放在 core，负责消息的解析、校验、序列化（固定键顺序）、批量请求、回合控制与错误回复；不依赖编辑器界面，网络收发可以由宿主（命令行或编辑器）驱动。
- 命令行运行器：`tools/run_sim.gd`，按 P7、P8 读取项目、校验、监听并运行回合。
- 文档与示例：`docs/sim_protocol.md` 写全消息、字段、代码、回合流程、命令行用法和完整示例；README、architecture、development 同步；scene_format 写明 Quota 固定 1–5、每 tick 最多 10 个行动时刻；`tools/sim_client_example.py` 用标准库演示连接、随机选择可用动作、结束和重置。

### 阶段 3b：编辑器接入与图标摆放

- 编辑器运行按 P15 接入协议模块：Run 菜单增加端口设置；「运行」页签显示端口与连接状态；外部指令与编辑器的运行、暂停、结束联动。
- 画布按 P14 摆放同格图标，点选与选中高亮随之调整。

## 验收标准

### 阶段 3a

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC3a.1 | 观测模块按本计划输出各字段：只报告视野内的对象，不含角色自己；地形只报告与初始场景不同的格子；动作可用性与原因代码正确；time 为当前场景时间；events 按发生顺序列出上一条请求以来与该角色有关的事件；observe 查询不改变状态，也不前移事件游标 | 新的观测套件 |
| AC3a.2 | 协议按本计划工作：hello、start、request、actions、observe、end、reset、close、ended、error 的字段正确；同一时刻到期的受控角色合并为一条 request，按 Priority 排序；elapsed、episode、time 正确；世界事件覆盖全部种类并按执行顺序排列；world_state 为 true 时附带完整世界状态 | GDScript 客户端端到端测试 |
| AC3a.3 | 每种错误代码都有对应的触发场景并按规格回复；出错后 request 继续等待，不会部分提交；已有连接时新的连接收到 busy 后被关闭 | 端到端测试 |
| AC3a.4 | 同一时刻的冲突按 P2 处理：失败的角色在下一条观测中看到 blocked 和挡住它的对象，耗时照样消耗，不产生 error | 端到端测试 |
| AC3a.5 | end 之后只接受 reset 或 close；reset 开始新回合，episode 加 1；close 后命令行运行器退出 | 端到端测试 |
| AC3a.6 | 同样的场景和动作序列，两次运行的消息记录逐字节相同；reset 后的新回合用同样的动作得到与第 1 回合相同的记录 | 端到端测试 |
| AC3a.7 | 命令行运行器按 P7、P8 工作：参数错误、地图不存在或有错误、没有 formatInput 角色、端口被占用时以非零码退出并说明原因；就绪后打印就绪信息；不限速；收到 close 或断开连接后退出；只监听 127.0.0.1 | 命令行测试；执行汇报附手工运行 Python 示例客户端的记录 |
| AC3a.8 | `docs/sim_protocol.md` 完整写明协议，示例与实现一致；README、architecture、development 同步；scene_format 写明 Quota 固定 1–5；Python 示例客户端可以连接命令行运行器完成一个回合并重置 | 文档审查与链接检查；执行汇报附运行记录 |
| AC3a.9 | 新增套件登记 verify.sh；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |

### 阶段 3b

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC3b.1 | 编辑器运行有 formatInput 角色的场景时开始监听，端口取自 Run 菜单的设置（默认 5577），只监听 127.0.0.1；「运行」页签显示端口和连接状态；请求和回复与命令行一致 | 界面套件，进程内客户端 |
| AC3b.2 | directInput 与 formatInput 同一时刻到期时，界面和外部程序都被请求，全部提交后才继续；没有待输入时仍按每秒 4 tick 推进 | 界面套件 |
| AC3b.3 | 外部程序的 end、reset、close 分别结束运行、重新开始运行、结束并断开；编辑器中结束运行、切换地图、关闭项目时外部程序收到 ended；断开连接时运行暂停并提示，重新连接后可以接着运行 | 界面套件 |
| AC3b.4 | 同格图标按 P14 摆放：角色与物品同格时角色在左上并画在最上层、物品在右下；三个、四个、更多图标时的位置和剩余数量正确；点击小图标选中对应对象；编辑、运行和放置预览中都生效 | native 像素与真实点击 |
| AC3b.5 | 协议文档、README 与开发文档补充编辑器接入的说明；新增或修改的套件登记 verify.sh；`./tools/verify.sh --native` 全部通过 | 文档审查；汇报附检查数 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 3a 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收：阶段 3a 验收通过后，由用户下达阶段 3b 执行指令。协议字段、代码或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`。执行汇报逐项对应 AC 编号。
- 风险：
  - 协议是对外契约，字段名、代码和顺序一旦给外部程序使用就不宜改动；文档必须与实现一致，用逐字节相同的消息记录做回归。
  - Godot 的网络收发需要轮询：命令行在等待时不能空转占满 CPU，编辑器中不能阻塞界面。
  - 3b 中要同时等待界面输入和外部程序，还要处理暂停、结束、重置、断开、重连之间的切换，需要用真实输入覆盖各种顺序。
  - 图标摆放改动会影响 camera、jump、物品、角色的绘制和点选，现有像素测试需要相应更新。
