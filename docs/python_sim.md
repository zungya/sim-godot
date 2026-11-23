# Python 原生仿真 pysim

[文档导航](README.md) · [场景格式](scene_format.md#外部读取与校验) · [协议 v5](sim_protocol.md) · [开发与验证](development.md)

pysim 在 Python 进程内读取编辑器导出的 sim-scene 8 文件，使用与 Godot 命令行相同的 sim-protocol 5 消息。核心仅依赖 Python 标准库，不启动 Godot、不写项目、不计算奖励。Python 内核不依赖 Godot；`pysim connect` 让它像 Godot 运行器一样接入面板。节点 / 项目版本为 9；每 tick 60 整数单位。

当前完成阶段 1–3：严格加载校验、完整调度与标准动作、占位、视野、检测、事件、定时规则、开门、拾取、摧毁、jump、行为树、none / capture / fps 规则、观测与消息接口。directInput 在 Python 中原地 wait，formatInput 由调用方决策，behaviorTree 自动行动；至少要有一个 formatInput 才能建立会话。可选 pysim.rl 提供张量编码、批量环境、奖励回调和训练示例；核心仍只依赖标准库。

## 安装与命令行

需要 uv；仓库固定 Python 3.12，包 requires-python >=3.12。uv.lock 包含开发依赖 pytest；核心没有第三方运行依赖。pysim/.gdignore 阻止 Godot 扫描 Python 虚拟环境和缓存。pytest 找到 Godot 后会先自动执行资源导入，再生成对拍场景；干净检出可直接运行，导入失败会显示原因。

```sh
uv sync --project pysim --locked
uv run --project pysim python -m pysim check /absolute/scene.simscene.json
uv run --project pysim python -m pysim run /absolute/scene.simscene.json --steps 10 --seed 0
```

check 校验并概括场景，不建立会话。run 按 seed 随机选择每个待决策角色的可用动作，策略与 tools/sim_client_example.py 相同；达到指定批次数后 end；全部外部角色提前出局时直接使用 ended，再 close。--steps 必须为正整数。错误以非零码退出，包含稳定代码和 JSON 路径。

从编辑器使用 Mod+E 导出有效内存场景；也可以从磁盘项目导出：

```sh
godot --headless --no-header --path /absolute/sim-front -s res://tools/export_scene.gd -- /absolute/project scene-uid /absolute/scene.simscene.json
```

其他 Python 工程可使用 `uv add --editable /absolute/sim-front/pysim`。pysim 只读取导出文件，不读取编辑器项目目录；进程内接口、`pysim connect` 与面板启动的 pysim 共用 Session。

`uv run --project pysim python -m pysim connect /absolute/scene.simscene.json [--port 5577]` 作为仿真进程接入面板：先发送 hello，收到面板的接入结果后在 stdout 打印就绪行；无法连接、收到 busy 或文件错误时 stdout 为空、非零退出，接入后链路关闭时以 0 退出。它只是包在 Session 外的 TCP 传输。

## 两条使用路径

- **面板路径（交互、调试、经 TCP 的训练脚本）：** 仿真进程（编辑器宿主、Godot 命令行运行器、`python -m pysim connect`）主动接入面板的仿真端口，外部程序连接面板的外部程序端口；面板记录全部收发，可以人工回答请求。下节说明。
- **批量训练路径：** 训练代码在自己的进程内直接使用 `Session` 或 [pysim.rl 批量环境](#pytorch-适配与批量环境)，不启动面板，不增加网络、记录或转发开销。Session、内核、观测与 rl 代码与面板无关，行为和性能不因面板改变。

## 面板中间件

`pysim.gateway` 是外部程序与仿真进程唯一的交汇点：两者都只与面板交互，彼此不直接连接，面板也不区分仿真进程是 Godot 还是 pysim。仅依赖 Python 标准库，页面资源随 Python 包发布。

```sh
uv run --project pysim python -m pysim.gateway [--sim-port 5577] [--listen 5578] [--panel 8765] [--mode manual|external] [--record /absolute/session.jsonl] [--config /absolute/gateway.json]
# 仿真进程任选其一接入：编辑器点「运行」、Godot 命令行运行器或 pysim
godot --headless --no-header --path /absolute/sim-front -s res://tools/run_sim.gd -- /absolute/project <scene-uid-or-name> --connect 5577
uv run --project pysim python -m pysim connect /absolute/scene.simscene.json --port 5577
python3 tools/sim_client_example.py --port 5578 --steps 10
```

面板只在 127.0.0.1 监听：仿真端口默认 5577，外部程序端口取面板设置（缺省为 5578，可用 `--listen` 覆盖本次运行），网页默认 `http://127.0.0.1:8765/`，端口参数为 1–65535。启动成功 stdout 只打印一行 JSON：`{"type":"ready","host":"127.0.0.1","sim_port":…,"port":…,"panel":"http://127.0.0.1:…/","mode":"manual"}`。任一端口监听失败时，stderr 写明 `127.0.0.1:端口` 与用途（仿真端口、外部程序端口或面板端口）及系统原因；记录文件打不开时写明文件路径；均以非零码退出且 stdout 为空。原来的 `--godot`、`--scene` 参数、Python 来源与来源切换已删除。

**外部程序端口。** 在「外部程序」卡片填写 1–65535 的整数并点「应用端口」。外部程序断开时可以修改，生效后供下一次连接使用，重启面板沿用已保存的值。面板先绑定新端口，再关闭旧监听并保存。绑定失败时显示系统原因，继续使用原端口。保存失败时新端口本次生效，卡片显示「未保存」及原因。应用当前端口不写文件。

`--config` 指定设置文件，默认 `~/.config/sim-front/gateway.json`，内容示例为 `{"external_port":5578}`。文件不存在或省略端口时使用 5578。顶层不是对象或端口无效时也使用 5578，未登记的键会报告并忽略，合法端口照用。问题同时显示在 stderr 和面板。应用新端口时只更新 `external_port` 并保留其他键，顶层不是对象时写入新对象。无法解析的文件保留原样，先修复或删除文件，再应用新端口保存。保存时自动创建目录并原子替换文件。`--listen` 启动时覆盖设置，在面板应用新的端口仍会保存。保存的端口被占用时，结束占用进程，或以 `--listen` 指定空闲端口启动，再从面板改回。由编辑器启动失败时，可在 Output 查看端口与用途。

内部链路、接入结果与两种仿真进程的统一行为见[协议 · 连接方式](sim_protocol.md#连接方式)。面板一次只接一个仿真进程（多余的收到 link busy 后关闭）和一个外部程序（多余的收到 busy 后关闭）。外部程序一连上就收到面板保存的 hello；还没有仿真接入时，等接入后再发。外部程序只关闭写方向（半关闭）也算断开：面板随即关闭这条连接，之后的内核输出不再转发；需要 close / end 回复的程序应保持连接，读到回复（close 时读到 EOF）后再关闭，见[协议 · 外部程序与面板](sim_protocol.md#外部程序与面板)。

**模式：** 「人工输入」（默认，`--mode external` 可在启动时改）与「外部程序」，在网页上随时切换，切换写入记录。人工输入模式下，外部程序发来的消息只记录为「未转发」，待回复的 request 生成表单；外部程序模式下，外部消息原样转给内核（一次读到的多行一起转发，保持内核先全部接收再推进的节奏），切换之后到达的内核输出转发给外部程序，切换时不补发。会话已开始后外部程序再发 start，面板吸收：不转发也不回复，标为「已吸收」，它的 world_state 不生效。完整对照表见[协议 · 外部程序与面板](sim_protocol.md#外部程序与面板)。

**手动转发。** 先切到「外部程序」模式并连接外部程序，在实时记录选中当前仿真接入的内核消息，在详情点「转发给外部程序」。需要把一局从人工输入交给外部程序时，选「当前待回复」的 request 即可。该请求超出时间线窗口时，可以用时间线上方的按钮选中。转发已过期的 request 时会询问确认。外部程序的回复会作用于内核当前待回复的请求（actions 不带请求编号）。之后的内核输出照常自动转发。

**预检。** 面板在送往内核的外部消息旁显示「预计被拒」、错误代码与原因，只在能确定内核会回错时标注。面板照常原样转发，由内核裁决。请求在途、已回复等待推进或宿主可能在回合结束时关闭链路，都可能让状态相关错误无法判定；编辑器暂停时也可能直接拒绝动作。具体规则见 [协议 · 外部程序与面板](sim_protocol.md#外部程序与面板)。

**控制与人工输入：** 状态区显示仿真接入、会话（回合、tick）、模式和外部程序；会话开始后始终显示实际使用的 world_state（被吸收的 start 不改变它），有待回复的 request 时在其后显示等待回复的角色。「开始」带「附带世界状态（world_state）」选项，默认勾选，已接入且未开始时可用；「结束」在回合进行中、「重置」在已开始（含回合已结束）、「关闭」在已接入时可用，两种模式下都能用，结果由内核按协议裁决。面板不做暂停，不远程触发编辑器「运行」，也不提供手写原始 JSON 发送。人工表单列出每个角色的可用动作，不可用的显示原因；提交前检查恰好覆盖当前 request 的全部角色且只选可用动作，内核拒绝时显示原因并可重新提交。外部程序模式下不能人工提交；切回人工输入后，已转发但还没回复的 request 可以人工回答。状态、表单内容和按钮可用性都由 Python 计算，网页只负责显示和提交。

**启动 pysim：** 用网页的文件选择框选导出文件，内容上传到面板（浏览器拿不到本地路径）。面板严格校验（与 `load_scene` 和 Session 相同，含 NO_CONTROLLED），通过后保存为临时副本，用面板自身的 Python 解释器运行 `python -m pysim connect <副本> --port <仿真端口>`；校验失败按代码、路径、原因显示，不启动。已有仿真接入或上次启动的进程仍在运行时拒绝。进程退出时显示退出码与 stderr；面板退出时结束它并删除临时副本。

**编辑器：** 编辑器的「监控面板」按钮和「运行」时的自动启动都只传 `--sim-port <仿真端口>`，网页端口用默认值，外部程序端口读取面板设置。编辑器运行 `<uv 路径> run --project <编辑器仓库>/pysim python -m pysim.gateway --sim-port <仿真端口>`，读取就绪行后用系统浏览器打开其中的 `panel` 地址。已启动时再点只重新打开浏览器，每个编辑器最多一个由它启动的面板。Run →「停止监控面板」、关闭项目和退出编辑器都向 uv 发送 SIGTERM，uv 转给 Python 进程后以 0 退出并释放全部端口；直接 SIGKILL uv 会留下仍在监听的 Python 子进程，因此不使用。编辑器崩溃时无法停止，需手动结束残留进程。

面板也可用 `http://localhost:面板端口/` 打开；POST 接受本面板端口的 localhost 与 127.0.0.1 Origin，其他 Origin 拒绝，不带 Origin 的本地请求行为不变。接口：`/api/state`、`/api/events`、`/api/record`（GET），`/api/mode`、`/api/control`、`/api/actions`、`/api/transfer`、`/api/port`、`/api/pysim`、`/api/replay`（POST）。

面板提供消息时间线（时间、来源、转发状态、类型、摘要、完整 JSON），按来源（仿真 → 面板、外部 → 面板、面板 → 仿真、人工 → 仿真、面板 → 外部、面板事件）、转发状态、类型筛选，搜索与自动滚动；角色最新观测与送达内核的动作（标明人工或外部程序）；世界事件；按通道分表的对外信号。通道名与列顺序取自 hello.scene 的实例声明，空字段通道同样显示，角色 / 规则等名称由 Python 映射稳定 id。error、无法解析的行、意外断开、被拒的接入高亮；会话选择可查看先前的仿真接入。打开离线文件只替换显示，实时转发与控制继续在后台进行；「返回实时」恢复实时记录。回放用于离线浏览，不向内核重新发送消息。

时间线最多显示最近 2,000 条符合筛选的记录，计数为「显示 / 匹配 / 共」；离线筛选与搜索仍覆盖文件中的全部记录。点选消息直接更新详情，隐藏页签在切换时刷新。离线「保存当前记录」直接下载浏览器持有的原文件，保留原始字节、空白与行尾；`/api/replay` 只返回投影，不回传原文。

实时事件流先用 100 ms 短窗口聚合新增记录：不足 16 条时立即推送，达到突发门槛时等到上次发送后约 1 秒再合批；普通每秒数条消息不会固定等待 1 秒。推送包含新增记录、会话变化和变化后的面板状态，角色只更新变化的观测，动作、事件和信号表只追加新行并裁剪旧行；`/api/state` 仍返回完整状态。初次订阅 / 重连重建会话投影，游标落后于内存窗口时重置最近记录，页面合并后与完整状态一致。浏览器自动使用协商的 gzip 流式压缩，不支持 gzip 的读取方仍可使用普通事件流。

### 记录文件

会话按「一次仿真接入」组织。内存时间线保留最近 2,000 条记录，展示还保留各会话的最新观测、最近 200 条送达的动作、500 个世界事件及每通道 200 个信号。失去时间线记录的已断开会话会被释放，活动会话保留。「保存当前记录」下载这些当前内容：除最近时间线外，还包含还原当前展示所需的真实 hello / 观测 / 动作 / 事件原始记录，不合成协议消息。`--record` 在后台持续追加完整 JSONL 并逐条 flush，已有文件不覆盖；面板是否打开、处理速度或记录写盘都不阻塞转发。记录 IO 失败以 RECORD_IO 显示并写 stderr，转发继续。

每行 format 为 `sim-gateway-record`，version=2，UTF-8 JSON；只接受版本 2，版本 1 等其他版本明确拒绝，不做迁移。浏览器打开文件的上限为 64 MiB，记录错误显示行号与原因，保留当前视图。共用字段：

| 字段 | 含义 |
| --- | --- |
| seq | 本次面板进程内递增序号；追加启动后可重新从 1 开始 |
| timestamp | 捕获时的 UTC ISO 8601 时间，微秒精度 |
| session | 本次启动随机前缀 + 序号，标识一次仿真接入；没有仿真接入时的面板事件为空 |
| kind | line，或事件：ready、sim_attached、sim_rejected、sim_detached、external_connected、external_rejected、external_disconnected、hello_sent、mode_changed、pysim_started、pysim_exited、pysim_rejected、io_error、record_error、port_changed、port_saved、port_bind_error、port_save_error、config_warning |

line 另外包含 origin（kernel 为仿真 → 面板，external 为外部 → 面板，panel 为面板控制 → 仿真，manual 为人工提交 → 仿真，transfer 为面板手动转发 → 外部）、status（forwarded 已转发、unforwarded 未转发、absorbed 已吸收、sent 已发送）、raw_b64 和 partial。raw_b64 是精确原始字节的标准 Base64，包含原始 LF / CRLF；无效 UTF-8 也无损保存。断开时剩余的非整行以 partial=true 保留，其余为 false。事件包含 message，按适用情况给出 mode、external、sim、file、code、path 与端口。link 行不进入记录。文件不保存派生界面数据，打开时由同一 Python 投影重新解析、映射名称与构造信号表。

阶段 1 写出的 v2 文件仍可回放。新增的完整内核行带面板内的 `kernel_line`，用于识别当前请求。手动转发行记录 `source_seq`、转发时的 `mark`（`pending`、`expired` 或空字符串）、`confirmed`、目标 `external` 与发送的 `raw_b64`。转发且预计被拒绝的外部消息带 `preflight`，其中有 `code` 和 `message`，离线和实时显示相同。端口和设置事件记录适用的端口、诊断与说明。

## 进程内消息接口

```python
from pysim import Session, load_scene

session = Session(load_scene("scene.simscene.json"))
hello = session.hello()
request = session.start(world_state=True, seed=7)[0]
for _ in range(10):
    if request["type"] == "ended":
        break
    choices = {agent["character"]: "wait" for agent in request["agents"]}
    request = session.actions(choices)[0]
ended = session.end()[0] if request["type"] == "request" else request
session.close()
```

hello 返回单个字典；start、actions、observe、end、reset、close 返回消息字典列表。成功 actions 不另发确认，由便捷接口直接推进到下一次请求；出错返回 error，保持原待决策批次。错误顺序、中文 message、字段顺序、事件游标和观测权限遵守命令行协议。reset 保留 world_state 选择并增加 episode，完整重建内核和游标；close 后忽略后续输入。

两个通用接口包含同一宿主推进步骤：

- `exchange(message: dict) -> list[dict]`：字典消息。
- `exchange_line(line: str | bytes) -> list[str]`：UTF-8 JSON 行消息，返回含末尾 LF 的消息行，可直接与 TCP 客户端记录比较。无效 UTF-8 和 JSON 同样返回协议 error。

行接口每次接收一条物理行，末尾 LF 可省略；有 LF 时先去掉这一个行终止符，保留 CRLF 中的 CR。随后复现 SimulationServer 的既有解码顺序：先校验整行 UTF-8（包括 NUL 后的字节），去掉一个行首 BOM，再在第一个原始 NUL 处截断，最后严格解析 JSON；str 输入执行相同规则，无效代理项视为无效 UTF-8。因此 `{"type":"end"}` 后的 NUL 和尾随内容会被忽略，字符串内部的原始 NUL 则截断成不完整 JSON。文件加载 parse_scene / load_scene 不使用这层传输解码，仍拒绝原始 NUL 和行首 BOM。

需要复现一轮接收多个客户端消息的宿主时，使用 `receive(message)` 或 `receive_line(line)`，接收阶段不自动推进，然后统一调用 `advance()`。例如先 receive 有效 actions，再 receive observe，会收到 not_waiting；随后 advance 才生成下一条 request。这与 Godot 一次 TCP 收取中的批量消息一致。一次调用只提供一个 JSON 值，不能把多条行拼成一个输入值。

`Scene(data)` 在字典边界执行完整校验；`parse_scene(text_or_bytes)` 解析文本，`load_scene(path)` 读取文件。Scene.export、hello、观测及消息均返回独立快照，不与输入数据或内核共享可变容器。不要直接修改 Session 的内核运行状态。

Session 的 `start(world_state=True, seed=7)` 和 `reset(seed=7)` 可指定回合种子。
不传时使用新回合号，两者遵循协议 v5 的 0–2147483647 范围。
相同场景、种子和输入给出相同的游走轨迹。随机数状态不改变观测结构。

## 行为树与交互规则

每个 behaviorTree 角色持有独立的节点状态、运行路径、路线游标、冷却、last_enemy 记忆和地图知识；共享同一棵树也不共享运行状态。local 只更新当前可见地形，map 从开局地形开始且只更新可见变化，global 从世界地形变化重建。评估器只读取角色观测与允许的静态资料。寻路按 up / down / left / right 的固定顺序处理可执行方向，普通目标无路时忽略临时占位再找路。游走的回区搜索始终避开已知占位，区域内按 SplitMix64 取数。完整节点契约见[行为树](behavior_tree.md)。

capture 在移动或 jump 完成后检查尝试到达的格子，即使动作被占位阻挡也可能抓捕，立即取消出局者动作、掉落携带物并更新检测。fps 共享 attack，以真实视野选最近敌人，等距按文档顺序；提交锁定目标，完成时只检查目标是否仍在场。当前时刻的全部动作结算后按 Priority 统一处理 health 为 0 的角色，允许同刻互相击倒；首次致命攻击者保留。health 按协议固定顺序出现在 self / seen / global / world 字段中。详见[交互规则](interaction_rules.md)。

全部 formatInput 角色出局时，Session 在该时刻结算结束后直接返回 reason=eliminated 的 ended，包含尚未发送的世界事件以及可选 state；不会发送空 request。仍在等待的会话 observe 已出局角色返回 eliminated。reset 清空规则 health / 致命来源、出局、掉落、行为树状态与观测游标，重新发送开局请求。

## 严格加载、编码与错误

加载按[外部读取与校验](scene_format.md#外部读取与校验)检查七个顶层字段、UUID v4、节点身份 / parent、名称、sim / requires 属性集合、全部 kind 与范围、引用 / payload、数量 / unique、格子边界 / 重复 / 排序、路线、行为树结构及跨节点占位。导出必须包含必要字段。标有 `omit_default` 的游走字段和 `faction_sharing` 缺省时使用登记默认值。未经选用的 terrain 条件属性也不能混入。全 32 位掩码保留。对象与数组顺序保留，动作按标准顺序规范化。

JSON 拒绝注释、尾随逗号、解码后重复键、非标准数字、未转义控制字符、无效 UTF-8 / Unicode 代理项、超过 64 层嵌套及值后多余内容；区分整数和浮点记号，整数保持 int64。数值属性有限且绝对值不超过 1e15，并受 schema 更严格的范围约束。名称长度按码位计，空白判断裁剪 U+0000–U+0020；custom_properties 的 key 首尾空白与 Godot 的 PCRE2 UCP 相同，固定为 26 个字符：U+0009–U+000D、U+0020、U+0085、U+00A0、U+1680、U+180E、U+2000–U+200A、U+2028、U+2029、U+202F、U+205F、U+3000。这里包含 Python 当前 Unicode 空白分类不含的 U+180E。

编码在输出边界检查 64 位整数、支持的 JSON 类型和 Unicode 代理项，然后使用标准库 json 的 C 编码器，保留插入顺序、Unicode 与紧凑分隔符；标准控制字符使用 `\b \f \n \r \t`，其余用小写 `\u00xx`。仅含浮点时再识别字符串以外的数字记号，使用与 Godot 4.7 相同的 Grisu2 数字和科学计数阈值，例如 `1e+15`、`1e-05`，负零输出 `0.0`；看起来像数字的字符串保持原样。算法来源与许可证在 [第三方说明](../pysim/THIRD_PARTY_NOTICES)。严格解析器和拒绝条件不变。

Godot 4.7 的既有字符串解码把合法转义 `\u0000` 映射为 U+FFFD（�），pysim 为保持协议逐字节一致而复现这一点；严格 JSON 文件读取仍拒绝原始未转义 NUL，行接口则先经过上文的传输解码。编码器对 Python 字符串中的 NUL 输出标准 `\u0000`；读回时遵循上述 Godot 字符串行为。其他 ASCII 控制字符可往返，名称和信号字段的 CR / LF 仍按名称规则拒绝。这不是新增的 Godot 解析修订。

SceneError 含 code、path、message。主要代码如下：

| 代码 | 含义 |
| --- | --- |
| SCENE_IO / JSON_SYNTAX | 文件读取或严格 JSON 失败，语法错误另含行号 |
| UPDATE_REQUIRED | 未认识的版本、类型或字段，明确提示「pysim 需要更新」 |
| MISSING_PROPERTY / PROPERTY_TYPE / PROPERTY_RANGE | 必需字段、类型或范围不符合 |
| SCENE_UID / NODE_IDENTITY / RESERVED_ID / DUPLICATE_ID / NODE_PARENT | 场景或节点身份错误 |
| DUPLICATE_NAME / UNIQUE_VALUE / NODE_COUNT | 名称、唯一值或数量限制 |
| GRID_LIMIT / CELL_RANGE / CELLS_ORDER | 网格总量、坐标边界或集合排序 |
| NODE_REFERENCE / REQUIRED_REFERENCE / OCCUPANCY_OVERLAP | 引用或跨节点占位错误 |
| NO_CONTROLLED | 有效场景没有 formatInput 角色，不能建立外部会话 |

外部读取的一般兼容策略允许忽略同版本新增字段；pysim 采用用户指定的严格策略，遇到未知字段也拒绝，防止漏掉新模拟语义。

## 验证与逐字节对拍

```sh
uv run --project pysim --locked pytest
./tools/verify.sh pysim
./tools/verify.sh --native
PYSIM_PARITY_CASES=180 ./tools/verify.sh pysim
```

默认 120 个随机会话，另有 35 个定点场景，每份含两个回合；PYSIM_PARITY_CASES 只能设为不少于 120 的整数。单独运行 pytest 找不到 Godot 时，对拍标为跳过并说明原因；verify.sh 明确要求 Godot、uv 和 Node.js，缺少时直接失败。Node.js 路径可用 SIM_FRONT_NODE 指定；单独 pytest 找不到它时仅跳过网页格式化 / 搜索测试并显示原因。可用 SIM_FRONT_GODOT 指定可执行文件，规则与 Godot 验证相同。扩大规模或慢环境可调 SIM_FRONT_PYSIM_TIMEOUT（Python 套件默认 600 秒）；Godot 其他套件仍使用 SIM_FRONT_TIMEOUT（默认 120 秒）。torch 测试单独按下文命令运行，不进入默认验证。

Godot 端 [generate.gd](../tests/pysim_parity/generate.gd) 经事务创建有效场景，保存真实项目，再导出场景。随机场景包含 3–7 个随机位置的角色，改变地形格子、camera / 物品 / jump 数量及帧；none / capture / fps 默认各 40 份，每份至少一个 behaviorTree 角色。覆盖四个模板与随机树、三种观测等级、loop / pingpong 路线、混合控制方式、Quota 1–5、分数时刻、地形 / 门、检测、事件 / 定时规则、触发、拾取 / 摧毁 / jump / attack、Unicode / 控制字符及 cell_m 边界。九个规则定点逐字节覆盖所有时机 / 条件 / 动作、重复时机只执行一次、文档 / Priority 顺序、多个 every 间隔与次数上限、关门成功 / 冲突 / 无变化、capture / fps 出局前携带、区域开局进入与出局离开，以及多通道、空 / 多字段和中文 / emoji / 控制字符的对外信号。定点场景验证同时抢格、拾取抢同一目标、目标先被摧毁、跳跃终点被占、越界、切帧 / 定时规则、视野角落、跳过不可拾取物品，以及同格 camera → object → terrain 的摧毁优先级。阶段 2 另加同刻互相击倒、一步多抓、逃方撞捕方、掉落后重拾 / 摧毁并再次触发、分数时刻自动结束、视野外锁定攻击、攻击目标先出局、jump / 阻挡抓捕、等距目标的文档顺序、首次致命攻击者与 Priority、记忆和 pingpong 巡逻；另有逃方进入多个捕方同格时只被文档顺序首个捕方抓捕，以及 fps 同刻多人出局 / 掉落全部完成后才执行检测退出与触发链。定点测试断言关键事件，完整运行再检查随机规则占比、实际模板 / 节点 / 观测覆盖和几何变化统计。

另外使用实际 Godot BehaviorRuntime 产生 115 条各 20 次决策的轨迹，逐字节比较动作、运行路径与记忆，覆盖全部 17 种节点、超时 / 冷却 / 中断、同次重试、地图知识和四个模板。timeout 边界轨迹在 119 单位时仍 wait，恰好到 120 单位时改选 right，直接检验到期中断。

对拍分两类。**内部链路对拍：** 测试夹具扮演面板，在两个端口分别接入真实 tools/run_sim.gd（`--connect`）和 `python -m pysim connect`，先核对两者的 hello 与就绪行，再把同一串 JSON 行写给两个仿真进程，从 hello 开始逐字节比较两者的全部服务端字节，并与进程内 Session 一致。还覆盖命令行中可达的协议错误（包含 eliminated；busy 属于面板）、不推进的批量接收、observe 非受控角色、end / reset / close 和多回合。**经面板对拍：** 面板以外部程序模式运行，分别接入两种仿真进程，同一个外部程序脚本（20 个随机 + 35 个定点，各两个回合，含分片、无效行与批量）经面板收到的全部字节与 Session 逐字节一致，也就与内部链路对拍的结果一致；同时检查多余的外部程序和仿真进程被拒，以及仓库示例客户端只改端口就能跑完两回合。结果另写 `.godot/pysim-gateway-parity/summary.json`。文档的完整协议示例逐字节检查；schema.json 与 dump_schema.gd 的副本逐字节比对；导出 / 协议版本号和浮点位模式也单独核对。

规则类型另核对 pysim.logic.IMPLEMENTED_TYPES 与 schema.logic 逐类相等；只更新 schema、尚未实现语义的类型在加载时以 UPDATE_REQUIRED 拒绝，提示「pysim 需要更新」，路径到该行的 type。完整对拍的覆盖要求从 schema 推导：每种时机实际出现在 rule.cause，每种条件实际完成判定，每种动作实际调用执行钩子；仅在场景中出现的行不算运行覆盖。统计写入 logic_causes、logic_conditions、logic_actions。信号对拍逐个检查事件 name 与通道名称、key 序列与实例声明，并汇总 signal_features / signal_field_counts；完整运行要求空 / 多字段、多通道、同一规则多目标及中文 / emoji / 控制字符实际覆盖。

互操作测试通过编辑器的 Mod+E 和导出对话框生成文件，再用 export_scene.gd 导出同一项目，核对两份文件字节并由 pysim 加载；编辑器导出还会实际建立会话，运行 check / run 命令。

临时项目在 `.godot/pysim-parity/` 创建并清理；每个成功会话的统计在 results/。失败时 failures/case-<seed>/ 保存两边记录、第一处字节差异及复现项目。任何对拍差异都会使测试失败。

## 传输性能记录（2026-11-12）

[benchmark_transport.py](../pysim/examples/benchmark_transport.py) 只依赖标准库，不导入 torch。它生成并核对已提交的 key-door 与 fps 示例，使用 seed=0 的随机合法动作、world_state=true；每套先预热 120 次决策，再计时 1,200 次，重复 3 次取中位数。回合自然结束后 reset，达到 60 tick 后 end / reset；这些往返计入用时。排除进程启动、资源导入、项目生成和预热。并行路径由一个客户端进程中的 K 个线程驱动，吞吐按全部线程完成的总墙钟计算。

2026-11-12 同机优化前后实测：Apple M5（10 核）、macOS 26.5 arm64、Python 3.12.13、Godot 4.7.2。测量时没有并发训练或 verify.sh，常驻应用处于低负载。优化前基线为 `2c6f88e`；改动仅为运行器等待、pysim 编码和面板按需格式化，没有改变协议、观测、仿真或 pysim.rl。

| 路径 | key-door 优化前 | key-door 优化后 | fps 优化前 | fps 优化后 |
| --- | ---: | ---: | ---: | ---: |
| pysim 直连基准夹具 | 3,326.5 | 6,482.7 | 4,016.3 | 6,473.9 |
| pysim 经面板 ×1 | 1,939.4 | 3,635.0 | 2,172.3 | 3,547.3 |
| Godot 运行器直连基准夹具 | 140.2 | 2,921.4 | 125.0 | 3,140.8 |
| Godot 运行器经面板 ×1 | 140.0 | 1,973.9 | 124.9 | 2,000.1 |
| pysim 经面板 ×4，合计 | 6,356.7 | 10,452.5 | 6,924.4 | 10,124.6 |
| pysim 经面板 ×8，合计 | 8,599.3 | 13,674.0 | 9,368.5 | 13,337.1 |

单位为动作决策批次/秒，两份示例每批均只有一个外部角色。所有路径、重复次数及优化前后的全部服务端消息 SHA-256 相同。以上是传输往返，包含客户端标准库 JSON 解析与随机动作选择，没有策略网络；不能直接当作训练吞吐。较大场景、慢客户端和记录写盘会改变结果。

本次历史测量中，Godot 连接并等待下一条动作时，ps 累积 CPU 时间差测得 10.16 秒内消耗 0.25 CPU 秒，平均为单核的 2.46%（优化前 1.67%）。当时的运行器在近期有流量时使用 20 µs 等待，空闲 10 ms 后退回 2 ms；编辑器的每秒 4 tick 节奏不变。

复跑上述配置：

```sh
uv run --project pysim --locked python pysim/examples/benchmark_transport.py --steps 1200 --warmup 120 --repeats 3 --seed 0 --idle-seconds 10 --output .godot/transport-perf/benchmark.json
```

工具默认计时 3,000 次、预热 200 次。stdout 为完整 JSON，stderr 为逐路径进度；输出文件含每次样本、消息摘要、机器版本和空闲 CPU 采样。使用空闲 loopback 端口与临时面板配置，保留 HOME 等原环境，正常退出或异常均回收所属进程。基准应与 verify.sh、训练分开运行。直连仅用于拆分传输开销，由夹具扮演面板；外部程序仍只经面板接入，不新增产品模式。

面板逐行投影只保存紧凑 JSON，选中详情后才生成缩进文本；网页不重新解析数字，保留 64 位整数、浮点拼写和键顺序。搜索流式匹配原有缩进形式，仍可搜索含空白或跨行的原有子串，不常驻完整缩进文本。原始记录、回放、预检、转发和内存条数限制不变。

### 退避复测（2026-11-13）

同一台空闲 Apple M5（10 核）、macOS 26.5 arm64、Python 3.12.13、Godot 4.7.2；没有并行训练、verify.sh 或其他测试，常驻应用保持低负载。基线 b605e43 与本轮实现按「基线、当前」交替各 3 次，取中位数。使用默认 seed=0、world_state=true、预热 200 次、计时 3,000 次；每次 `--repeats 1`，两种场景的全部服务端 SHA-256 在各路径、各轮和两版本间一致。以下只复测 Godot 路径；上方 2026-11-12 的 pysim 和历史数据保留。

| Godot 路径 | b605e43 决策/秒 | 当前决策/秒 | 当前 / 基线 |
| --- | ---: | ---: | ---: |
| key-door · 直连夹具 | 2,952.8 | 2,952.2 | 99.98% |
| key-door · 经面板 ×1 | 1,916.4 | 1,891.2 | 98.68% |
| fps · 直连夹具 | 3,187.8 | 3,184.3 | 99.89% |
| fps · 经面板 ×1 | 1,985.3 | 2,018.5 | 101.67% |

当前等待为 `min(2 ms, 20 µs + 连续空闲时长 / 14)`；读入或成功写出（包括部分写入）后重新计时，输出未排空时始终等 20 µs。命令行每个引擎帧最多执行 128 轮空闲轮询，收到输入后返回；等待动作时跳过无事可做的 advance / send。编辑器宿主仍为每秒 4 tick。

慢客户端在每次随机合法动作之前执行固定时长计算（`perf_counter` 计时自旋），而非依赖 OS 对 sleep 的合并定时；CPU 只计 Godot 运行器进程的 ps 累积时间差，不含客户端。场景为 key-door，其余配置相同：

| 客户端计算 | 基线决策/秒 | 当前决策/秒 | 当前 / 基线 | 单核 CPU：基线 → 当前 |
| --- | ---: | ---: | ---: | ---: |
| 1 ms | 735.36 | 704.85 | 95.85% | 34.84% → 25.84% |
| 5 ms | 186.18 | 177.86 | 95.53% | 21.30% → 8.18% |

5 ms 档 CPU 为基线的 38.40%。连接后空闲 10 秒的 CPU 中位数为单核 2.46% → 1.57%。大 hello 由事务生成：100×100 网格、16 层非独占地面与一个 formatInput 角色，合法 hello 共 1,252,629 字节；从接受连接到收齐 LF 的时间（不含 JSON 解析）为 97.86 ms → 95.92 ms，字节和 SHA-256 相同。

可选慢客户端和大消息测量：

```sh
uv run --project pysim --locked python pysim/examples/benchmark_transport.py --godot-only --slow-ms 1 5 --large-hello --output .godot/transport-rl-polish/benchmark.json
```

`--runner-root /absolute/baseline-checkout` 同时选择 Godot 运行器及子进程的 pysim / gateway 源码，保留 HOME 等原环境；客户端和场景生成工具共用当前版本。要复现交替测量，每次加 `--repeats 1`，基线与当前交替各执行 3 次。大 hello 不计入普通动作吞吐；所有临时项目与进程仍自动回收。

## PyTorch 适配与批量环境

可选模块 `pysim.rl` 提供策略张量和批量环境。核心依赖仍为空；只导入 `pysim` 不导入 torch。缺少 torch 时导入 `pysim.rl` 会给出安装命令。核心默认 pytest 与 `verify.sh` 不收集 torch_tests；可选测试需显式运行：

```sh
uv sync --project pysim --extra torch --locked
uv run --project pysim --extra torch --locked pytest pysim/torch_tests
uv run --project pysim --extra torch --locked python pysim/examples/train_fps.py --device cpu
uv run --project pysim --extra torch --locked python pysim/examples/train_fps.py --device mps --output .godot/pysim-rl/training-mps.json
uv run --project pysim --extra torch --locked python pysim/examples/benchmark.py --devices cpu mps
```

本机验证 PyTorch 2.14.1 的 CPU 与 MPS；张量可通过 `device='cuda'` 放到 CUDA，本机没有 CUDA 设备。仿真始终由 CPU 上的独立 Session 推进。设备使用遵循 [PyTorch MPS 文档](https://docs.pytorch.org/docs/2.14/notes/mps.html)。

```python
import torch
from pysim import load_scene
from pysim.rl import BatchEnv

env = BatchEnv(load_scene('pysim/examples/fps.simscene.json'), 16,
               device='cpu', max_time=300, auto_reset=True)
observation = env.observe()  # 构造时已启动 episode 1
for _ in range(20):
    actions = torch.full(observation.needs_action.shape, -1,
                         dtype=torch.int64, device=env.device)
    active = observation.needs_action
    actions[active] = torch.multinomial(
        observation.action_mask[active].float(), 1).squeeze(-1)
    result = env.step(actions)
    observation = result.observation
    # result.rewards 为 [N,A]；result.infos 供奖励、日志或 critic 使用
    # 没有传 reward 时奖励为零
    # infos 包含全局世界信息，策略只使用相应角色的 observation 切片

env.close()
```

N 个环境复制同一个有效 Scene，A 是它的 formatInput 角色数，槽位按 Priority 固定，角色出局不挤占槽位。每张地图建立自己的 BatchEnv。ObservationBatch 字段如下，所有张量位于所选 device：

| 字段 | 形状 / dtype | 含义 |
| --- | --- | --- |
| grid | [N,A,36,H,W] / float32 | y、x 格子通道；每个角色独立编码 |
| features | [N,A,108] / float32 | 自身、公共规则与合法观测的向量特征 |
| action_mask | [N,A,9] / bool | observation.actions 中各动作的 enabled；未列出为 false |
| needs_action | [N,A] / bool | 当前 request 是否要求该角色提交动作 |
| present | [N,A] / bool | 该固定槽位的角色是否仍在场 |
| time、episode | [N] / int64 | 当前仿真整数单位、回合号；60 单位为一 tick |

`step` 接受 int64 [N,A]。需决策槽位必须选 enabled=true 的编号，其余槽位必须为 -1。全部环境输入先检查再推进，错误 dtype / 形状 / 编号、被屏蔽动作或多余提交直接报错，其他环境也不会推进。忙碌但在场的角色仍有观测与可用动作，needs_action=false；不能据 action_mask 单独判断是否可提交。出局槽位的网格、向量与动作掩码全部为零。移动的掩码照协议保持 enabled，不替策略预判越界或阻挡。

| 编号 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ACTIONS | up | down | left | right | wait | pick | destroy | jump | attack |

### 权限与网格通道

ObservationEncoder(scene, actor_id).encode(observation, elapsed=0) 返回单角色的 grid、features、action_mask。只读取网格大小、公共 rule、自身静态属性及该角色观测：local 的初始地图通道为零；map 读取开局非角色地图；global 再读取 observation.global。其他全部角色都不进入初始地图通道。各策略分别处理自己的 [N,A] 切片；拼接其他角色或 infos 中的世界数据属于集中式 critic 的输入。

当观测包含 `faction` 时，共享覆盖格合并进 `visible`，共享角色、物品和摄像头分别合并进 `seen_ally`、`seen_enemy`、`seen_object`、摄像头通道与对应的角色 / 摄像头阻挡通道。fps 的 `seen_health` 仍按格求和，同一角色出现在 `seen` 和 `faction` 时只计一次。策略可见的地形仍来自原有字段。网格通道、特征和动作掩码数量保持原布局，关闭共享的场景编码逐项相同。[协议中的共享观测](sim_protocol.md#阵营共享感知)

通道是固定、有损的策略表示；格子集合用 1 表示存在，多层重合取并集，health 通道为该格其他角色的 health / 初始 health 之和，route_wait 为该格路线停留 tick 之和。字符串、对象 ID、完整事件 payload、camera 帧号和树文本不编码进这些通道；原始消息仍保留。完整通道顺序：

| 索引 | CHANNELS 名称 | 含义 |
| --- | --- | --- |
| 0 | visible | 当前可见格 |
| 1 | self | 自身位置 |
| 2 | seen_ally | 可见友方角色 |
| 3 | seen_enemy | 可见敌方角色 |
| 4 | seen_actor_blocked | 可见角色对自己占位 |
| 5 | seen_health | 可见其他角色 health 比例之和 |
| 6 | seen_object | 可见物品 |
| 7 | seen_ally_camera | 可见友方 camera |
| 8 | seen_enemy_camera | 可见敌方 camera |
| 9 | seen_camera_blocked | 可见 camera 对自己占位 |
| 10 | seen_terrain | 可见地形存在 |
| 11 | seen_terrain_blocked | 可见地形对自己占位 |
| 12 | home | 自身开局位置 |
| 13 | route | 自身路线点存在 |
| 14 | route_wait | 自身路线在该格的 wait tick 之和 |
| 15 | map_terrain | 开局已加载地形 |
| 16 | map_terrain_blocked | 开局地形对自己占位 |
| 17 | map_object | 开局物品 |
| 18 | map_ally_camera | 开局友方 camera |
| 19 | map_enemy_camera | 开局敌方 camera |
| 20 | map_camera_blocked | 开局 camera 对自己占位 |
| 21 | map_ally_detection | 开局友方 detection 格 |
| 22 | map_enemy_detection | 开局敌方 detection 格 |
| 23 | map_jump_start | 开局 jump 起点 |
| 24 | map_jump_end | 开局 jump 终点 |
| 25 | map_area | 开局由逻辑规则引用的 area 格 |
| 26 | global_ally | 全局友方角色 |
| 27 | global_enemy | 全局敌方角色 |
| 28 | global_actor_blocked | 全局角色对自己占位 |
| 29 | global_health | 全局其他角色 health 比例之和 |
| 30 | global_object | 全局现存物品 |
| 31 | global_ally_camera | 全局友方 camera |
| 32 | global_enemy_camera | 全局敌方 camera |
| 33 | global_camera_blocked | 全局 camera 对自己占位 |
| 34 | global_terrain | 全局现存地形 |
| 35 | global_terrain_blocked | 全局地形对自己占位 |

向量特征顺序与归一化如下。规则不是 fps 时 health / has_health 为 0；last_action 为空时 last_success 与全部 last_* 为 0。

| 索引 | 特征 | 值 |
| --- | --- | --- |
| 0–1 | time_ticks、elapsed_ticks | 整数时间 / 60、距自身上次请求的单位 / 60 |
| 2–3 | x、y | 坐标 / max(1, 宽或高 - 1) |
| 4–8 | quota、health、has_health、carried、faction_red | quota/5、health/初始 health、是否 fps、携带数量、是否红方 |
| 9–12 | facing_up/down/left/right | 当前朝向 one-hot |
| 13–15 | level_local/map/global | 观测等级 one-hot |
| 16–19 | vision_range、vision_angle、awareness_range、independent_occupy | range/max(H,W)、angle/360、awareness/max(H,W)、bool |
| 20–21 | has_last_action、last_success | 上一动作存在 / 成功 |
| 22–25 | event_action_success、event_action_failure、event_enter、event_exit | 本次自身 observation.events 中相应事件数量 |
| 26–57 | layer_0 … layer_31 | 自身 collision_layer 各 bit；完整保留高位 |
| 58–89 | mask_0 … mask_31 | 自身 collision_mask 各 bit |
| 90–98 | cost_up … cost_attack | 按 ACTIONS 顺序，当前 cost/100；未列出为 0 |
| 99–107 | last_up … last_attack | 上一动作 one-hot |

map_* 始终描述开局地图；seen_* 描述当前可见状态。 `map_area` 只合并逻辑规则引用的区域，例如 `area_enter` 或 `area_exit` 的目标。仅供守卫游走的区域不会填入该通道。global_terrain 从初始地形减去 global.terrain.destroyed，global_terrain_blocked 再去掉当前 open 地形，成功关门会重新出现阻挡通道。local / map 不读取视野外的运行变化，不在适配器中额外建立历史地形记忆；需要记忆的策略可以使用循环网络。home、route 与 route_wait 来自自身静态属性，所有等级均允许。

### 回合、时限与奖励

`max_time` 是正整数仿真单位或 None，精确截断在该时刻。截断前所有已到期动作、行为树决策和世界事件照常完成，尚未完成的动作不会提前结算。`terminated[N]` 表示全部外部角色自然出局，`truncated[N]` 表示达到时限；同刻自然出局优先。时限保留协议的 client-ended 消息，truncated 单独标记，不增加协议字段。

`StepResult` 包含下一次 observation、rewards[N,A]、terminated[N]、truncated[N] 和 infos。每项 info 有原始 message、world（events / state）及 advanced。自动 reset 时 observation 已是下一回合，info.final_observation 保留 [1,A,…] 的最终张量，info.reset_message 保留完整初始请求；终局奖励与事件只计算一次。关闭自动 reset 后，已结束环境的后续 step 需全 -1，该行 message=None、events=[]、advanced=false，奖励为零；未结束的其他环境继续推进。`reset(indices=None, seed=None)` 重建全部或指定环境，其他环境不变。
BatchEnv 构造和 reset 的 `seed` 可传一个整数（各副本用同值）或按副本顺序给一个列表 / 元组。
reset 时列表顺序对应 indices。省略、None 或序列中的 None 使用对应的新回合号。
种子在重置任何副本之前整体验证，自动 reset 使用新回合号。

用户可传 `reward(context) -> 每个固定槽位一个有限数值`，也可返回一维 torch 张量。RewardContext 含 env_index、controlled、previous / message、world、terminated / truncated；消息与世界均为独立副本。回调只在环境实际推进时调用，异常直接抛出。核心仿真不计算奖励；示例的 fps_reward 对攻击、击倒、受击、出局与耗时给出一种可替换的定义。

### 示例训练与性能记录

[钥匙开门场景](../pysim/examples/key_door.simscene.json) 由 [Godot 事务生成器](../tests/pysim_parity/key_door_example.gd) 创建。12×8 地图的 x=6 竖墙在 (6,4) 留一扇门，队员从 (1,6) 出发，到 (2,1) 拾取钥匙后开门，再到 (10,1) 触发「到达目标」信号。角色使用 formatInput、map 观测与 Quota 1，方向、wait 和 pick 均耗时 1 tick。最优解是 21 次决策，目标信号在 time=1260 发出，字段为 `[{"key":"目标","value":"目标点"}]`。外部程序识别信号后发 end 并等待 ended。回合上限 60 tick 由外部程序设置。

在仓库根目录生成可在编辑器中打开的真实项目，命令会打印 project、uid 与 export 路径。

```sh
godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- "$PWD/.godot/examples/key-door"
uv run --project pysim python -m pysim check pysim/examples/key_door.simscene.json
```

在编辑器打开生成目录后，可按 [使用说明的示例场景](instruction/usage.zh.md#f-示例场景钥匙开门) 人工运行或接入外部程序。默认测试检查提交文件与真实导出字节相同、关门时挡路、拾取的 action → rule → open 顺序、目标信号，以及通过真实内核状态搜索证明不存在少于 21 步的解。最优序列在 Godot 命令行运行器、pysim connect 与进程内 Session 上逐字节对拍。

附带的 [fps 场景](../pysim/examples/fps.simscene.json) 由 [Godot 夹具](../tests/pysim_parity/rl_example.gd) 经事务生成，默认对拍检查提交文件与真实导出字节一致。5×5 地图中一个外部角色对抗带 cooldown 的行为树射手。训练脚本使用按掩码采样的 actor-critic，回合最长 5 tick；自然结束和时限都在示例回报递推中停止 bootstrap。输出 JSON、CSV 曲线和 .pt 参数；输出默认放 `.godot/pysim-rl/`。

2026-10-20 本机实测：Apple M5 / macOS 26.5 arm64，PyTorch 2.14.1、Godot 4.7.2，单个 torch CPU 线程；seed=7、16 环境、rollout=8、150 次更新，随机 / 训练后各评估 128 回合。

| 设备 | 随机平均回报 | 训练后贪心平均回报 | 训练决策/s（含网络和更新） |
| --- | --- | --- | --- |
| CPU | -1.7613 | 5.5500 | 2,966.9 |
| MPS | -1.7449 | 5.5500 | 1,021.8 |

![CPU 与 MPS 的示例回报曲线](images/python-sim-training.png)

曲线是最近 100 个完成回合的平均回报；这组结果只描述附带小场景。原始命令、耗时与日志见[阶段 3 汇报](agent/2026-10-20/011-python-sim-phase-3-execution.md)。

基准扮演面板：Godot 命令行运行器以 `--connect` 接入基准监听的空闲端口，收到接入结果后开始交换。基准先比较 100 个决策批次中仿真发出的全部字节，再单独计时。每次预热 20 批次，计时 300 批次，重复 3 次取中位数，world_state=true；排除 Godot 进程启动、导入和项目生成。Python JSON 行接口为 4,192.5 决策批次/s，Godot TCP 为 120.8 批次/s。两端均含 JSON 编码 / 解码，Godot 另含 TCP 与宿主轮询，因此这不是两套内核纯计算速度的比值。

批量测试用相同场景、固定 wait 策略与 5 tick 自动 reset，计入字典协议、CPU 仿真、张量打包和设备传输，不含网络训练；计时前后同步 GPU（[MPS synchronize](https://docs.pytorch.org/docs/2.14/mps.html#torch.mps.synchronize)）。

| 设备 | N=1 环境决策/s | N=16 环境决策/s | N=64 环境决策/s |
| --- | --- | --- | --- |
| CPU | 4,835.4 | 4,793.4 | 4,653.6 |
| MPS | 373.2 | 1,626.3 | 1,816.3 |

### GPU 向量化可行性

当前张量和策略网络可以放在 GPU，N 个 Session 在 CPU 逐个推进。以上小场景中，CPU 的张量环境更快；MPS 批量放置摊薄了一部分传输 / 调度开销。以下是依据实现结构与实测的分析：

- 整核向量化需要把节点、格子、携带物、目标和行为树状态编译成固定容量张量，稳定 ID 映射为索引。事件需要有序缓冲及明确溢出拒绝策略，不能静默丢事件。
- 不同 Quota / 耗时需要独立决策时刻掩码。Priority 动作结算、文档顺序平局、capture 立即检测和 fps 批量出局后检测，都要保持当前顺序；无序并行归约会改变结果。
- 树分支、持久状态、BFS、视野遮挡和地图变化使环境间控制流不同。矩阵化可能减少并行收益，网格与实体量增大还会提高临时张量开销，需要另行测量。
- 核心视野使用双精度计算，MPS 不支持 float64；将其改成 float32 会威胁边界与逐字节一致。CUDA 路径也要验证数值与稳定顺序。JSON 字符串、中文消息与 Grisu2 编码仍需 CPU 端处理。

完整 GPU 内核需要以现有逐字节对拍和错误注入作为验收门槛；本阶段交付的是 CPU 仿真上的张量适配与批量调用。

## 外部红蓝地图集训练

同级 sim-rl 红蓝场景包复用公开 BatchEnv 与角色观测。三族三档共九个红方任务，从 v3 的 train 划分按回合抽图。validation 用于选配置，test 用于基线和最终评估，两者均可逐图输出采样与贪心报告。追逃只有到达出口算红方成功，抓捕或到时限仍未逃脱为蓝方成功。通用工具包括掩码 CNN、自身中心 CNN、静态 BFS 势能、随机 / 直冲 / 固定动作基线和含 95% CI 的 JSON / CSV 汇总。检查点 v4 绑定图集身份、三份清单摘要、网络和 gamma。命令与结果见[红蓝场景包](../../sim-rl/scenarios/redblue/README.md)。

sim-rl 的 BatchTaskEnv、MultiTaskEnv 和 DatasetBatchEnv 可在构造与 reset 时接收内核种子。图集环境构造时用 `kernel_seed` 区分首轮内核种子与原有的抽图 `seed`。CLI 训练用训练种子为每个副本建立独立的内核随机流，每回合显式传入下一项。抽图顺序由原有随机流保持。内核种子只对含随机游走的场景起作用。[工具包接口](../../sim-rl/packages/sim-rl/README.md)

### Gymnasium 接口

sim-rl-env 将 BatchTaskEnv 适配为 Gymnasium 单智能体环境。红方由调用者控制，蓝方由场景行为树控制。可从图集划分抽图，指定图集种子，或直接加载一张有效的导出地图。

```python
import gymnasium as gym

with gym.make("sim_rl_redblue.envs:redblue/intrusion-easy-v0", split="test") as env:
    obs, info = env.reset(seed=7)
    action = env.action_space.sample(mask=obs["action_mask"])
    obs, reward, terminated, truncated, info = env.step(action)
```

Gymnasium 与 PettingZoo 的 `reset(seed=...)` 分别初始化抽图与内核随机流。随后每次 reset 都给内核传入下一项种子。同一个 seed 和输入序列可复现回合，红蓝 v3 的 v0 接口与抽图顺序保持原样。

任务结局和奖励沿用 BatchTaskEnv。任务超时返回 terminated，纯内核兜底时限返回 truncated。观测含 grid、features 和 action_mask。完整选项、向量化和第三方训练示例见[标准环境包](../../sim-rl/packages/sim-rl-env/README.md)。

### PettingZoo 多智能体接口

同级 sim-rl 的 `sim_rl_redblue.envs.parallel_env("assault_easy")` 创建 Parallel 环境，
`env("assault_easy")` 创建 AEC 环境。默认红蓝双方由外部程序控制，指定
`learners=("red",)` 则由原行为树控制蓝方。控制分配只作用于内存中的场景副本。

Parallel 每步需要存活学习智能体同时提交动作。守卫出局会从下一步的 agents 移除，
红方出局或任务终局时全局结束。双方按阵营领取奖励，任务的胜负互补。选项与循环示例见[标准环境包](../../sim-rl/packages/sim-rl-env/README.md)。

自定义场景若启用角色的阵营共享感知，学习智能体可从已有通道读取共享信息。红蓝 v3 正式地图的角色默认关闭共享。

## 模块对应与同步

| pysim 模块 | Godot 对应 |
| --- | --- |
| json_text、_numbers | StrictJson 语法、JSON / Grisu2 编码 |
| scene、schema.json | SceneExport.schema、PropertySpec、SceneRules、BehaviorTreeData 的格式边界 |
| cells | CharacterVision、CellOccupancy、网格边界 |
| logic | 规则时机、条件、动作的可信分派，对应 LogicTypes 与 Simulation 钩子 |
| kernel | Simulation 的调度、动作、检测、事件、统一出局 / 掉落 |
| behavior | BehaviorRuntime、BehaviorNavigation 的观测驱动评估与确定性寻路 |
| rules | NoneRule、CaptureRule、FpsRule 的共享动作与结算钩子 |
| observation | SimulationObservation 的角色与世界投影 |
| protocol | SimulationProtocol 与命令行宿主的 receive / advance 生命周期 |
| gateway.server、gateway.recording | Godot 字节转发 / Python TCP 宿主、本地监控、手动转发、原始记录与离线投影 |
| __main__ | check / run 入口，run 策略对应 sim_client_example.py |
| rl.encoding、rl.environment | 角色权限内张量、动作掩码与独立 Session 批量调用；奖励由外部回调计算 |

以后改导出 / schema、调度、动作、占位、视野、检测、事件、定时规则、行为树、规则、观测或协议，必须在同一任务中同步 pysim 和测试、扩展对拍并通过 verify.sh；纯编辑器改动在计划中注明不涉及。正式约定见 [AGENTS.md](../AGENTS.md#python-仿真同步)。

规则加载从 schema.logic 读取类别、行类型与参数描述，并核对 pysim 已实现类型；未知或尚未实现的类型报需要更新。signalFormatOut 导出 name 与 fields 声明；payload.fields 的 key 与顺序必须按 schema 的 keys_from 与目标通道实例比较。缺少、多出、改名未同步或顺序错报 SIGNAL_FIELDS，路径到第一个不一致的 key；字段值仍为文本。signal 事件的 name 取通道名称，字段顺序按声明，空字段也发送。默认真实对拍包含 signal_fields 定点，同一规则向多个通道发送，覆盖空 / 多字段、顺序、中文、emoji 和控制字符。规则和信号字段限制、世界事件顺序见[规则与通道](scene_format.md#规则与通道)及[协议 v5](sim_protocol.md)。PyTorch 的通道布局和角色观测格式保持不变，附带 fps 导出已重新生成。
