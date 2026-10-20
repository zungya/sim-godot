# python-sim：阶段 1 返工 R1–R6

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：修复者
- 状态：待复审（R1–R6 修复与验证完成）
- 依据：用户要求按 [阶段 1 返工计划](004-python-sim-phase-1-rework-plan.md)修复 R1–R6；该单交接提交 `ab4fbd169ba1718421694813546c59834187bc97`，原执行提交 `427038048a7b41afcd79369006653ddb5f4b3e0f`；[原计划](002-python-sim-plan.md)交接提交 `d3596ee001d5ec323b767dcdbd2faea64706f697`。
- Git 基线：`ab4fbd169ba1718421694813546c59834187bc97`，工作区开始时干净。
- 审查目标：本报告与代码、测试、正式文档同一提交，实际 head 由本报告引入提交解析，不预填自身 SHA。
- 下一接手者：Claude Code，复审 R1–R6。

## 按问题完成

| ID | 修改与证据 | 状态 |
| --- | --- | --- |
| R1 | Session 行边界先校验完整 UTF-8，去掉一个行首 BOM、按第一个原始 NUL 截断，再严格解析；bytes / str 一致。新增 16 种 BOM / NUL / UTF-8 TCP 对拍，每种再核对 str；保留文件解析严格拒绝 BOM / 原始 NUL 的两项回归。补查确认未闭合字符串的末尾 LF 影响错误文字，一并移除单个 LF 行终止符，保留 CRLF 的 CR，追加两项 TCP 对拍。没有修改 json_text 的文件解析规则或 Godot 服务端 | 已修复 |
| R2 | pytest 的会话夹具在生成场景前执行 Godot --headless --editor --import --quit；记录导入日志，失败时显示退出码与原因。使用全新 clone、应用本次代码与测试补丁后直接运行指定 uv 命令，开始前无 .godot / .venv，334 项全部通过。另核对找不到 Godot 时可选跳过 / 强制失败，以及导入被拒绝时明确报错 | 已修复 |
| R3 | StrictJson.stringify 用原生 contains / 预编译 RegEx 检查，普通输出直接返回 JSON.stringify 的结果；需要修复的文本仍用原来的转义过程。119 KB 探针修复后为原生写出的 1.11 倍，低于 1.3 倍；既有 D8 覆盖保留，补普通 Unicode / 引号 / 反斜杠 / 数字字节一致检查 | 已修复 |
| R4 | 两处 submit 都先执行并保存 accepted，再断言结果，生产源码的 assert 不再承载动作提交。子进程分别用普通 Python 和 -O 运行含外部角色、directInput、observe / end / reset / close 的同一会话，完整输出逐字节一致，并检查时间推进与 directInput 动作事件 | 已修复 |
| R5 | custom_properties key 首尾使用与 Godot PCRE2 UCP 相同的固定 26 字符集，包含 U+180E；52 项测试逐个覆盖首、尾位置，另验非空白控制字符 / 零宽字符与内部 U+180E 原样保留。重跑 9,978 份加载变异，仅剩设计上的 19 份未排序 cells 与 12 份未加载 terrain 条件字段差异 | 已修复 |
| R6 | 新增 unpickable 定点：跳过同格不可拾取物品，拾取后一个合法物品，随后 pick 不可用。新增 destroy_priority 定点：同一格放 camera / object / terrain，成本 1 / 2 / 3，连续摧毁并断言目标顺序。默认仍有 60 个随机会话，定点从 7 个增至 9 个。审查者 10 种语义注入全部被默认测试检出，原来漏检的两种各产生一个失败；最终源代码再次复核 10/10 检出 | 已修复 |

文档 [Python 仿真](../../python_sim.md)同步行解码、自动资源导入、空白字符集与新增覆盖；[场景格式](../../scene_format.md)说明 key 首尾空白以 Godot PCRE2 UCP 为准。格式 / schema / 协议版本均未改变。

## 验证与记录

环境为 Godot 4.7.2、Python 3.12.13、uv 0.11.5，macOS arm64。本轮日志均在忽略的 `.godot/python-sim-rework-1/`，未写入仓库 fixture。

