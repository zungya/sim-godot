# docs-rewrite：第 1 批（入口、规划与使用说明）

- 任务 ID：docs-rewrite
- 日期：2026-12-01（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：执行者（用户确认计划后授权 Claude 自行执行）
- 状态：第 1 批完成，继续第 2 批
- 依据：[计划](001-docs-rewrite-plan.md)（21605b0），用户确认「均没问题，确认」，D1–D4 按建议
- Git 基线：21605b0
- 审查目标：同本记录提交
- 下一接手者：Claude（第 2 批）

## 范围

第 1 批共 7 份：README.md、docs/README.md、docs/roadmap.md、pysim/README.md、tests/fixtures/workspace/README.md、docs/instruction/usage.zh.md、docs/instruction/usage.en.md。按 D1，README 改成入口页，原来的编辑器操作说明并入中英文使用说明。只改文档。

## 改动

| 文件 | 改动 |
| --- | --- |
| README.md | 240 → 55 行。现在只有：一句话介绍和四项主要用途、快速开始（入口改为 `godot --path .` 进入项目管理页）、按读者分的文档表、开发入口、格式版本表。编辑器的各项操作说明全部移进使用说明 |
| docs/README.md | 按读者分成「使用 / 技术说明 / 开发 / 其他」四组，每行只说明文档内容。交接索引一行说明其中内容只反映当时情况 |
| docs/roadmap.md | 只列未实现的方向。原来大段「阶段 N 已实现」的叙述删除（已实现功能由使用说明和技术文档描述）；「对象放置与专用属性」标题保留，有 4 份冻结记录链接它 |
| pysim/README.md | 分成常用命令、监控面板、PyTorch 批量环境、更多四节。「对拍」第一次出现时说明含义 |
| tests/fixtures/workspace/README.md | 分成来源、预设比例、项目存放位置三节；删去已不存在的原图本机绝对路径 |
| usage.zh.md | 新增 2.1 编辑器设置和 3.1 / 3.2；第 4 节从一张表扩为 4.1–4.8（地形、角色、物品 / 区域 / camera / detection / jump、规则与对外信号、行为树、交互规则、Inspector / Script / 诊断、Analyse），吸收原 README 内容；Analyse 的参数、对象规则和搜索强度改成表格，长段拆成步骤和要点；第 5 节改名「运行仿真」，新增 5.1 在编辑器里运行；末尾新增快捷键附录。顶层编号 1–10、`### F. 示例场景「钥匙开门」` 和 `## 7. 常用流程` 保持不变 |
| usage.en.md | 与中文版逐节对应（38 / 38 个标题层级一致）；原来缺少的编辑器操作说明全部补上。`### F. Key-and-door example scene` 和 `## 7. Common workflows` 保持不变 |

## 修正的过时内容（AC-D5）

| 位置 | 原文 | 现在 | 依据 |
| --- | --- | --- | --- |
| usage.zh / en 第 3 节 | `godot --path .` 打开开发预览 | `godot --path .` 进入项目管理页；开发预览改为 `godot --path . res://tests/scenes/workspace_preview.tscn` | project.godot:14 `run/main_scene="res://editor/application.tscn"` |
| README | 「项目版本为 9」 | 版本表：节点 9、项目 10、导出 8、协议 5 | node_codec.gd:4、project_storage.gd:5、scene_export.gd:4、simulation_protocol.gd:5 |
| usage.zh / en 开头 | 「节点 / 项目格式 9」 | 「节点文本 9、项目清单 10」 | 同上 |
| README 物品等一节 | area「没有检测事件」 | area 检测所有角色的进出 | scene_format.md:264、308（area_enter / area_exit） |
| README 设置一节 | 「外部端口」改名、旧 `external_port` 项的说明 | 删除改名经过，保留「无效或不认识的项在 Output 报告并改用默认值」 | 属于历史经过 |
| usage FAQ | 「以前直连 5577 的脚本不再可用」 | 「外部程序连不上 5577」：说明 5577 是仿真进程连面板用的 | 同一事实按现状描述 |

## 移出或删除的技术词（AC-D2）

