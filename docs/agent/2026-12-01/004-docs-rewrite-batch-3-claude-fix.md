# docs-rewrite：第 3 批（格式、协议、接口规范、Python 仿真）与收尾

- 任务 ID：docs-rewrite
- 日期：2026-12-01（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：执行者（用户确认计划后授权 Claude 自行执行）
- 状态：三批全部完成，待用户查看
- 依据：[计划](001-docs-rewrite-plan.md)（21605b0）；[第 1 批](002-docs-rewrite-batch-1-claude-fix.md)（fd9fb95）；[第 2 批](003-docs-rewrite-batch-2-claude-fix.md)（97fc13e）
- Git 基线：97fc13e
- 审查目标：同本记录提交
- 下一接手者：用户

## 范围

第 3 批共 5 份：docs/scene_format.md、docs/sim_protocol.md、docs/instruction/formatinput-interface.zh.md / .en.md、docs/python_sim.md。另外，以下文件只改了链接锚点，或恢复了被冻结记录引用的标题：

- usage.zh / usage.en、architecture.md：随标题改名更新链接；
- roadmap.md：恢复一个标题。

只改文档。

## 改动

| 文件 | 改动 |
| --- | --- |
| python_sim.md | 开头补用途说明，并说明「对拍」的含义。面板一节按端口、设置文件、连接、模式、手动转发、预检、控制、网页启动、编辑器启动、接口和页面内容拆成小节；记录文件的字段改成表格。两节带日期的「传输性能记录（2026-11-12）」「退避复测（2026-11-13）」合并成一节「传输性能」，只保留方法和当前的参考值。「验证与逐字节对拍」改名为「验证与对拍」，内容按规模、场景、两类对拍、覆盖分组 |
| sim_protocol.md | 开头补用途说明，指向接口规范作为入门。「编码规则（规范性）」改为「编码规则」。端口改成表格；外部程序与面板、编辑器宿主、时间与游标、回合、观测、事件各段拆成要点。2 个机器读取的代码块、protocol-schema / protocol-example 标记和全部行内 JSON 原样保留 |
| scene_format.md | 开头补用途说明和版本表。读取规则、名称规则、规范文本、角色、运行、规则执行、清单、分析设置、导出校验、schema、格式演进各段拆成要点；各类型导出的属性改成表格。「场景导出（对外契约）」改为「场景导出（对外格式）」 |
| formatinput-interface.zh / en | 这两份已经是按时间顺序讲解的说明，结构不动。改了三处：「规范来源 / Normative source」里的「契约 / contract」改为「正式定义 / formal definition」；带日期的测速段落改为不带日期的参考表；英文版的「JSON Schema contract」「scene export contract」改为「definition」「format」。30 个 JSON 代码块和标记都没有改动 |

## 修正的过时内容（AC-D5）

| 位置 | 原文 | 现在 | 依据 |
| --- | --- | --- | --- |
| scene_format.md「场景导出」 | 「当前 format=sim-scene、version=整数 7」 | version=整数 8 | scene_export.gd:4；同一节的示例本来就是 8 |
| scene_format.md 编辑器运行一段 | 「有 formatInput 时开始运行就监听 127.0.0.1……断线暂停并保留世界与意图，重连 start 后继续」 | 编辑器主动接入监控面板的仿真端口；链路断开时结束运行，不重连 | simulation_link.gd；sim_protocol.md「编辑器宿主」 |
| scene_format.md 行动约定 | 「Mask 和 area 暂无运行语义」 | 只有 Mask 没有运行语义；area 用于进出检测 | 同一文件 area 一节和 when 表（area_enter / area_exit） |
| sim_protocol.md 编辑器宿主 | 「节点 / 项目 / 导出 / 协议版本仍为 9 / 9 / 8 / 5」 | 节点 9、项目 10、导出 8、协议 5 | project_storage.gd:5 |
| sim_protocol.md 消息分帧 | 「字符列表不能重复」 | 「角色列表不能有重复」 | 指 observe 的 characters；与 invalid_message 的「查询角色重复」对应 |
| python_sim.md 开头 | 「节点 / 项目版本为 9」 | 改为说明 pysim 读取 sim-scene 8、使用 sim-protocol 5（pysim 不读项目） | project_storage.gd:5、pysim/__init__.py |
| python_sim.md 行接口 | 「复现 SimulationServer 的既有解码顺序」 | 「按 Godot SimulationLink 的解码顺序」 | SimulationServer 已不存在；收行解码在 simulation_link.gd:90–96 |
| python_sim.md 示例与性能 | benchmark.py：「Python JSON 行接口为 4,192.5 决策批次/s，Godot TCP 为 120.8 批次/s」 | 只保留测量方法，当前吞吐以「传输性能」一节为准 | 这两个数是在传输优化之前测的；同一文档里，Godot 运行器直连在优化后约为 2,900 次/s |

