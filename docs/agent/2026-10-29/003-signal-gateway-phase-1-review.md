# signal-gateway：阶段 1 验收

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1）；R1 为现行文档残留（纯文案），由 Claude Code 直接修复后关闭（见 [004 修复记录](004-signal-gateway-claude-fix.md)）
- 依据：[计划](001-signal-gateway-plan.md)（交接时的提交 ca2ccab）的阶段 1、用户流程 1–4、P1–P7、P14 与 AC1.1–AC1.9；[Codex 阶段 1 执行汇报](002-signal-gateway-phase-1-execution.md)
- Git 基线：ca2ccabe789fcabeec63ecae8a70e36225f9887f
- 审查目标：d709f918139fa6e3ef7809931f9c99bfbdca9795（signal-gateway 阶段 1 执行提交）
- 下一接手者：用户（R1 修复提交后，可向 Codex 下达阶段 2 执行指令）

## 审查范围

ca2ccab..d709f91 的 84 个文件：

- **核心：**
  - NodeTypes 删除 noticeCli、signalCli，登记 signalFormatOut（name、fields），signal_payload 的 fields 用 keys_from 指向通道实例的 fields；
  - 新增 SignalFields：比较键序、按同名字段重排、按表单给出的原行同步；
  - SceneRules 增加 SIGNAL_FIELDS；SceneOps 增加 set_signal_fields、set_signal_target、create_signal_target；
  - Simulation 的 signal 事件与日志；版本升为 9 / 9 / 8 / 5；规则参数补中文标签。
- **编辑器：**
  - KeyValuesEditor 提交原行对应关系，并增加「字段名固定、只改值」模式；
  - Inspector 修改通道字段时经 SceneOps 同步引用动作；LogicRowsEditor 切换 / 新建通道改用 SceneOps；
  - EditorContext 为没有草稿的引用规则补上诊断行号。
- **pysim：** schema 副本；加载校验增加键序检查；内核事件；新增 test_signal_fields 与 signal_fields 定点；对拍统计信号覆盖。
- **测试与文档：** 新增 signal_gateway（48 项）与 signal_gateway_ui（31 项）并登记 verify.sh；更新已有夹具、断言与正式文档。

逐行阅读差异，对照计划阶段 1 的条目与 AC1.1–AC1.9。另做五项独立核对：

1. 重跑 `./tools/verify.sh --native` 与 torch 测试。
2. 自写 native 探针：用真实点击和键入走完用户流程 1–4，逐步撤销到初始字节再重做，截取两种窗口尺寸，再经编辑器运行与协议核对结果。
3. 独立对拍：自写随机项目生成器与客户端策略，比较真实命令行运行器与 pysim。
4. 加载差分：以 Godot 的 NodeCodec + SceneRules 为裁判，比较变异导出的接受 / 拒绝判断与错误位置。
5. 错误注入：pysim 注入跑默认 pytest，Godot 注入跑相关套件。

## 结论

通过。AC1.1–AC1.7 与 AC1.9 全部满足。AC1.8 的正式文档主体已更新，但几处现行文档仍有旧版本号和旧通道说法（R1）。R1 只涉及文字，由 Claude Code 直接修复后关闭，不需要返工。阶段 1 完成，可以进入阶段 2。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | 满足。NodeCodec / ProjectStorage / SceneExport / SimulationProtocol 为 9 / 9 / 8 / 5，空项目指纹与 F5 预览为 v9，schema 的 node_version=9、export_version=8。旧版本（8、10、9.0、"9"、null）明确拒绝；项目管理页显示「仅支持 sim-project 格式版本 9。」且不打开项目；pysim 拒绝导出版本 7 |
| AC1.2 | 满足。signal 下只登记 signalFormatOut（对外信号），属性恰为 name、fields，两项 sim=true，fields 默认 []，没有数量上限，树菜单只剩「对外信号」。noticeCli、signalCli 与 notice 事件已从登记、模板、schema、导出、协议、pysim 和 Simulation 中删除，类型改回 noticeCli / signalCli 的导出在 Godot 与 pysim 都被拒绝。现行文档的残留说法见 R1 |
| AC1.3 | 满足。payload 恰为 fields，键序由 keys_from 指向目标通道实例的 fields。SceneRules 与 pysim 都报第一个不一致的 key，缺少、多出、顺序错、改名未同步、目标通道字段已变都拒绝，诊断带通道名称和规则原文中的行号。失败不改模型与历史；声明与动作值深度冻结，第二次保存字节不变 |
| AC1.4 | 满足。Inspector 的增删、改名、排序与修改默认值都经 SceneOps.set_signal_fields，在一个事务内同步全部引用动作：新增取默认值，删除移除对应值，改名和排序保留值，只改默认值时规则节点的身份都不变。一次撤销 / 重做恢复全部节点身份。对应关系由表单操作显式给出，不按键名或位置猜测。Script 只改通道时整体拒绝，定位到引用规则的具体 key 与行号，草稿保留 |
| AC1.5 | 满足。发送行用固定字段模式：字段名只读，没有增删和排序按钮，只能改值。切换通道时同名字段保留值，其他字段取新默认值，按新声明排序，占一个撤销步骤。快速新建对外信号、「发送到此通道」模板、反向引用、转到与删除保护正常；规则参数显示中文标签，如「通道」「间隔 tick」「阵营」「地形」。960×600 与 1440×900 不溢出 |
| AC1.6 | 满足。world.events 不再有 notice。signal 的字段依次为 time、kind、actor、source、rule、name、fields：name 取通道名称，fields 按声明顺序，没有字段时为 []；角色观测仍只有 action / enter / exit。Output 与运行页签显示「规则「X」→「通道」：key=value, …」，没有字段时只显示到通道名。sim_protocol 的事件表与示例已同步 |
| AC1.7 | 满足。pysim 的加载校验、内核事件与 Godot 逐字节一致，独立核对见下文。默认对拍为 120 个随机、35 个定点会话；signal_fields 定点让同一规则发往三个通道，覆盖 0 / 2 / 3 个字段、字段顺序，以及键和值中的中文、emoji、控制字符，完整运行会断言这些覆盖。rl 示例已重新生成，torch 36 项通过 |
| AC1.8 | 基本满足。scene_format、sim_protocol、python_sim、README、architecture、development、roadmap 与 AGENTS.md「新增逻辑规则类型」已更新，链接有效；残留见 R1 |
| AC1.9 | 满足。`./tools/verify.sh --native` 全部通过，两个新套件已登记；汇报中的检查数与对拍规模与复跑结果一致；`git diff --check` 通过 |