| 检查 | 实际结果 / 记录 |
| --- | --- |
| 新增定向回归 | 78 passed，254 deselected，9.19 秒，targeted.log；当时尚未增加 LF / CRLF 两项 |
| 审查者原始 nul_probe.py | 当前磁盘脚本含 8 条，全部 SAME，nul-probe.log；另以相同驱动替换为本次 16 条边界输入，16 条全部 SAME，nul-probe-16.log |
| 行终止符补查 | line-end-before.log 中 LF 用例确有中文错误文字差异，CRLF 原本一致；修复后两条均 SAME，line-end-after.log，并纳入默认 pytest |
| loader_diff.py | 9,978 份，U+180E 的 4 份差异消除；剩余为上述两类严格导出契约，loader-diff.log |
| 导入门禁 | 无 Godot 的独立 pytest 退出 0 并跳过；强制 Godot 退出 1；伪导入器退出 3 时 pytest 退出 1 且显示 Godot resource import failed (exit 3)，import-gates.json 与对应日志 |
| 初轮全量 | 在补行终止符之前，./tools/verify.sh --native 全部通过，332 项 pytest；full-native.log |
| 最终全量 | ./tools/verify.sh --native 退出 0：56 个 headless + 34 个 native 共 90 个 Godot 套件、10,818 checks；pytest 334 passed，56.47 秒，0 failed suites；full-native-final.log、verification-final/、final-results.json |
| 最终干净 clone | 指定命令退出 0，334 passed，58.69 秒；clean-clone-final.log / .json。代码 / 测试与最终工作区逐文件相同 |
| 注入矩阵 | 首轮 10/10 caught=True、mutated_import=True，mutation-check.log；行终止符补充后按最终源代码再次复核，10/10 均退出 1 且确认导入变异副本，mutation-final.log；命令前设 PYTEST_ADDOPTS=-x，只在首个失败后停止，不改变默认 334 项收集集合，没有 -k 或测试筛选 |
| 静态检查 | git diff --check 通过；变更文档的 91 个本地链接目标与 10 个锚点均有效；生产源码仅两处 assert accepted，AST 核对无调用副作用；缓存 / 探针 / 日志未纳入交付 |

干净 clone 方法：`git clone --no-local` 当前仓库到全新目录，应用未提交返工补丁，并逐文件核对代码 / 测试与工作区一致；确认缓存与虚拟环境不存在后，首次运行 `uv run --project pysim --locked pytest`。没有事先手动运行 Godot import，也未复制已有 .godot / .venv。补丁摘要、基线与初始条件保存在 clean-clone-final.json。较早的 clean-clone.log 已有 332 passed；增加行终止符回归后重新建了另一个干净 clone。

最终完整对拍为 60 随机 + 9 定点、138 回合、4,001 条服务端消息，全部逐字节一致；另有 18 种行边界 bytes / str、close-before-start、合法 NUL 转义、schema / 版本 / 浮点与编辑器 / CLI 导出互操作测试，不计入这 69 个完整会话。对拍快照为 parity-final.json，记录三种观测等级、Quota 1–5、全部八种动作、四种动作失败与九种阶段 1 协议错误。变异测试的失败是刻意注入语义错误的预期结果，不混入正常全量验证结果。

### R3 性能实测

同一份审查者 edge_probe.gd、perf_probe.gd，修改前后分别运行；以下为各脚本本次输出，绝对耗时受并行验证负载影响：

| 数据 | 修复前 | 修复后 |
| --- | --- | --- |
| 118,911 码位普通 JSON，JSON.stringify | 1,821 µs | 1,788 µs |
| 同一数据，StrictJson.stringify | 16,461 µs（9.04 倍） | 1,979 µs（1.11 倍），字节相同 |
| 6,080 条真实协议消息，平均 3,382 码位，原生编码 / 条 | 56.6 µs | 55.5 µs |
| 同一批协议消息，StrictJson 编码 / 条 | 361.9 µs | 100.3 µs |
| 同一批协议消息，仿真推进 / 条 | 336.3 µs | 328.4 µs |

记录为 edge-before.log、edge-after.log / .json、perf-before.log、perf-after.log。协议样本含控制字符，仍需修复的消息继续经过转义过程；未改变仿真推进语义。

## 范围与交接

- 本轮仅处理 R1–R6 和 R1 同一行边界的 LF 诊断差异；没有启动阶段 2。原计划与已交接执行 / 返工计划未改写。
- 返工单的非阻塞说明继续保留：Godot 高精度浮点读回另交 PM，eliminated 随 AC2.2，busy 不在 Python 进程内模拟；阶段 2 的几何随机化和不少于 120 会话的时间预算由该阶段承接。
- 请 Claude Code 聚焦复审 R1–R6：核对行边界与严格文件解析的区别、干净 clone 导入、普通写出性能、优化模式提交、26 字符集与加载差分，以及两个新定点是否检出对应注入。最终代码范围为本报告引入提交相对 ab4fbd1 的差异。