## 删去的任务经过与原因（AC-D1）

| 文件 | 原文 | 处理 |
| --- | --- | --- |
| python_sim.md | 「当前完成阶段 1–3」「阶段 2 另加……」「本阶段交付的是……」 | 改为只描述现状 |
| python_sim.md | 「阶段 1 写出的 v2 文件仍可回放」 | 改为「以下字段只在适用时出现；没有这些字段的 v2 文件同样可以回放」 |
| python_sim.md | 「原来的 `--godot`、`--scene` 参数、Python 来源与来源切换已删除」 | 删除 |
| python_sim.md | 传输优化前后的对比表、基线提交 `2c6f88e` / `b605e43`、优化前的数值与「当时的运行器……空闲 10 ms 后退回 2 ms」 | 删除。只保留当前的数值：pysim 取 11-12 那次的优化后数值，Godot 取 11-13 复测的当前值；两组的计时次数不同，表格上分别注明 |
| python_sim.md | 「2026-10-20 本机实测」，以及指向「阶段 3 汇报」（交接记录）的链接 | 保留测量环境和数值，删去日期和指向交接记录的链接 |
| python_sim.md | 「PyTorch 的通道布局和角色观测格式保持不变，附带 fps 导出已重新生成」 | 删除（这是当初某次改动的说明） |
| sim_protocol.md | 「直连 5577 的旧脚本不再可用」「旧版本的断线重连与重发 request 已删除」「本次不改变这些接收行为」「这些规则不新增字段或改变现有消息」 | 改为只描述现状 |
| scene_format.md | 「其余字典顺序、数字格式与版本不变」「Quota 固定为 1–5，不再放宽」 | 删去后半句 |
| formatinput zh / en | 测速段落中的「2026-11-12」「2026-11-13」和「与 b605e43 交替各 3 次」 | 改成不带日期的参考表 |

## 标题改名与链接（AC-D4）

| 文件 | 原标题 | 新标题 | 处理 |
| --- | --- | --- | --- |
| python_sim.md | 传输性能记录（2026-11-12） | 传输性能 | usage.zh / en、formatinput zh / en、sim_protocol 共 5 处链接已改；没有冻结记录链接它 |
| scene_format.md | 场景导出（对外契约） | 场景导出（对外格式） | usage.zh / en、architecture、formatinput zh / en、sim_protocol 共 6 处链接已改；没有冻结记录链接它 |
| sim_protocol.md | 编码规则（规范性） | 编码规则 | 没有链接 |
| python_sim.md | 验证与逐字节对拍 | 验证与对拍 | 没有链接 |

**更正：链接检查有漏洞。** 前两批记录写「冻结记录指向这 16 份文档的链接 0 处失效」，但这项检查的筛选条件只认 `docs/xxx.md` 形式的路径，而交接记录用的是 `../../xxx.md` 这样的相对路径，实际上没有检查到。本批修好筛选条件后，又把改写前后的锚点逐一对比，发现 2 处是本任务造成的失效：