### 用户流程探针

探针是一个 native VerifySuite，只用真实控件操作：

1. 在 Signal 右键：菜单只有「对外信号」。新建后命名「目标」，用「添加」与键入声明 team=red、points=0。
2. 新建规则「得分」，添加「每隔 N tick」与「发送信号」。发送行自动选中「目标」并带出默认值；字段名只读，没有增删 / 排序按钮。键入 blue、10。
3. 点「转到」回到通道，用「发送到此通道」模板再建一条规则，填 team=红方😀，并补上时机。
4. 在通道把 points 改名为 score：两条规则的值都保留，一次撤销恢复通道和两条规则，重做再次生效。再添加字段并命名 note：两条规则都补上空默认值。
5. 运行：Output 与运行页签显示「规则「得分」→「目标」：team=blue, score=10, note=」，模板规则的一行也在。导出后经 SimulationProtocol 执行，world.events 有两个 signal，字段顺序、name、source、rule 与值都正确；角色观测中没有信号。

结果：26 项全部通过。共 20 个撤销步骤，逐步撤销恰好回到初始字节，重做恢复编写后的字节。两种尺寸的截图中，通道的字段列表、规则的发送行（「通道」「字段值」、固定字段名与值输入）和规则组都不溢出。

### 独立对拍

- **场景：** 改写 logic-rules 阶段 1 验收用的生成器的通道部分：
  - 每个项目 0–4 个对外信号通道（依次 12 / 33 / 29 / 31 / 15 个项目），每个通道声明 0 / 1 / 2 / 3 / 5 个字段；
  - 字段名与值含中文、emoji、引号、反斜杠与控制字符，值还会取空串或 256 个码位的长文本；
  - 每条规则 0–4 个动作，随机发往任意通道。共 120 个项目、472 个发送动作，其中 51 条规则发往多个通道。
- **结果：** 120 个会话全部一致，共 18,368 行服务端消息。
  - signal 事件 3,128 个，字段数 0 / 1 / 2 / 3 / 5 都出现；同一次规则执行发往 1 / 2 / 3 个不同通道的分别有 1,468 / 406 / 52 次。
  - 逐个核对每个事件：字段顺序为 time 到 fields，name 等于通道名称，key 序列等于 hello.scene 中的声明。

### 加载差分

从 46 个含发送动作的导出生成 6,923 个变异：

- **payload：** 缺首 / 尾字段、清空、首尾多出、交换、反转、轮转、首 / 尾改名、大小写变化、é 改为分解形式、重复键、首尾空白。值取 256 / 257 个码位（含 emoji）、换行、回车、U+2028、制表符、空串和非文本。行缺 key 或 value、多属性、不是对象；fields 不是数组；旧格式（name + fields、message）与多余属性。
- **目标：** 改到其他通道（键相同或不同）、不存在的 id、规则节点、大小写不同、空引用。
- **通道声明（目标通道字段已变）：** 改名、删首 / 尾、清空、追加、前插、交换、只改默认值、重复、64 / 65 码位的键、257 码位的默认值、100 / 101 行、不是数组。没被引用的通道也做同样的变异。
- **通道节点：** 缺 fields、多属性、改名，以及类型改回 noticeCli / signalCli。

接受 / 拒绝判断有 3 组不同，都来自裁判脚本的局限：

- 导出版本改为 7：裁判把导出重建为节点文本，不读导出版本；pysim 拒绝，符合预期。
- 通道缺 fields：Godot 读取磁盘节点时按规则补默认值，导出读取方按契约拒绝。

