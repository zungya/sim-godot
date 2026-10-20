# Python 原生仿真 pysim

[文档导航](README.md) · [场景格式](scene_format.md#外部读取与校验) · [协议 v3](sim_protocol.md) · [开发与验证](development.md)

pysim 在 Python 进程内读取编辑器导出的 sim-scene 6 文件，使用与 Godot 命令行相同的 sim-protocol 3 消息。核心仅依赖 Python 标准库，不启动 Godot、不写项目、不计算奖励。Godot 仅用于开发时的自动对拍。节点 / 项目版本仍为 7；每 tick 60 整数单位。

当前完成阶段 1–2：严格加载校验、完整调度与标准动作、占位、视野、检测、事件、timer、开门、拾取、摧毁、jump、行为树、none / capture / fps 规则、观测与消息接口。directInput 在 Python 中原地 wait，formatInput 由调用方决策，behaviorTree 自动行动；至少要有一个 formatInput 才能建立会话。PyTorch 适配、训练与性能记录属于阶段 3，当前没有 torch 依赖。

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

其他 Python 工程可使用 `uv add --editable /absolute/sim-front/pysim`。pysim 只读取导出文件，不读取编辑器项目目录，也不提供 Python TCP 服务端。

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

hello 返回单个字典；start、actions、observe、end、reset、close 返回消息字典列表。成功 actions 不另发确认，由便捷接口直接推进到下一次请求；出错返回 error，保持原待决策批次。错误顺序、中文 message、字段顺序、事件游标和观测权限遵守命令行协议。reset 保留 world_state 选择并增加 episode，完整重建内核和游标；close 后忽略后续输入。

两个通用接口包含同一宿主推进步骤：

- `exchange(message: dict) -> list[dict]`：字典消息。
- `exchange_line(line: str | bytes) -> list[str]`：UTF-8 JSON 行消息，返回含末尾 LF 的消息行，可直接与 TCP 客户端记录比较。无效 UTF-8 和 JSON 同样返回协议 error。

行接口每次接收一条物理行，末尾 LF 可省略；有 LF 时先去掉这一个行终止符，保留 CRLF 中的 CR。随后复现 SimulationServer 的既有解码顺序：先校验整行 UTF-8（包括 NUL 后的字节），去掉一个行首 BOM，再在第一个原始 NUL 处截断，最后严格解析 JSON；str 输入执行相同规则，无效代理项视为无效 UTF-8。因此 `{"type":"end"}` 后的 NUL 和尾随内容会被忽略，字符串内部的原始 NUL 则截断成不完整 JSON。文件加载 parse_scene / load_scene 不使用这层传输解码，仍拒绝原始 NUL 和行首 BOM。

需要复现一轮接收多个客户端消息的宿主时，使用 `receive(message)` 或 `receive_line(line)`，接收阶段不自动推进，然后统一调用 `advance()`。例如先 receive 有效 actions，再 receive observe，会收到 not_waiting；随后 advance 才生成下一条 request。这与 Godot 一次 TCP 收取中的批量消息一致。一次调用只提供一个 JSON 值，不能把多条行拼成一个输入值。

`Scene(data)` 在字典边界执行完整校验；`parse_scene(text_or_bytes)` 解析文本，`load_scene(path)` 读取文件。Scene.export、hello、观测及消息均返回独立快照，不与输入数据或内核共享可变容器。不要直接修改 Session 的内核运行状态。

## 行为树与交互规则

每个 behaviorTree 角色持有独立的节点状态、运行路径、路线游标、冷却、last_enemy 记忆和地图知识；共享同一棵树也不共享运行状态。local 只更新当前可见地形，map 从开局地形开始且只更新可见变化，global 从世界地形变化重建。评估器只读取角色观测与允许的静态资料。寻路按 up / down / left / right 的固定顺序处理可执行方向，无路时忽略临时占位再找路；追击、逃跑和等距选择遵循 Godot 顺序。完整节点契约见[行为树](behavior_tree.md)。

capture 在移动或 jump 完成后检查尝试到达的格子，即使动作被占位阻挡也可能抓捕，立即取消出局者动作、掉落携带物并更新检测。fps 共享 attack，以真实视野选最近敌人，等距按文档顺序；提交锁定目标，完成时只检查目标是否仍在场。当前时刻的全部动作结算后按 Priority 统一处理 health 为 0 的角色，允许同刻互相击倒；首次致命攻击者保留。health 按协议固定顺序出现在 self / seen / global / world 字段中。详见[交互规则](interaction_rules.md)。

全部 formatInput 角色出局时，Session 在该时刻结算结束后直接返回 reason=eliminated 的 ended，包含尚未发送的世界事件以及可选 state；不会发送空 request。仍在等待的会话 observe 已出局角色返回 eliminated。reset 清空规则 health / 致命来源、出局、掉落、行为树状态与观测游标，重新发送开局请求。

## 严格加载、编码与错误

加载按[外部读取与校验](scene_format.md#外部读取与校验)检查七个顶层字段、UUID v4、节点身份 / parent、名称、sim / requires 属性集合、全部 kind 与范围、引用 / payload、数量 / unique、格子边界 / 重复 / 排序、路线、行为树结构及跨节点占位。导出必须完整，不补默认值；未经选用的 terrain 条件属性也不能混入。全 32 位掩码保留。对象与数组顺序保留，动作按标准顺序规范化。

JSON 拒绝注释、尾随逗号、解码后重复键、非标准数字、未转义控制字符、无效 UTF-8 / Unicode 代理项、超过 64 层嵌套及值后多余内容；区分整数和浮点记号，整数保持 int64。数值属性有限且绝对值不超过 1e15，并受 schema 更严格的范围约束。名称长度按码位计，空白判断裁剪 U+0000–U+0020；custom_properties 的 key 首尾空白与 Godot 的 PCRE2 UCP 相同，固定为 26 个字符：U+0009–U+000D、U+0020、U+0085、U+00A0、U+1680、U+180E、U+2000–U+200A、U+2028、U+2029、U+202F、U+205F、U+3000。这里包含 Python 当前 Unicode 空白分类不含的 U+180E。

编码保留插入顺序与 Unicode；标准控制字符使用 `\b \f \n \r \t`，其余用小写 `\u00xx`。浮点使用与 Godot 4.7 相同的 Grisu2 数字和科学计数阈值，例如 `1e+15`、`1e-05`，负零输出 `0.0`。算法来源与许可证在 [第三方说明](../pysim/THIRD_PARTY_NOTICES)。

Godot 4.7 的既有字符串解码把合法转义 `\u0000` 映射为 U+FFFD（�），pysim 为保持协议逐字节一致而复现这一点；严格 JSON 文件读取仍拒绝原始未转义 NUL，行接口则先经过上文的传输解码。编码器对 Python 字符串中的 NUL 输出标准 `\u0000`；读回时遵循上述 Godot 字符串行为。其他 ASCII 控制字符可往返，名称和 notice 的 CR / LF 仍按名称规则拒绝。这不是新增的 Godot 解析修订。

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

默认 120 个随机会话，另有 26 个定点场景，每份含两个回合；PYSIM_PARITY_CASES 只能设为不少于 120 的整数。单独运行 pytest 找不到 Godot 时，对拍标为跳过并说明原因；verify.sh 明确要求 Godot，缺少 uv 时也直接失败。可用 SIM_FRONT_GODOT 指定可执行文件，规则与 Godot 验证相同。扩大规模或慢环境可调 SIM_FRONT_PYSIM_TIMEOUT（Python 套件默认 600 秒）；Godot 其他套件仍使用 SIM_FRONT_TIMEOUT（默认 120 秒）。torch 测试不在当前日常验证中。

Godot 端 [generate.gd](../tests/pysim_parity/generate.gd) 经事务创建有效场景，保存真实项目，再导出场景。随机场景包含 3–7 个随机位置的角色，改变地形格子、camera / 物品 / jump 数量及帧；none / capture / fps 默认各 40 份，每份至少一个 behaviorTree 角色。覆盖四个模板与随机树、三种观测等级、loop / pingpong 路线、混合控制方式、Quota 1–5、分数时刻、地形 / 门、检测、事件 / timer、触发、拾取 / 摧毁 / jump / attack、Unicode / 控制字符及 cell_m 边界。定点场景验证同时抢格、拾取抢同一目标、目标先被摧毁、跳跃终点被占、越界、切帧 / timer、视野角落、跳过不可拾取物品，以及同格 camera → object → terrain 的摧毁优先级。阶段 2 另加同刻互相击倒、一步多抓、逃方撞捕方、掉落后重拾 / 摧毁并再次触发、分数时刻自动结束、视野外锁定攻击、攻击目标先出局、jump / 阻挡抓捕、等距目标的文档顺序、首次致命攻击者与 Priority、记忆和 pingpong 巡逻；另有逃方进入多个捕方同格时只被文档顺序首个捕方抓捕，以及 fps 同刻多人出局 / 掉落全部完成后才执行检测退出与触发链。定点测试断言关键事件，完整运行再检查随机规则占比、实际模板 / 节点 / 观测覆盖和几何变化统计。

另外使用实际 Godot BehaviorRuntime 产生 115 条各 20 次决策的轨迹，逐字节比较动作、运行路径与记忆，覆盖全部 17 种节点、超时 / 冷却 / 中断、同次重试、地图知识和四个模板。timeout 边界轨迹在 119 单位时仍 wait，恰好到 120 单位时改选 right，直接检验到期中断。

Python 启动真实 tools/run_sim.gd，用同一串 JSON 行与 pysim 会话交换，从 hello 开始比较全部服务端字节。还覆盖命令行中可达的协议错误（包含 eliminated；busy 属于 TCP 连接层）、不推进的批量接收、observe 非受控角色、end / reset / close 和多回合。文档的完整协议示例逐字节检查；schema.json 与 dump_schema.gd 的副本逐字节比对；导出 / 协议版本号和浮点位模式也单独核对。

互操作测试通过编辑器的 Mod+E 和导出对话框生成文件，再用 export_scene.gd 导出同一项目，核对两份文件字节并由 pysim 加载；编辑器导出还会实际建立会话，运行 check / run 命令。

临时项目在 `.godot/pysim-parity/` 创建并清理；每个成功会话的统计在 results/。失败时 failures/case-<seed>/ 保存两边记录、第一处字节差异及复现项目。任何对拍差异都会使测试失败。

## 模块对应与同步

| pysim 模块 | Godot 对应 |
| --- | --- |
| json_text、_numbers | StrictJson 语法、JSON / Grisu2 编码 |
| scene、schema.json | SceneExport.schema、PropertySpec、SceneRules、BehaviorTreeData 的格式边界 |
| cells | CharacterVision、CellOccupancy、网格边界 |
| kernel | Simulation 的调度、动作、检测、事件、统一出局 / 掉落 |
| behavior | BehaviorRuntime、BehaviorNavigation 的观测驱动评估与确定性寻路 |
| rules | NoneRule、CaptureRule、FpsRule 的共享动作与结算钩子 |
| observation | SimulationObservation 的角色与世界投影 |
| protocol | SimulationProtocol 与命令行宿主的 receive / advance 生命周期 |
| __main__ | check / run 入口，run 策略对应 sim_client_example.py |

以后改导出 / schema、调度、动作、占位、视野、检测、事件、timer、行为树、规则、观测或协议，必须在同一任务中同步 pysim 和测试、扩展对拍并通过 verify.sh；纯编辑器改动在计划中注明不涉及。正式约定见 [AGENTS.md](../AGENTS.md#python-仿真同步)。
