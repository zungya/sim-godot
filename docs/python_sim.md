# Python 仿真 pysim

[文档导航](README.md) · [场景格式](scene_format.md#外部读取与校验) · [协议 v5](sim_protocol.md) · [开发与验证](development.md)

这份文档说明 pysim——仿真内核的 Python 实现——以及随它发布的监控面板和 PyTorch 批量环境，写给在 Python 里运行仿真、训练策略、使用监控面板或修改 pysim 的人。

**基本情况：**

- pysim 在 Python 进程内读取编辑器导出的 sim-scene 8 文件，使用与 Godot 命令行相同的 sim-protocol 5 消息；每 tick 分为 60 个整数单位。
- 核心只依赖 Python 标准库：不启动 Godot、不写项目、不计算奖励。`pysim connect` 让它像 Godot 运行器一样接入面板。
- 支持：严格的加载校验、完整的调度与标准动作、占位、视野、检测、事件、定时规则、开门、拾取、摧毁、jump、行为树、none / capture / fps 规则、观测与消息接口。
- 控制方式：directInput 角色原地 wait，formatInput 角色由调用方决策，behaviorTree 角色自动行动；场景里至少要有一个 formatInput 角色才能建立会话。
- 可选的 pysim.rl 提供张量编码、批量环境、奖励回调和训练示例；核心仍只依赖标准库。

pysim 的输出与 Godot 内核完全相同，JSON 的每个字节都一致。测试用同一输入分别运行两个内核并比较全部输出字节，本文称为「对拍」。

## 安装与命令行

需要 uv。仓库固定 Python 3.12，包的 requires-python 为 >=3.12；uv.lock 含开发依赖 pytest，核心没有第三方运行依赖。pysim/.gdignore 让 Godot 不扫描 Python 的虚拟环境和缓存。pytest 找到 Godot 后，会先自动执行资源导入，再生成对拍场景；干净的检出可以直接运行，导入失败时会显示原因。

```sh
uv sync --project pysim --locked
uv run --project pysim python -m pysim check /absolute/scene.simscene.json
uv run --project pysim python -m pysim run /absolute/scene.simscene.json --steps 10 --seed 0
```

- **check** 校验并概括场景，不建立会话。
- **run** 按 seed 为每个待决策角色随机选可用动作，策略与 tools/sim_client_example.py 相同；达到指定批次数后 end；全部外部角色提前出局时直接用 ended，再 close。`--steps` 必须为正整数。
- 出错时以非零码退出，输出稳定的错误代码和 JSON 路径。

导出场景：在编辑器里用 Mod+E 导出当前内存中的有效场景，也可以从磁盘上的项目导出：

```sh
godot --headless --no-header --path /absolute/sim-front -s res://tools/export_scene.gd -- /absolute/project scene-uid /absolute/scene.simscene.json
```

其他 Python 工程可以用 `uv add --editable /absolute/sim-front/pysim` 引入。pysim 只读取导出文件，不读编辑器的项目目录；进程内接口、`pysim connect` 和面板启动的 pysim 共用同一个 Session。

**接入面板：** `uv run --project pysim python -m pysim connect /absolute/scene.simscene.json [--port 5577]` 作为仿真进程接入面板。

- 先发送 hello，收到面板的接入结果后在 stdout 打印就绪行。
- 无法连接、收到 busy 或文件出错时，stdout 为空，以非零码退出；接入后链路关闭时以 0 退出。
- 它只是包在 Session 外面的一层 TCP 传输。

## 两条使用路径

- **经面板（交互、调试、经 TCP 的训练脚本）：** 仿真进程（编辑器、Godot 命令行运行器或 `python -m pysim connect`）主动接入面板的仿真端口，外部程序连接面板的外部程序端口；面板记录全部收发，也可以人工回答请求。见下一节。
- **批量训练：** 训练代码在自己的进程里直接使用 `Session` 或 [pysim.rl 批量环境](#pytorch-适配与批量环境)，不启动面板，没有网络、记录或转发的开销。Session、内核、观测和 rl 代码都与面板无关，行为和性能不受面板影响。

## 面板中间件

`pysim.gateway` 是外部程序与仿真进程唯一的交汇点：两者都只与面板通信，彼此不直接连接；面板也不区分仿真进程是 Godot 还是 pysim。它只依赖 Python 标准库，页面资源随 Python 包发布。

```sh
uv run --project pysim python -m pysim.gateway [--sim-port 5577] [--listen 5578] [--panel 8765] [--mode manual|external] [--language en|zh_CN] [--record /absolute/session.jsonl] [--config /absolute/gateway.json]
# 仿真进程任选其一接入：编辑器点「运行」、Godot 命令行运行器或 pysim
godot --headless --no-header --path /absolute/sim-front -s res://tools/run_sim.gd -- /absolute/project <scene-uid-or-name> --connect 5577
uv run --project pysim python -m pysim connect /absolute/scene.simscene.json --port 5577
python3 tools/sim_client_example.py --port 5578 --steps 10
```

**端口与启动：**

- 面板只在 127.0.0.1 监听。仿真端口默认 5577；外部程序端口取面板的设置（没有设置时为 5578，`--listen` 只覆盖本次运行）；网页默认 `http://127.0.0.1:8765/`。端口参数为 1–65535。
- 启动成功时 stdout 只打印一行 JSON：`{"type":"ready","host":"127.0.0.1","sim_port":…,"port":…,"panel":"http://127.0.0.1:…/","mode":"manual"}`。
- 任一端口监听失败时，stderr 写明 `127.0.0.1:端口`、它的用途（仿真端口、外部程序端口或面板端口）和系统给出的原因；记录文件打不开时写明文件路径。这两种情况都以非零码退出，stdout 为空。

**修改外部程序端口：** 在「外部程序」卡片上填 1–65535 的整数，点「应用端口」。

- 只能在外部程序断开时修改；生效后用于下一次连接，重启面板时沿用已保存的值。
- 面板先绑定新端口，再关闭旧的监听并保存。绑定失败时显示系统原因，继续使用原端口。保存失败时新端口本次照样生效，卡片显示「未保存」及原因。应用当前的端口不写文件。

**设置文件：** `--config` 指定，默认 `~/.config/sim-front/gateway.json`，内容示例为 `{"external_port":5578,"language":"en"}`。

- 文件不存在或没写端口时使用 5578；顶层不是对象或端口无效时也用 5578。language 只接受 en / zh_CN，缺失或无效时使用 en；无效值另报告原因。未登记的键会报告并忽略，合法的端口照常使用。问题同时显示在 stderr 和面板上。
- 应用新端口时只更新 `external_port`，保留其他键；顶层不是对象时写入一个新对象。无法解析的文件保持原样：先修复或删除它，再应用新端口保存。保存时自动创建目录，并原子替换文件。
- `--listen` 在启动时覆盖设置；之后在面板上应用新端口，仍会保存。
- 保存的端口被占用时，结束占用它的进程，或用 `--listen` 指定一个空闲端口启动，再从面板改回。由编辑器启动失败时，可以在 Output 里查看端口和用途。

**连接规则：** 内部链路、接入结果以及两种仿真进程的统一行为，见[协议 · 连接方式](sim_protocol.md#连接方式)。

- 面板一次只接一个仿真进程（多余的收到 link busy 后被关闭）和一个外部程序（多余的收到 busy 后被关闭）。
- 外部程序一连上就收到面板保存的 hello；还没有仿真接入时，等接入后再发。
- 外部程序只关闭写方向（半关闭）也算断开：面板随即关闭这条连接，之后内核的输出不再转发。需要 close / end 回复的程序应保持连接，读到回复（close 时读到 EOF）后再关闭，见[协议 · 外部程序与面板](sim_protocol.md#外部程序与面板)。

**两种模式：** 「人工输入」（默认，启动时可用 `--mode external` 改为外部程序）与「外部程序」，可以在网页上随时切换，切换会写入记录。

- 人工输入模式：外部程序发来的消息只记录为「未转发」；待回复的 request 生成人工表单。
- 外部程序模式：外部消息原样转给内核（一次读到的多行一起转发，保持内核「先全部接收、再推进」的节奏）；切换之后到达的内核输出转发给外部程序，切换时不补发之前的。
- 会话已开始后外部程序再发 start，面板会吸收它：不转发、不回复，标为「已吸收」，其中的 world_state 不生效。
- 完整对照表见[协议 · 外部程序与面板](sim_protocol.md#外部程序与面板)。

**手动转发：** 先切到「外部程序」模式并连上外部程序，在实时记录里选中当前这次仿真接入的一条内核消息，点详情里的「转发给外部程序」。

- 要把一局从人工输入交给外部程序，选标着「当前待回复」的 request 即可；它超出时间线窗口时，可以用时间线上方的按钮选中。
- 转发已过期的 request 时会询问确认：外部程序的回复会作用于内核当前待回复的请求（actions 不带请求编号）。
- 之后的内核输出照常自动转发。

**预检：** 面板在送往内核的外部消息旁显示「预计被拒」、错误代码和原因，只在能确定内核会回错时才标注。消息照常原样转发，由内核裁决。请求在途、已回复但还在等推进，或宿主可能在回合结束时关闭链路时，与状态有关的错误可能无法判定；编辑器暂停时也可能直接拒绝动作。具体规则见[协议 · 外部程序与面板](sim_protocol.md#外部程序与面板)。

**控制与人工输入：**

- 状态区显示仿真接入、会话（回合、tick）、模式和外部程序。会话开始后始终显示实际使用的 world_state（被吸收的 start 不改变它）；有待回复的 request 时，在其后显示等待回复的角色。
- 「开始」带「附带世界状态（world_state）」选项，默认勾选，已接入且未开始时可用；「结束」在回合进行中可用；「重置」在已开始（包括回合已结束）时可用；「关闭」在已接入时可用。两种模式下都能用，结果由内核按协议裁决。
- 面板不做暂停，不远程触发编辑器的「运行」，也不提供手写原始 JSON 发送。
- 人工表单列出每个角色的可用动作，不可用的显示原因；提交前检查恰好覆盖当前 request 的全部角色、且只选了可用动作；内核拒绝时显示原因，可以重新提交。外部程序模式下不能人工提交；切回人工输入后，已转发但还没回复的 request 可以人工回答。
- 状态、表单内容和按钮可用性都由 Python 计算，网页只负责显示和提交。

**从网页启动 pysim：** 用网页的文件选择框选一个导出文件，内容上传到面板（浏览器拿不到本地路径）。

- 面板严格校验（与 `load_scene` 和 Session 相同，包括 NO_CONTROLLED），通过后保存为临时副本，用面板自身的 Python 解释器运行 `python -m pysim connect <副本> --port <仿真端口>`；校验失败时按代码、路径、原因显示，不启动。
- 已有仿真接入，或上次启动的进程还在运行时，拒绝启动。
- 进程退出时显示退出码和 stderr；面板退出时结束它并删除临时副本。

**由编辑器启动：** 编辑器的「监控面板」按钮和「运行」时的自动启动传 `--sim-port <仿真端口> --language <当前编辑器语言>`，网页端口用默认值，外部程序端口读面板的设置。

- 编辑器运行 `<uv 路径> run --project <编辑器仓库>/pysim python -m pysim.gateway --sim-port <仿真端口> --language <en|zh_CN>`，读到就绪行后用系统浏览器打开其中的 `panel` 地址。已启动时再点只重新打开浏览器；每个编辑器最多一个由它启动的面板。
- Run →「停止监控面板」、关闭项目和退出编辑器都向 uv 发送 SIGTERM，uv 转给 Python 进程，后者以 0 退出并释放全部端口。不直接 SIGKILL uv：那样会留下仍在监听的 Python 子进程。编辑器崩溃时无法停止面板，需要手动结束残留进程。

**网页语言：** 初次命令行启动默认 English，不读取系统或浏览器语言。已有 gateway.json.language 时沿用保存的选择；`--language en|zh_CN` 覆盖本次运行，不在启动时改写设置。编辑器新启动的面板传入当前已生效的界面语言，尚待重启的编辑器语言设置不影响它。

- 网页右上角 Language /「语言」可立即切换 English / 简体中文，选择独立保存到面板设置；不会修改编辑器设置。已有面板只被重新打开时，继续沿用该面板的语言。
- 端口与语言保存共用锁和原子替换，互相保留；未知键仍报告并保留。语言保存失败时保留原文件和原语言，页面显示原因。
- Python 生成的展示消息使用英文 id + 参数，浏览器读取 static/zh_CN.json。用户名称、信号字段 / 值、动作 id、错误 code、JSON 详情和原始记录不翻译；语言切换保留人工选择、未应用端口和离线文件。
- `/api/language` 接受 `{"language":"en"}` 或 `{"language":"zh_CN"}`，沿用本机 Origin 和 JSON 边界；这属于网页接口，不是仿真协议。切换语言不向记录追加事件，也不改变协议 v5 或记录 v2。

**网页接口：** 面板也可以用 `http://localhost:面板端口/` 打开。POST 只接受本面板端口的 localhost 和 127.0.0.1 Origin，其他 Origin 一律拒绝；不带 Origin 的本地请求照常处理。

| 方法 | 接口 |
| --- | --- |
| GET | `/api/state`、`/api/events`、`/api/record` |
| POST | `/api/mode`、`/api/control`、`/api/actions`、`/api/transfer`、`/api/port`、`/api/language`、`/api/pysim`、`/api/replay` |

**页面内容：**

- **消息时间线：** 时间、来源、转发状态、类型、摘要和完整 JSON；可按来源（仿真 → 面板、外部 → 面板、面板 → 仿真、人工 → 仿真、面板 → 外部、面板事件）、转发状态、类型筛选，可搜索、自动滚动。
- **角色：** 最新观测和送达内核的动作（标明来自人工还是外部程序）。
- **世界事件**，以及按通道分表的**对外信号**。通道名和列顺序取自 hello.scene 的实例声明，空字段的通道同样显示；角色、规则等名称由 Python 从稳定 id 映射。
- error、无法解析的行、意外断开和被拒的接入会高亮；通过会话选择可以查看之前的仿真接入。
- **离线文件：** 打开离线文件只替换显示，实时的转发与控制在后台照常进行；「返回实时」恢复实时记录。回放只用于离线浏览，不向内核重新发送消息。
- 时间线最多显示最近 2,000 条符合筛选的记录，计数显示为「显示 / 匹配 / 共」；离线的筛选和搜索仍覆盖文件中的全部记录。点选消息直接更新详情，隐藏的页签在切换时刷新。离线的「保存当前记录」直接下载浏览器持有的原文件，保留原始字节、空白和行尾；`/api/replay` 只返回投影，不回传原文。
- **详情的格式化：** 逐行投影只保存紧凑的 JSON，选中详情时才生成缩进文本；网页不重新解析数字，保留 64 位整数、浮点的写法和键顺序。搜索以流式方式匹配缩进形式，仍能搜到含空白或跨行的子串，但不常驻完整的缩进文本。

**实时推送：** 事件流先用 100 ms 的短窗口聚合新记录：不足 16 条时立即推送；达到突发门槛时，等到距上次发送约 1 秒再合批。普通的每秒几条消息不会被固定延迟 1 秒。

- 推送包含新记录、会话变化和变化后的面板状态：角色只更新变化的观测，动作、事件和信号表只追加新行并裁掉旧行；`/api/state` 仍返回完整状态。
- 初次订阅和重连时重建会话投影；游标落后于内存窗口时重置为最近的记录，页面合并后与完整状态一致。
- 浏览器自动使用协商的 gzip 流式压缩；不支持 gzip 的读取方仍可使用普通的事件流。

### 记录文件

**内容：** 会话按「一次仿真接入」组织。

- 内存时间线保留最近 2,000 条记录；展示还保留各会话的最新观测、最近 200 条送达的动作、500 个世界事件和每个通道 200 个信号。失去全部时间线记录的已断开会话会被释放，活动会话保留。
- 「保存当前记录」下载这些当前内容：除最近的时间线外，还包括还原当前展示所需的真实 hello / 观测 / 动作 / 事件原始记录，不合成协议消息。
- `--record` 在后台持续追加完整的 JSONL 并逐条 flush，不覆盖已有文件；面板是否打开、处理速度或记录写盘都不会阻塞转发。记录 IO 失败时显示 RECORD_IO 并写 stderr，转发继续。

**格式：** 每行的 format 为 `sim-gateway-record`，version=2，UTF-8 JSON。只接受版本 2，版本 1 等其他版本明确拒绝，不做迁移。浏览器打开文件的上限为 64 MiB；记录有错时显示行号和原因，保留当前视图。共用字段：

| 字段 | 含义 |
| --- | --- |
| seq | 本次面板进程内递增的序号；追加写入启动后可能重新从 1 开始 |
| timestamp | 捕获时的 UTC ISO 8601 时间，微秒精度 |
| session | 本次启动的随机前缀 + 序号，标识一次仿真接入；没有仿真接入时的面板事件为空 |
| kind | line，或事件：ready、sim_attached、sim_rejected、sim_detached、external_connected、external_rejected、external_disconnected、hello_sent、mode_changed、pysim_started、pysim_exited、pysim_rejected、io_error、record_error、port_changed、port_saved、port_bind_error、port_save_error、config_warning |

**line 记录**另外包含：

| 字段 | 含义 |
| --- | --- |
| origin | kernel（仿真 → 面板）、external（外部 → 面板）、panel（面板控制 → 仿真）、manual（人工提交 → 仿真）、transfer（面板手动转发 → 外部） |
| status | forwarded（已转发）、unforwarded（未转发）、absorbed（已吸收）、sent（已发送） |
| raw_b64 | 精确原始字节的标准 Base64，包含原始的 LF / CRLF；无效的 UTF-8 也无损保存 |
| partial | 断开时剩下的不完整行为 true，其余为 false |

- 事件记录包含 message，并按情况给出 mode、external、sim、file、code、path 和端口。link 行不进入记录。
- 文件不保存派生的界面数据；打开时由同一套 Python 投影重新解析、映射名称并构造信号表。

**可选字段：** 以下字段只在适用时出现；没有这些字段的 v2 文件同样可以回放。

- 完整的内核行带面板内的 `kernel_line`，用来识别当前请求。
- 手动转发行记录 `source_seq`、转发时的 `mark`（`pending`、`expired` 或空字符串）、`confirmed`、目标 `external` 和发送的 `raw_b64`。
- 已转发且预计被拒的外部消息带 `preflight`，含 `code` 和 `message`，离线和实时显示相同。
- 端口和设置事件记录相应的端口、诊断和说明。

## 进程内消息接口

```python
from pysim import Session, load_scene

session = Session(load_scene("scene.simscene.json"))
hello = session.hello()
request = session.start(world_state=True)[0]
for _ in range(10):
    if request["type"] == "ended":
        break
    choices = {agent["character"]: "wait" for agent in request["agents"]}
    request = session.actions(choices)[0]
ended = session.end()[0] if request["type"] == "request" else request
session.close()
```

- hello 返回单个字典；start、actions、observe、end、reset、close 返回消息字典的列表。
- 成功的 actions 不另发确认，便捷接口直接推进到下一次请求；出错时返回 error，保留原来待决策的批次。
- 错误的顺序、固定英文 message、字段顺序、事件游标和观测权限都与命令行协议一致。
- reset 保留 world_state 的选择并把 episode 加一，完整重建内核和游标；close 之后忽略后续输入。

**两个通用接口**，都包含同样的宿主推进步骤：

- `exchange(message: dict) -> list[dict]`：字典消息。
- `exchange_line(line: str | bytes) -> list[str]`：UTF-8 JSON 行消息，返回带末尾 LF 的消息行，可以直接与 TCP 客户端的记录比较。无效的 UTF-8 和 JSON 同样返回协议 error。

**行接口的解码：** 每次接收一条物理行，末尾的 LF 可以省略；有 LF 时先去掉这一个行终止符，保留 CRLF 中的 CR。之后按 Godot SimulationLink 的解码顺序处理：

1. 校验整行是 UTF-8（包括 NUL 之后的字节）；
2. 去掉一个行首 BOM；
3. 在第一个原始 NUL 处截断；
4. 严格解析 JSON。

str 输入执行相同的规则，无效的代理项视为无效 UTF-8。所以 `{"type":"end"}` 之后的 NUL 和尾随内容会被忽略，而字符串内部的原始 NUL 会把它截断成不完整的 JSON。读文件的 parse_scene / load_scene 不经过这层传输解码，仍拒绝原始 NUL 和行首 BOM。

**一轮接收多条消息：** 要复现一轮收到多个客户端消息的宿主，用 `receive(message)` 或 `receive_line(line)` 接收（接收阶段不自动推进），再统一调用 `advance()`。例如先 receive 有效的 actions，再 receive observe，会收到 not_waiting；随后 advance 才生成下一条 request。这与 Godot 一次 TCP 收取中的批量消息一致。一次调用只传一个 JSON 值，不能把多条行拼成一个输入值。

**场景对象：** `Scene(data)` 在字典边界执行完整校验；`parse_scene(text_or_bytes)` 解析文本，`load_scene(path)` 读取文件。Scene.export、hello、观测和消息都返回独立的快照，不与输入数据或内核共享可变容器。不要直接修改 Session 内核的运行状态。

## 行为树与交互规则

**行为树：**

- 每个 behaviorTree 角色持有独立的节点状态、运行路径、路线游标、冷却、last_enemy 记忆和地图知识；共用同一棵树也不共用运行状态。
- 地图知识：local 只更新当前可见的地形；map 从开局地形开始，只更新可见的变化；global 按世界地形变化的差量维护初始阻挡格的并集（重叠的地形用逐格覆盖计数）。评估器只读取角色观测和允许的静态资料。
- 寻路按 up / down / left / right 的固定顺序处理可执行的方向，无路时忽略临时占位再找；追击、逃跑和等距选择都遵循 Godot 的顺序。完整的节点规则见[行为树](behavior_tree.md)。

**寻路缓存：** Godot 与 pysim 都按角色保留最多 16 个目标的反向 BFS 步数表，可以继续向外扩展；每个目标分「含占位」和「仅地形」两张表。

- 已知障碍的内容真正变化时才递增地图版本；版本或感知到的占位格集合变化时清空表，否则沿用。起点在障碍格上的少见情况走正向搜索。
- 视野障碍另按碰撞层缓存，在地形格实际被破坏、打开或成功关闭时失效；普通的移动不重建障碍集合。
- 缓存与版本随内核和回合重建，不进入导出、观测、协议或 RL 编码。

**交互规则：**

- capture 在移动或 jump 完成后检查尝试到达的格子，即使动作被占位挡住也可能抓捕；立即取消出局者的动作、掉落携带物并更新检测。
- fps 共享 attack，按真实视野选最近的敌人，等距按文档顺序；提交时锁定目标，完成时只检查目标是否仍在场。当前时刻的全部动作结算后，按 Priority 统一处理 health 为 0 的角色，允许同刻互相击倒；第一个致命攻击者被保留。health 按协议的固定顺序出现在 self / seen / global / world 字段中。详见[交互规则](interaction_rules.md)。
- 全部 formatInput 角色出局时，Session 在该时刻结算完后直接返回 reason=eliminated 的 ended，带上尚未发送的世界事件和可选的 state，不发送空的 request。会话还在等待时，observe 已出局的角色返回 eliminated。
- reset 清空规则的 health 与致命来源、出局、掉落、行为树状态和观测游标，重新发送开局请求。

## 严格加载、编码与错误

**加载：** 按[外部读取与校验](scene_format.md#外部读取与校验)检查七个顶层字段、UUID v4、节点身份与 parent、名称、sim / requires 属性集合、全部 kind 与范围、引用与 payload、数量与 unique、格子的边界 / 重复 / 排序、路线、行为树结构以及跨节点的占位。

- 导出必须完整，不补默认值；没选用的 terrain 条件属性也不能混入。
- 完整保留 32 位掩码。对象与数组的顺序保持不变，动作按标准顺序规范化。

**JSON 解析：**

- 拒绝注释、尾随逗号、解码后的重复键、非标准数字、未转义的控制字符、无效的 UTF-8 / Unicode 代理项、超过 64 层的嵌套，以及值后面的多余内容。
- 区分整数和浮点的写法，整数保持 int64。数值属性必须有限、绝对值不超过 1e15，并受 schema 更严格的范围约束。
- 名称长度按码位计，空白判断裁剪 U+0000–U+0020。custom_properties 的 key 首尾空白与 Godot 的 PCRE2 UCP 相同，固定为 26 个字符：U+0009–U+000D、U+0020、U+0085、U+00A0、U+1680、U+180E、U+2000–U+200A、U+2028、U+2029、U+202F、U+205F、U+3000。其中 U+180E 不在 Python 当前的 Unicode 空白分类里。

**JSON 编码：**

- 在输出边界检查 64 位整数、支持的 JSON 类型和 Unicode 代理项，然后使用标准库 json 的 C 编码器：保留插入顺序、Unicode 和紧凑的分隔符；标准控制字符写成 `\b \f \n \r \t`，其余写成小写的 `\u00xx`。
- 只有含浮点数时才另外处理字符串以外的数字写法，使用与 Godot 4.7 相同的 Grisu2 数字和科学计数阈值，例如 `1e+15`、`1e-05`，负零输出 `0.0`；看起来像数字的字符串保持原样。算法来源与许可证见[第三方说明](../pysim/THIRD_PARTY_NOTICES)。
- 严格解析器和拒绝条件不受编码方式影响。

**NUL 的处理：** Godot 4.7 的字符串解码把合法的转义 `\u0000` 映射为 U+FFFD（�），pysim 为了与 Godot 逐字节一致也这样做。严格的 JSON 文件读取仍拒绝原始、未转义的 NUL；行接口则先经过上文的传输解码。编码器对 Python 字符串中的 NUL 输出标准的 `\u0000`，读回时遵循上述 Godot 行为。其他 ASCII 控制字符可以往返，名称和信号字段中的 CR / LF 仍按名称规则拒绝。pysim 只是复现 Godot 现有的行为，没有改动 Godot 的解析。

**错误：** SceneError 含 code、path、message。主要代码：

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

外部读取方的一般兼容策略允许忽略同版本新增的字段；pysim 采用更严格的策略，遇到未知字段也拒绝，以免漏掉新的模拟语义。

## 验证与对拍

```sh
uv run --project pysim --locked pytest
./tools/verify.sh pysim
./tools/verify.sh --native
PYSIM_PARITY_CASES=180 ./tools/verify.sh pysim
```

**规模与环境：**

- 默认 120 个随机会话，另有 35 个定点场景，每份两个回合；PYSIM_PARITY_CASES 只能设为不少于 120 的整数。
- 单独运行 pytest 找不到 Godot 时，对拍标为跳过并说明原因；verify.sh 明确要求 Godot、uv 和 Node.js，缺少时直接失败。Node.js 的路径可以用 SIM_FRONT_NODE 指定；单独运行 pytest 找不到它时，只跳过网页格式化 / 搜索的测试并显示原因。
- SIM_FRONT_GODOT 指定 Godot 可执行文件，规则与 Godot 验证相同。扩大规模或环境较慢时，可调 SIM_FRONT_PYSIM_TIMEOUT（Python 套件默认 600 秒）；Godot 的其他套件仍用 SIM_FRONT_TIMEOUT（默认 120 秒）。
- torch 测试按下文命令单独运行，不在默认验证里。

**随机与定点场景：** Godot 端的 [generate.gd](../tests/pysim_parity/generate.gd) 经事务创建有效场景，保存真实项目，再导出场景。

- 随机场景含 3–7 个位置随机的角色，改变地形格子、camera / 物品 / jump 的数量及检测帧；none / capture / fps 默认各 40 份，每份至少一个 behaviorTree 角色。覆盖四个模板与随机树、三种观测等级、loop / pingpong 路线、混合的控制方式、Quota 1–5、分数时刻、地形与门、检测、事件与定时规则、触发、拾取 / 摧毁 / jump / attack、Unicode 与控制字符，以及 cell_m 的边界。
- 九个规则定点逐字节覆盖：所有时机、条件和动作；重复时机只执行一次；文档与 Priority 顺序；多个 every 的间隔与次数上限；关门的成功、冲突与无变化；capture / fps 出局前的携带；区域的开局进入与出局离开；多通道、空 / 多字段和中文 / emoji / 控制字符的对外信号。
- 其他定点场景覆盖：同时抢格、拾取时抢同一目标、目标先被摧毁、跳跃终点被占、越界、切帧与定时规则、视野角落、跳过不可拾取的物品，以及同格 camera → object → terrain 的摧毁优先级。
- 交互规则的定点场景覆盖：同刻互相击倒、一步抓多个、逃方撞上捕方、掉落后重拾 / 摧毁并再次触发、分数时刻的自动结束、视野外锁定的攻击、攻击目标先出局、jump 与阻挡时的抓捕、等距目标的文档顺序、第一个致命攻击者与 Priority、记忆和 pingpong 巡逻；逃方进入多个捕方所在的格时只被文档顺序第一个捕方抓住；fps 同刻多人出局与掉落全部完成后，才执行检测退出与后续触发。
- 定点测试断言关键事件；完整运行再检查随机规则的占比、实际的模板 / 节点 / 观测覆盖和几何变化的统计。

**寻路与行为树轨迹：**

- 默认对拍包含 `behavior_navigation` 场景，核对散布全图的路线、守卫互相挡路、定时开关门、追击与逃跑，并把三条链路的结果与覆盖项写入 `.godot/navigation-perf/parity-summary.json`；这个场景单独登记，并加入协议覆盖清单。
- `navigation` headless 套件与 `test_navigation.py` 各自对一份冻结的参考实现做 100,000 次寻路和 10,000 次逃跑查询；基线输出和性能测量方法见[开发文档](development.md#行为树寻路缓存)。
- 另用实际的 Godot BehaviorRuntime 产生 115 条轨迹，每条 20 次决策，逐字节比较动作、运行路径和记忆，覆盖全部 17 种节点、超时 / 冷却 / 中断、同次重试、地图知识和四个模板。其中 timeout 的边界轨迹在 119 单位时仍 wait，恰好到 120 单位时改选 right，直接检验到期中断。

**两类对拍：**

- **内部链路对拍：** 测试夹具扮演面板，在两个端口分别接入真实的 tools/run_sim.gd（`--connect`）和 `python -m pysim connect`，先核对两者的 hello 与就绪行，再把同一串 JSON 行写给两个仿真进程，从 hello 开始逐字节比较两者发出的全部字节，并与进程内的 Session 比较。还覆盖命令行中能到达的协议错误（包括 eliminated；busy 属于面板）、不推进的批量接收、observe 非受控角色、end / reset / close 和多回合。
- **经面板对拍：** 面板以外部程序模式运行，分别接入两种仿真进程；同一个外部程序脚本（20 个随机 + 35 个定点，各两个回合，含分片、无效行和批量）经面板收到的全部字节与 Session 逐字节一致，也就与内部链路对拍的结果一致。同时检查多余的外部程序和仿真进程被拒，以及仓库的示例客户端只改端口就能跑完两回合。结果另写到 `.godot/pysim-gateway-parity/summary.json`。
- 文档中完整的协议示例也逐字节检查；schema.json 与 dump_schema.gd 的副本逐字节比较；导出 / 协议的版本号和浮点的位模式也单独核对。

**规则与信号的覆盖：**

- pysim.logic.IMPLEMENTED_TYPES 与 schema.logic 逐类核对相等。只在 schema 里出现、还没实现语义的类型，在加载时以 UPDATE_REQUIRED 拒绝，提示「pysim 需要更新」，路径到该行的 type。
- 完整对拍的覆盖要求从 schema 推导：每种时机都实际出现在 rule.cause，每种条件都实际完成判定，每种动作都实际调用执行钩子；只在场景中出现过的行不算运行覆盖。统计写入 logic_causes、logic_conditions、logic_actions。
- 信号对拍逐个检查事件的 name 与通道名称、key 序列与实例声明，并汇总 signal_features / signal_field_counts；完整运行要求实际覆盖空 / 多字段、多通道、同一规则向多个目标发送，以及中文 / emoji / 控制字符。

**互操作与失败现场：**

- 互操作测试通过编辑器的 Mod+E 和导出对话框生成文件，再用 export_scene.gd 导出同一个项目，核对两份文件的字节，并由 pysim 加载；编辑器导出的文件还会实际建立会话，运行 check / run 命令。
- 临时项目在 `.godot/pysim-parity/` 中创建并清理；每个成功会话的统计在 results/。失败时，failures/case-<seed>/ 保存两边的记录、第一处字节差异和用于复现的项目。任何对拍差异都会让测试失败。

## 传输性能

[benchmark_transport.py](../pysim/examples/benchmark_transport.py) 测量经 TCP 的决策往返吞吐，只依赖标准库，不导入 torch。

**测量方法：**

- 生成并核对已提交的 key-door 与 fps 示例，使用 seed=0 的随机合法动作和 world_state=true。
- 每套先预热，再计时，重复多次取中位数；回合自然结束后 reset，达到 60 tick 后 end / reset，这些往返都计入用时。排除进程启动、资源导入、项目生成和预热。
- 并行路径由一个客户端进程中的 K 个线程驱动，吞吐按全部线程完成的总墙钟时间计算。
- 「直连」路径由夹具扮演面板，只用来拆分面板本身的开销；外部程序在产品中仍只能经面板接入。
- 工具默认计时 3,000 次、预热 200 次。stdout 为完整的 JSON，stderr 为逐路径的进度；输出文件含每次的样本、消息摘要、机器版本和空闲 CPU 采样。使用空闲的 loopback 端口和临时的面板配置，保留 HOME 等原有环境，正常退出或出错都会回收自己启动的进程。基准要与 verify.sh 和训练分开运行。

**参考结果：** 测量环境为空闲的 Apple M5（10 核）、macOS 26.5 arm64、Python 3.12.13、Godot 4.7.2，没有并行的训练、verify.sh 或其他测试。单位为每秒的动作决策批次，两份示例每批都只有一个外部角色。结果包含客户端用标准库解析 JSON 和随机选动作的时间，没有策略网络，不能直接当作训练吞吐；较大的场景、慢的客户端和记录写盘都会改变结果。

pysim 路径（每套计时 1,200 次、预热 120 次，重复 3 次取中位数）：

| 路径 | key-door | fps |
| --- | ---: | ---: |
| pysim 直连夹具 | 6,482.7 | 6,473.9 |
| pysim 经面板 ×1 | 3,635.0 | 3,547.3 |
| pysim 经面板 ×4，合计 | 10,452.5 | 10,124.6 |
| pysim 经面板 ×8，合计 | 13,674.0 | 13,337.1 |

Godot 命令行运行器路径（每次计时 3,000 次、预热 200 次，3 次的中位数）：

| 路径 | key-door | fps |
| --- | ---: | ---: |
| Godot 直连夹具 | 2,952.2 | 3,184.3 |
| Godot 经面板 ×1 | 1,891.2 | 2,018.5 |

**Godot 运行器的等待与 CPU：**

- 等待时长为 `min(2 ms, 20 µs + 连续空闲时长 / 14)`；读入或成功写出（包括部分写入）后重新计时，输出未排空时始终只等 20 µs。每个引擎帧最多执行 128 轮空闲轮询，收到输入就返回；等待动作时跳过无事可做的 advance / send。编辑器宿主仍为每秒 4 tick。
- 连接后空闲 10 秒，Godot 运行器的 CPU 中位数为单核的 1.57%。
- 慢客户端（每次随机选动作前用 `perf_counter` 自旋固定时长，不依赖系统 sleep 的定时合并），key-door 场景；CPU 只计 Godot 运行器进程的 ps 累积时间差，不含客户端：

| 客户端每次计算 | 决策/秒 | Godot 运行器单核 CPU |
| --- | ---: | ---: |
| 1 ms | 704.85 | 25.84% |
| 5 ms | 177.86 | 8.18% |

- 大 hello：由事务生成 100×100 网格、16 层非独占地面和一个 formatInput 角色，合法的 hello 共 1,252,629 字节；从接受连接到收齐 LF 约 95.92 ms（不含 JSON 解析）。

**复跑：**

```sh
uv run --project pysim --locked python pysim/examples/benchmark_transport.py --steps 1200 --warmup 120 --repeats 3 --seed 0 --idle-seconds 10 --output .godot/transport-perf/benchmark.json
uv run --project pysim --locked python pysim/examples/benchmark_transport.py --godot-only --slow-ms 1 5 --large-hello --output .godot/transport-rl-polish/benchmark.json
```

- 第二条命令只测 Godot 路径，并加上慢客户端和大消息的测量。
- 与另一个版本比较时，用 `--runner-root /absolute/baseline-checkout` 同时选择 Godot 运行器及子进程使用的 pysim / gateway 源码（保留 HOME 等原环境），客户端和场景生成工具用当前版本。每次加 `--repeats 1`，基线与当前版本交替各执行 3 次。大 hello 不计入普通的动作吞吐；所有临时项目和进程都会自动回收。

## PyTorch 适配与批量环境

可选模块 `pysim.rl` 提供策略张量和批量环境。核心依赖仍为空：只导入 `pysim` 不会导入 torch；缺少 torch 时导入 `pysim.rl` 会给出安装命令。核心的默认 pytest 和 `verify.sh` 不收集 torch_tests，可选测试需要显式运行：

```sh
uv sync --project pysim --extra torch --locked
uv run --project pysim --extra torch --locked pytest pysim/torch_tests
uv run --project pysim --extra torch --locked python pysim/examples/train_fps.py --device cpu
uv run --project pysim --extra torch --locked python pysim/examples/train_fps.py --device mps --output .godot/pysim-rl/training-mps.json
uv run --project pysim --extra torch --locked python pysim/examples/benchmark.py --devices cpu mps
```

本机验证过 PyTorch 2.14.1 的 CPU 与 MPS；张量可以用 `device='cuda'` 放到 CUDA，但本机没有 CUDA 设备。仿真始终由 CPU 上独立的 Session 推进。设备的使用遵循 [PyTorch MPS 文档](https://docs.pytorch.org/docs/2.14/notes/mps.html)。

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

N 个环境复制同一个有效的 Scene；A 是它的 formatInput 角色数，槽位按 Priority 固定，角色出局不挤占槽位。每张地图建立自己的 BatchEnv。ObservationBatch 的字段如下，所有张量都在所选的 device 上：

| 字段 | 形状 / dtype | 含义 |
| --- | --- | --- |
| grid | [N,A,36,H,W] / float32 | y、x 格子通道；每个角色独立编码 |
| features | [N,A,108] / float32 | 自身、公共规则与合法观测的向量特征 |
| action_mask | [N,A,9] / bool | observation.actions 中各动作的 enabled；未列出的为 false |
| needs_action | [N,A] / bool | 当前 request 是否要求该角色提交动作 |
| present | [N,A] / bool | 该固定槽位的角色是否仍在场 |
| time、episode | [N] / int64 | 当前的仿真整数单位、回合号；60 单位为一 tick |

**提交动作：** `step` 接受 int64 的 [N,A]。

- 需要决策的槽位必须选 enabled=true 的编号，其余槽位必须为 -1。
- 全部环境的输入先检查再推进：错误的 dtype / 形状 / 编号、被屏蔽的动作或多余的提交都直接报错，其他环境也不会推进。
- 忙碌但在场的角色仍有观测和可用动作，只是 needs_action=false；不能只凭 action_mask 判断是否可以提交。
- 出局槽位的网格、向量与动作掩码全部为零。
- 移动的掩码照协议保持 enabled，不替策略预判越界或阻挡。

| 编号 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| ACTIONS | up | down | left | right | wait | pick | destroy | jump | attack |

### 权限与网格通道

ObservationEncoder(scene, actor_id).encode(observation, elapsed=0) 返回单个角色的 grid、features、action_mask。它只读取网格大小、公共的 rule、自身的静态属性和该角色的观测：

- local 的初始地图通道为零；map 读取开局的非角色地图；global 再读取 observation.global。
- 其他角色一律不进入初始地图通道。
- 各策略分别处理自己的 [N,A] 切片；拼接其他角色或 infos 中的世界数据，属于集中式 critic 的输入。

通道是固定的、有损的策略表示：

- 格子集合用 1 表示存在，多层重合取并集；health 通道为该格其他角色的 health / 初始 health 之和；route_wait 为该格路线停留 tick 之和。
- 字符串、对象 ID、完整的事件 payload、camera 帧号和树的文本都不编码进通道；原始消息仍然保留。

完整的通道顺序：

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
| 25 | map_area | 开局 area 格 |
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

向量特征的顺序与归一化如下。规则不是 fps 时，health / has_health 为 0；last_action 为空时，last_success 与全部 last_* 为 0。

| 索引 | 特征 | 值 |
| --- | --- | --- |
| 0–1 | time_ticks、elapsed_ticks | 整数时间 / 60、距自身上次请求的单位 / 60 |
| 2–3 | x、y | 坐标 / max(1, 宽或高 - 1) |
| 4–8 | quota、health、has_health、carried、faction_red | quota/5、health/初始 health、是否 fps、携带数量、是否红方 |
| 9–12 | facing_up/down/left/right | 当前朝向 one-hot |
| 13–15 | level_local/map/global | 观测等级 one-hot |
| 16–19 | vision_range、vision_angle、awareness_range、independent_occupy | range/max(H,W)、angle/360、awareness/max(H,W)、bool |
| 20–21 | has_last_action、last_success | 上一动作存在 / 成功 |
| 22–25 | event_action_success、event_action_failure、event_enter、event_exit | 本次自身 observation.events 中相应事件的数量 |
| 26–57 | layer_0 … layer_31 | 自身 collision_layer 的各 bit；完整保留高位 |
| 58–89 | mask_0 … mask_31 | 自身 collision_mask 的各 bit |
| 90–98 | cost_up … cost_attack | 按 ACTIONS 顺序，当前 cost/100；未列出的为 0 |
| 99–107 | last_up … last_attack | 上一动作 one-hot |

**通道的含义补充：**

- map_* 始终描述开局地图；seen_* 描述当前可见的状态。
- global_terrain 从初始地形减去 global.terrain.destroyed；global_terrain_blocked 再去掉当前 open 的地形，成功关门后阻挡通道会重新出现。
- local / map 不读取视野外的运行变化，适配器也不额外建立历史地形记忆；需要记忆的策略可以使用循环网络。
- home、route 与 route_wait 来自自身的静态属性，所有等级都允许使用。

### 回合、时限与奖励

**时限：** `max_time` 是正整数的仿真单位或 None，在该时刻精确截断。

- 截断前，所有已到期的动作、行为树决策和世界事件照常完成；尚未完成的动作不会提前结算。
- `terminated[N]` 表示全部外部角色自然出局，`truncated[N]` 表示达到时限；同一时刻两者都成立时，自然出局优先。
- 时限沿用协议的 client-ended 消息，truncated 单独标记，不增加协议字段。

**StepResult** 包含下一次的 observation、rewards[N,A]、terminated[N]、truncated[N] 和 infos。每项 info 有原始的 message、world（events / state）和 advanced。

- 自动 reset 时，observation 已经是下一回合的；info.final_observation 保留 [1,A,…] 的最终张量，info.reset_message 保留完整的初始请求。终局的奖励和事件只计算一次。
- 关闭自动 reset 后，已结束环境的后续 step 需要全部为 -1，该行 message=None、events=[]、advanced=false，奖励为零；没结束的其他环境继续推进。
- `reset(indices=None)` 重建全部或指定的环境，其他环境不变。

**奖励：** 可以传入 `reward(context)`，为每个固定槽位返回一个有限数值，也可以返回一维的 torch 张量。

- RewardContext 含 env_index、controlled、previous / message、world、terminated / truncated；消息和世界都是独立的副本。
- 回调只在环境实际推进时调用，异常直接抛出。
- 核心仿真不计算奖励。示例中的 fps_reward 对攻击、击倒、受击、出局和耗时给出一种可替换的定义。

### 示例训练与性能记录

**钥匙开门：** [钥匙开门场景](../pysim/examples/key_door.simscene.json)由 [Godot 事务生成器](../tests/pysim_parity/key_door_example.gd)创建。

- 12×8 地图中，x=6 的竖墙在 (6,4) 留了一扇门。队员从 (1,6) 出发，到 (2,1) 拾取钥匙后开门，再到 (10,1) 触发「到达目标」信号。
- 角色使用 formatInput、map 观测和 Quota 1，方向、wait 和 pick 都耗时 1 tick。
- 最优解是 21 次决策，目标信号在 time=1260 发出，字段为 `[{"key":"目标","value":"目标点"}]`。外部程序识别到信号后发 end 并等待 ended；60 tick 的回合上限由外部程序自己设置。

在仓库根目录生成可以在编辑器中打开的真实项目，命令会打印 project、uid 和 export 的路径：

```sh
godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- "$PWD/.godot/examples/key-door"
uv run --project pysim python -m pysim check pysim/examples/key_door.simscene.json
```

在编辑器里打开生成的目录后，可以按[使用说明的示例场景](instruction/usage.zh.md#f-示例场景钥匙开门)人工运行或接入外部程序。默认测试检查：提交的文件与真实导出的字节相同；关门时挡路；拾取时按 action → rule → open 的顺序；目标信号；并通过真实内核的状态搜索证明不存在少于 21 步的解。最优序列在 Godot 命令行运行器、pysim connect 和进程内 Session 上逐字节对拍。

**fps 训练示例：** 附带的 [fps 场景](../pysim/examples/fps.simscene.json)由 [Godot 夹具](../tests/pysim_parity/rl_example.gd) 经事务生成，默认对拍检查提交的文件与真实导出的字节一致。

- 5×5 地图中，一个外部角色对抗一个带 cooldown 的行为树射手。
- 训练脚本使用按掩码采样的 actor-critic，回合最长 5 tick；自然结束和达到时限时，示例的回报递推都不再 bootstrap。
- 输出 JSON、CSV 曲线和 .pt 参数，默认放在 `.godot/pysim-rl/`。

训练结果（Apple M5 / macOS 26.5 arm64，PyTorch 2.14.1、Godot 4.7.2，单个 torch CPU 线程；seed=7、16 个环境、rollout=8、150 次更新，随机策略与训练后各评估 128 回合）：

| 设备 | 随机平均回报 | 训练后贪心平均回报 | 训练决策/s（含网络和更新） |
| --- | --- | --- | --- |
| CPU | -1.7613 | 5.5500 | 2,966.9 |
| MPS | -1.7449 | 5.5500 | 1,021.8 |

![CPU 与 MPS 的示例回报曲线](images/python-sim-training.png)

曲线是最近 100 个完成回合的平均回报；这组结果只描述这个附带的小场景。

**benchmark.py：** 扮演面板，让 Godot 命令行运行器以 `--connect` 接入它监听的空闲端口，收到接入结果后开始交换。它先比较 100 个决策批次中仿真发出的全部字节，再单独计时 Python JSON 行接口和 Godot TCP 两条路径（每次预热 20 批次、计时 300 批次，重复 3 次取中位数，world_state=true；不含 Godot 进程启动、导入和项目生成）。两条路径都含 JSON 编码 / 解码，Godot 另含 TCP 和宿主轮询，所以两者之比不是两套内核纯计算速度之比。当前的传输吞吐以上文「传输性能」的结果为准。

**批量环境吞吐：** 用相同场景、固定的 wait 策略和 5 tick 自动 reset 测量，计入字典协议、CPU 仿真、张量打包和设备传输，不含网络训练；计时前后同步 GPU（[MPS synchronize](https://docs.pytorch.org/docs/2.14/mps.html#torch.mps.synchronize)）。

| 设备 | N=1 环境决策/s | N=16 环境决策/s | N=64 环境决策/s |
| --- | --- | --- | --- |
| CPU | 4,835.4 | 4,793.4 | 4,653.6 |
| MPS | 373.2 | 1,626.3 | 1,816.3 |

### GPU 向量化可行性

目前张量和策略网络可以放在 GPU 上，N 个 Session 在 CPU 上逐个推进。在上面的小场景中，CPU 上的张量环境更快；MPS 的批量放置摊薄了一部分传输和调度开销。以下是根据实现结构和实测做的分析：

- 整个内核向量化，需要把节点、格子、携带物、目标和行为树状态编译成固定容量的张量，稳定 ID 映射为索引。事件需要有序的缓冲和明确的溢出拒绝策略，不能静默丢事件。
- 不同的 Quota 和耗时需要各自的决策时刻掩码。Priority 的动作结算、文档顺序的平局、capture 立即检测和 fps 批量出局后再检测，都要保持现在的顺序；无序的并行归约会改变结果。
- 树的分支、持久状态、BFS、视野遮挡和地图变化，使各环境的控制流不同。矩阵化可能减少并行的收益；网格和实体变多还会增加临时张量的开销，需要另外测量。
- 核心视野使用双精度计算，MPS 不支持 float64；改成 float32 会危及边界判断和逐字节一致。CUDA 路径也要验证数值和稳定的顺序。JSON 字符串、消息文字和 Grisu2 编码仍需在 CPU 端处理。

完整的 GPU 内核必须先通过现有的对拍和错误注入测试；目前提供的是 CPU 仿真上的张量适配与批量调用。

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
| rl.encoding、rl.environment | 角色权限内的张量、动作掩码与独立 Session 的批量调用；奖励由外部回调计算 |

**同步要求：** 修改导出 / schema、调度、动作、占位、视野、检测、事件、定时规则、行为树、规则、观测或协议时，必须在同一任务中同步 pysim 和测试、扩展对拍，并通过 verify.sh；纯编辑器的改动在计划中注明不涉及。正式约定见 [AGENTS.md](../AGENTS.md#python-仿真同步)。

**规则与信号的加载：**

- 规则加载从 schema.logic 读取类别、行类型和参数描述，并核对 pysim 已实现的类型；未知或尚未实现的类型报「需要更新」。
- signalFormatOut 导出 name 和 fields 声明。payload.fields 的 key 与顺序必须按 schema 的 keys_from 与目标通道实例比较：缺少、多出、改名没同步或顺序错误都报 SIGNAL_FIELDS，路径到第一个不一致的 key；字段值仍是文本。
- signal 事件的 name 取通道名称，字段按声明的顺序，空字段也照常发送。
- 默认的真实对拍包含 signal_fields 定点：同一规则向多个通道发送，覆盖空 / 多字段、顺序、中文、emoji 和控制字符。
- 规则和信号字段的限制、世界事件的顺序见[规则与通道](scene_format.md#规则与通道)和[协议 v5](sim_protocol.md)。