| 冻结记录 | 链接 | 原因 | 处理 |
| --- | --- | --- | --- |
| [2026-10-15/019-simulation-plan.md](../2026-10-15/019-simulation-plan.md) | `roadmap.md#编辑器内仿真与外部控制` | 第 1 批把这个标题改成了「仿真与外部控制」 | 恢复原标题 |
| [2026-11-11/003-rl-keydoor-phase-1-execution.md](../2026-11-11/003-rl-keydoor-phase-1-execution.md) | `python_sim.md#示例训练与性能记录` | 本批一度把它改成了「示例与性能」 | 恢复原标题 |

另有 1 处在本任务之前就已失效：[2026-11-20/009-wander-faction-perception-phase-2-execution.md](../2026-11-20/009-wander-faction-perception-phase-2-execution.md) 链接的 `sim_protocol.md#阵营共享感知`。对应的章节随 2026-11-23 撤回的红蓝主线任务一起删掉了。冻结记录不能改，这条链接保持原样。

前两批记录的检查一栏已就地加了更正说明（这些记录还没交接，可以原地修改）。

## 移出或删除的技术词（AC-D2）

| 文件 | 不再出现的词 | 原因 |
| --- | --- | --- |
| python_sim.md | `--godot`、`--scene` | 已删除的旧参数的历史说明 |
| python_sim.md | `10 ms`、`97.86 ms`、`2c6f88e` | 优化前的运行器行为、基线的大 hello 耗时和基线提交 |
| python_sim.md | `SimulationServer` | 已不存在的类名，改为 SimulationLink |
| python_sim.md | `reward(context) -> 每个固定槽位一个有限数值` | 改写成「`reward(context)`，为每个固定槽位返回一个有限数值」 |
| scene_format.md | `sim-node / 9`、`sim-project / 10`、`sim-scene / 8` | 改为开头的版本表 |
| sim_protocol.md、formatinput zh / en | 无 | — |

## 检查（AC-D1–D7）

- **AC-D3：** 实际运行了以下检查，全部通过：
  - `./tools/verify.sh sim_protocol`：82 项检查，0 失败；
  - `uv run --project pysim --locked pytest`，覆盖 test_protocol.py、test_scene.py，以及 test_protocol_contract / test_protocol_schema 中校验文档全部 JSON 代码块和行内消息的用例：163 passed。
- **机器读取的部分：** 脚本比较了改写前后的代码块和标记。sim_protocol.md 的 2 个代码块和 protocol-example，以及 formatinput 两份各 15 个代码块，全部逐字节相同。
- **AC-D4 链接：** 非交接文档 0 处失效。冻结记录指向这 16 份文档的 61 处链接中，只剩上面那 1 处原本就失效的。
- **AC-D6 中英文对应：** usage 38 / 38 个标题、formatinput 27 / 27 个标题，层级逐一相同。
- **AC-D1 任务经过：** 16 份文档中，阶段名、任务 ID、AC / R / N 编号和带日期的测量记录都是 0 处。
- **AC-D1 行话：** 剩下的都是「对拍」「逐字节」，每份文档在第一次出现处都说明了含义。各文件的计数为：README、docs/README、roadmap、fixture README、usage 两份、behavior_tree、interaction_rules、formatinput.en 为 0；pysim/README 4、architecture 3、development 18、scene_format 3、sim_protocol 7、formatinput.zh 3、python_sim 26。
- **AC-D7：** 中文与英文、数字之间的空格脚本检查 0 处缺失；`git diff --check` 通过；改动只涉及 Markdown。

## 全任务汇总

| 批次 | 提交 | 文档 |
| --- | --- | --- |
| 1 | fd9fb95 | README、docs/README、roadmap、pysim/README、fixture README、usage.zh、usage.en |
| 2 | 97fc13e | architecture、development、behavior_tree、interaction_rules |
| 3 | 同本记录 | scene_format、sim_protocol、formatinput zh / en、python_sim，以及上述链接和标题的修正 |

全部修正的过时内容和删除理由，见三份批次记录各自的表格。

## 交接

交给用户查看。没有推送；`.godot/docs-rewrite/` 里的原文副本和检查脚本是本任务的临时文件，等用户确认后再清理。