脚本 `.godot/docs-rewrite/check.py` 比较了每份文档改写前后的反引号内容、类名、蛇形名、命令行参数和带单位的数字。README 原有的词大多移到了使用说明；把 7 份新文档合在一起比较，只剩两个词找不到。下表列出所有不再出现的词及原因：

| 文件 | 不再出现的词 | 原因 |
| --- | --- | --- |
| README.md | `sim-rl train key_door`、`uv run --locked rl-monitor --root runs --port 0`、rl-status `v1` | 同级仓库 sim-rl 的用法，已由它自己的说明维护（../sim-rl/scenarios/key_door/README.md:31、118）；sim-front 只保留 sim-rl 的链接 |
| README.md | `external_port` | 已改名设置项的历史说明 |
| README.md | `BottomDock` | 类名；使用说明写「底部面板」，开发文档保留类名 |
| README.md | `sim-node / 9`、`sim-project / 10` | 换成版本表 |
| README.md | 朝向三角「约 4 像素长、5 像素宽」 | 绘制细节，对使用没有帮助 |
| docs/README.md | sim-rl 的 `v1`、`v2`、`v8` | sim-rl 的格式版本与兼容范围由 sim-rl 的说明维护 |
| docs/roadmap.md | `NodeTypes`、`PropertySpec`、`SceneRules`、`CanvasTool`、`SceneDocument`、`SceneExport`、`BatchEnv`、`rl_monitor` 等类名，以及各文档名 | 这些出现在「已实现」叙述和「如何新增类型」一段里。规划只列未实现方向；新增类型的步骤在 AGENTS.md 和 development.md |
| pysim/README.md | `python -m pysim connect` 等 | 从行内代码移到代码块，内容仍在 |
| tests/fixtures/workspace/README.md | `/Users/zungya/Project/sim-front-project/test1/example.png` | 用户本机上已删除的原图路径 |
| usage.zh / en | `./tools/verify.sh`、`--native` | 开发命令，在 README「开发」和 development.md |
| usage.zh / en | `v9`、`v10` | 改为「旧版本项目会被拒绝打开」，版本号在文首 |
| usage.zh / en | 「没有分析设置的 v10 项目打开时不写盘、不报警告」 | 内部细节，对使用没有影响 |
| usage.en | 无（`map` 已补回观测等级表） | — |

使用说明补充了观测等级的取值 `local` / `map` / `global`（node_types.gd:318–320）。

## 检查（AC-D1、D4、D6、D7）

- 链接与锚点：非交接文档 0 处失效，冻结记录指向这 16 份文档的链接 0 处失效。
  - **更正（第 3 批补记）：** 后一项检查的筛选条件有误，没有识别交接记录里 `../../xxx.md` 形式的相对路径。修正后复查发现，本批把 roadmap.md 的「编辑器内仿真与外部控制」改了名，使 [019-simulation-plan.md](../2026-10-15/019-simulation-plan.md) 的链接失效；第 3 批已恢复该标题，见[第 3 批记录](004-docs-rewrite-batch-3-claude-fix.md)。
- 中英文对应：usage 38 / 38 个标题，层级逐一相同；formatinput 27 / 27，未改动。
- 行话（口径、封口、落盘、收敛、契约、规范性、对拍、逐字节）：README、docs/README、roadmap 和 fixture README 都是 0 处。pysim/README 有 4 处「对拍」，第一次出现时已说明含义。usage.zh 和 usage.en 各有 1 处，只出现在锚点 `#场景导出对外契约` 里，第 3 批改写 scene_format.md 时一起处理。
- 任务经过：使用说明里只剩锚点 `#传输性能记录2026-11-12`。第 3 批改写 python_sim.md 时，会把这个标题和所有指向它的链接一起改掉。
- 中文与英文、数字之间空格：脚本检查 0 处缺失。
- `git diff --check` 通过；改动只涉及 Markdown。

**备注：** 物品等对象的 Inspector 分组名 `destory`（node_types.gd:188）是产品里的拼写错误。文档照实写，不在本任务内修改。

## 交接

第 2 批按计划继续：architecture.md、development.md、behavior_tree.md、interaction_rules.md。development.md 须保留标题「面板中间件开发与验证」，behavior_tree.md 须保留「巡逻」，这两个标题被冻结记录链接。
