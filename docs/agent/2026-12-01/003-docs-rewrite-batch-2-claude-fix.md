# docs-rewrite：第 2 批（架构、开发、行为树、交互规则）

- 任务 ID：docs-rewrite
- 日期：2026-12-01（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：执行者（用户确认计划后授权 Claude 自行执行）
- 状态：第 2 批完成，继续第 3 批
- 依据：[计划](001-docs-rewrite-plan.md)（21605b0）；[第 1 批](002-docs-rewrite-batch-1-claude-fix.md)（fd9fb95）
- Git 基线：fd9fb95
- 审查目标：同本记录提交
- 下一接手者：Claude（第 3 批）

## 范围

第 2 批共 4 份：docs/architecture.md、docs/development.md、docs/behavior_tree.md、docs/interaction_rules.md。只改文档。

## 改动

| 文件 | 改动 |
| --- | --- |
| architecture.md | 277 → 603 行（原文每行是一整段长句，拆成列表和表格后行数增加）。章节按阅读顺序重排：目录与依赖 → 场景模型 → 状态归属 → 应用与常驻场景 → Controller 与面板 → 画布 → 规则编辑器 → 快捷键 / 存储 / 导出 → 编辑器内仿真 → 交互规则 → 路径分析 → Python 与面板。原来放在最前面的分析核心移到后面，并分成静态核心、动态核心、任务与线程、状态与设置、界面、只读模式与断点六节。删除标题里的「（阶段 4a）」。类名第一次出现时说明作用 |
| development.md | 314 → 596 行。两个以任务命名的章节「analyse-polish 分档与验证」「analyse-thread 验证与测量」并入新的「路径分析开发与验证」，分为界面与设置、动态核心与搜索档、线程、测量四节。环境变量和数据集改成表格；各套件的覆盖范围改成表格。「三种中心模式」按计划里的示例改写。保留「验证」「面板中间件开发与验证」两个标题（前者被 README 链接，后者被冻结记录链接） |
| behavior_tree.md | 开头补用途说明，删去「当前已实现……」的叙述；参数取值、观测等级、地图知识改成表格；执行、复位、记忆、寻路、巡逻拆成要点。保留「树节点」「执行与复位」「巡逻」等标题 |
| interaction_rules.md | 开头补用途说明；结算顺序、capture、fps、出局与自动结束拆成要点；观测中 health 的位置改成表格；原放在「编辑器界面」末尾的出局时机说明移到「出局、检测与物品掉落」的事件顺序里。保留「设置、保存与导出」「fps」标题 |

## 修正的过时内容（AC-D5）

| 位置 | 原文 | 现在 | 依据 |
| --- | --- | --- | --- |
| architecture.md 静态分析核心 | 把 A* 搜索记在 AnalysisSearch 名下 | A* 搜索在 AnalysisCooperativeSearch；AnalysisSearch 只有共用的堆、不可达常量和路径重建工具 | search.gd:1「Shared heap and path reconstruction」，cooperative_search.gd:2 |
| architecture.md 静态分析核心 | `analyse(document, options, rules)`、`custom_route(document, options, rules)` | 补上可选的第 4 个参数 cache | analysis.gd:9、12 |
| architecture.md 阅读顺序 | 「两个 controller」 | 「controllers/ 下的各个 controller」（现有 5 个） | editor/controllers/ |

## 删去的任务经过与原因（AC-D1）