排除这两类后没有差异。SIGNAL_FIELDS 的首个错误位置（节点与 key 路径）在其余 1,882 例中全部一致。

### 错误注入

- **pysim（16 种，全部被默认 pytest 检出）：**
  - 事件 9 种：name 取通道 id 或规则名、字段反转、按 key 排序、丢弃空值、改用通道默认值、空字段时不发送、同一规则对同一通道只发一次、多加字段。由 logic_pick、signal_fields、logic_detection 定点在 7–11 秒内检出。
  - 加载 7 种：不查键序、只比较集合、只比较长度、只查第一个、允许缺少、允许多出、路径差一。由 test_signal_fields 检出。
- **Godot（13 种，全部被相关套件的对应断言检出，没有一例由脚本错误造成）：**
  - 校验 3 种：SceneRules 不查键序、只比较长度不比较键名、允许多出字段。由 signal_gateway 的路径 / 行号断言和 signal_gateway_ui 的 Script 拒绝检出。
  - 同步 5 种：全部重置为默认值、按位置而非原行对应、修改默认值时改写已有动作、排序时值不随字段移动、Inspector 不经同步直接修改。由 signal_gateway 的事务断言和 signal_gateway_ui 的真实操作检出。
  - 切换与表单 2 种：切换通道不保留同名值、发送行字段名可编辑。由 signal_gateway、signal_gateway_ui、logic_templates_ui 与 logic_editor_ui 检出。
  - 运行与诊断 3 种：没有字段时仍加冒号、事件 name 取通道 id、没有草稿的规则诊断缺少行号。由 signal_gateway 与 signal_gateway_ui 检出。

## 问题与处置

| ID | 位置、复现与证据 | 预期 / 验收方式 | 负责者 | 状态 |
| --- | --- | --- | --- | --- |
| R1 | 现行文档仍有旧版本号或已删除通道的说法。汇报所说的「现行文档无旧类型残留」只检查了类型 id，没有检查中文名称与版本号：①`README.md:97`「可开关门、输出终端文字或自定义信号」；②`docs/architecture.md:171` 只改了协议号，成为「协议为 v5，场景导出为 v7，节点 / 项目为 v8」；③`docs/scene_format.md:106`「v8 磁盘缺失时补默认值」，现在 v8 节点已被拒绝；④`docs/interaction_rules.md:19、21`「节点 / 项目为 v8」「sim-scene 为 v7」；⑤`docs/development.md:205`「八个规则定点……自定义信号」，规则定点现为 9 个（含 signal_fields）；⑥`docs/python_sim.md:103`「新增八个规则定点」；⑦`pysim/src/pysim/protocol.py:1` 的模块说明仍写 sim-protocol v3（早于本阶段） | 改为当前版本 9 / 9 / 8 / 5、对外信号与九个规则定点；只改文字，不改行为 | Claude Code | 直接修复（纯文案），见 004 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head d709f91）：
  - 61 个 headless、37 个 native 共 98 个 Godot 套件，11,150 项检查全部通过；
  - signal_gateway 48 项，signal_gateway_ui 在两种模式下各 31 项；
  - pytest 483 项通过，用时 155.5 秒；本轮 100 个日志中没有 SCRIPT ERROR / ERROR，整轮 8 分 06 秒，与汇报一致。
- 默认对拍：120 个随机、35 个定点会话，310 回合、13,970 条消息全部一致；signal_features 10 项齐全，字段数 0 / 1 / 2 / 3 都出现。
- torch：`uv run --project pysim --extra torch --locked pytest pysim/torch_tests` 36 项通过（3.1 秒）。
- 另查了全部现行文档中的版本号与已删除通道的名称，结果见 R1。变更 Markdown 的 267 个本地链接与锚点有效；`git diff --check ca2ccab..d709f91` 通过。
- 探针、生成器、对拍、加载差分与注入脚本及日志、截图在 `.godot/signal-gateway-review/p1/`，不纳入 Git。

## 非阻塞说明

1. **Inspector 写死类型：** `editor/ui/panels/inspector_panel.gd:113` 用 `_node.type == &"signalFormatOut" and row.spec.name == "fields"` 决定是否同步引用动作。现在只有一种通道，行为正确；以后若有别的通道使用 keys_from，可改为从 signal_payload 的 keys_from 登记推导，与「UI 不复制类型名单」一致。
2. **添加按钮的文字：** 通道「字段」分组的添加按钮仍显示共用模板的「+ 添加属性」，占位文字已是「字段名」「默认值」。后续打磨时可改为「+ 添加字段」。
3. **测试中的旧称：** `tests/verify_sim_protocol.gd` 第 90、263 行的检查说明仍写 notice，`tests/pysim_parity/editor_export.gd` 的通道变量名为 notice。不影响断言。

## 交接

阶段 1 验收通过；R1 由 004 修复记录关闭。用户可向 Codex 下达阶段 2 执行指令，按计划（ca2ccab）的阶段 2 与 AC2.1–AC2.7 执行。阶段 2 验收时，Claude Code 复跑中间件对拍，并在浏览器中检查面板。