| 原文 | 处理 |
| --- | --- |
| 「（阶段 4a）」「阶段 2 的用例」「阶段 2b」「阶段交付」等 | 删去阶段名，只保留内容 |
| behavior_runtime 的「AC3.6 两项检查……（R4、R5）」 | 改为描述这两项检查本身 |
| analysis_ui 的「N9 路线隔离」、analysis_timeline_ui 的「D15 只读动作」 | 改为「主分析与自定义路线的隔离」「只读动作」 |
| 「清空标签（R4）与插入等待（N13）的经验」 | 改为「清空标签、插入等待这类循环也必须在循环内部检查」 |
| 「原超限高档的『跳过时间搜索』断言按 N11 改为……」 | 改为现状：超出规模上限时高档使用中档的宽走廊 |
| 「上限内中档的完整快照仍必须与 d86aebe 逐字节比较」 | 删除：这是 analyse-polish 任务期间防止中档变化的临时约束，任务已验收 |
| 「选定的 H2 为 8 / 5 / 5 / 5……N13 的极长插入等待单帧问题未在本阶段修改」 | 删除：H2 是调参候选名，常量值已在 architecture.md；N13 已关闭 |
| 「H0–H3 仅在临时副本中按计划各运行一次调参」 | 保留通用规则「调参只用 dense-tuning，dense-acceptance 在参数选定后才运行」，删去候选名 |
| 「验收不允许任何类别任何地图变差，至少一类改进比例达 15%」「未达门槛按 AC-P16 停下」 | 删除：analyse-polish 的验收门槛。高档的耗时、内存和单步预算作为「参考预算」保留 |
| 「该追击集保留为非门槛报告；阶段 2b 的门槛改为……」 | 删除，表格里写明追击集的用途 |
| 「risk_cost 取代原路径参考和权重字段」「不再维护两版实现对拍」「新低档不与旧中档共用候选池」「Quota……不再放宽」等 | 改为只描述现状 |
| 「吞吐和空闲 CPU 采样在交接汇报记录」「改动示例时手工运行并在汇报记录」「机器相关的……计时放交接探针」「测量夹具……与计划探针一致」「不要用探针数据代替实现测量」 | 去掉代理流程用语，改为「需要单独测量」「改动时需手工运行」「放在单独的测量脚本里」；与计划探针的对应关系删除 |

## 移出或删除的技术词（AC-D2）

| 文件 | 不再出现的词 | 原因 |
| --- | --- | --- |
| architecture.md | `analyse(document, options, rules)`、`custom_route(document, options, rules)`、`create_task(document, options, rules, cache, custom_only)` | 前两个补上了 cache 参数；第三个写成 `SceneAnalysis.create_task(...)`，参数相同 |
| development.md | `-- benchmark small low` | 写成「把 small / large 与 low / medium / high 组合成六次独立进程」，示例命令为 `-- benchmark small medium` |
| development.md | `tools/measure_analysis_dynamic.gd -- chasing / dense-tuning / quality …` | 同样的参数放进数据集表格，去掉了重复的工具路径前缀 |
| development.md | `SIM_FRONT_NODE=/absolute/path/to/node` | 进了环境变量表 |
| development.md | `v9` | 改为「旧版本按版本拒绝」 |
| behavior_tree.md、interaction_rules.md | 无 | — |

其余删去的内容只有措辞上的历史说明，例如「flee 保留反向多源 BFS 的算法与选择顺序」改成了「flee 使用独立的反向多源 BFS」。

## 检查（AC-D1、D4、D7）

- 链接与锚点：非交接文档 0 处失效，冻结记录指向这 16 份文档的链接 0 处失效。
  - **补记（第 3 批）：** 后一项检查的筛选条件有误，第 3 批修正后复查，本批没有造成冻结记录的链接失效，见[第 3 批记录](004-docs-rewrite-batch-3-claude-fix.md)。
- 行话：behavior_tree.md、interaction_rules.md 为 0 处。architecture.md 有 4 处：锚点 `#场景导出对外契约` 1 处（第 3 批处理），其余是「对拍」「逐字节」，在 Python 一节第一次出现时已说明含义。development.md 有 18 处，全是「对拍」和「逐字节」，在寻路测量一节第一次出现时已说明含义。
- 任务经过：4 份文档里的阶段名、任务 ID、AC / R / N 编号都是 0 处。剩下的「阶段」只用于「开发阶段」「请求阶段」「各阶段耗时」这类技术含义；套件名 `simulation_phase_2`、`interaction_rules_phase_2_ui`、`analysis_polish*` 和工具默认输出目录 `.godot/analyse-phase-4a/` 是真实的文件名和路径，照写。
- 中文与英文、数字之间的空格：脚本检查 0 处缺失（`--size=宽x高` 是参数格式，已放进代码样式）。
- `git diff --check` 通过；改动只涉及 Markdown。

## 交接

第 3 批按计划继续：scene_format.md、sim_protocol.md、formatinput-interface.zh.md / .en.md、python_sim.md。这一批要注意以下几点：

- 不能改的内容：sim_protocol.md 的 protocol-example 和 protocol-schema 代码块，以及两份 formatinput 文档里的 JSON 代码块，都要逐字节保留。
- 必须保留的标题：python_sim.md 的「记录文件」和「PyTorch 适配与批量环境」，sim_protocol.md 的「阵营共享感知」和「连接方式」。
- 「传输性能记录（2026-11-12）」标题要改名，同时改掉所有指向它的链接。
- scene_format.md:218 写着「Mask 和 area 暂无运行语义」，与同一文件的第 264、308、471 行（area 已参与进出检测）矛盾，要一并改正。
