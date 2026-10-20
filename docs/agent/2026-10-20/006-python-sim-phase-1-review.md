# python-sim：阶段 1 复审

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1；R1–R6 已关闭）
- 依据：[计划](002-python-sim-plan.md)（交接时的提交 d3596ee）；[阶段 1 返工计划](004-python-sim-phase-1-rework-plan.md)（交接时的提交 ab4fbd1）；[Codex 返工汇报](005-python-sim-phase-1-rework.md)；[Codex 阶段 1 执行汇报](003-python-sim-phase-1-execution.md)
- Git 基线：ab4fbd169ba1718421694813546c59834187bc97
- 审查目标：dcbc513185a5ce206764d85c19a0b32b3d005a48（python-sim 阶段 1 返工提交）
- 下一接手者：用户（向 Codex 下达阶段 2 执行指令）

## 审查范围

ab4fbd1..dcbc513 的 14 个文件：

- Godot：StrictJson.stringify 先用原生 contains 与预编译 RegEx 判断，输出中没有 `\v` 和原样控制字符时直接返回 JSON.stringify 的结果；verify_strict_json 补一项普通 JSON 字节相同的检查。
- pysim：Session 的行接口先校验整行 UTF-8，再去掉一个行尾 LF、一个行首 BOM，并在第一个 NUL 处截断；两处 submit 改为先保存结果再断言；custom_properties key 的首尾空白改为固定的 26 个字符。
- 测试：conftest 在生成场景前执行 Godot 资源导入；test_parity 的非法行加 4 种，新增 18 种传输行（每种同时核对 str 路径）；新增 unpickable、destroy_priority 两个定点场景及断言；test_protocol 新增 `-O` 子进程比对；test_scene 新增 52 项首尾空白、5 项非空白字符与 2 项文件解析严格性检查；generate.gd 增加两个定点。
- 文档：python_sim.md 写明行解码规则、自动导入、26 个字符与新增覆盖；scene_format 的 key_values 一行链接到该字符集；交接索引与返工汇报。

逐行阅读差异，聚焦 R1–R6 及受影响范围。复跑返工计划中的全部探针，并扩充字节探针；在全新 clone 中运行 pytest；重跑 `./tools/verify.sh --native`。

## 结论

通过。R1–R6 均已修复并验证。连同[返工计划](004-python-sim-phase-1-rework-plan.md)中已核对的其他各项，阶段 1 的 AC1.1–AC1.9 全部满足，阶段 1 结束。

## 问题与处置

| ID | 修复与核对 | 状态 |
| --- | --- | --- |
| R1 | 字节探针 `nul_probe_all.py` 共 28 种输入：返工计划中的 16 种、Codex 补查的未闭合字符串加 LF / CRLF 两种，以及我新加的 10 种（只有 BOM、只有 NUL、空格后的 BOM、多字节字符后的 NUL、NUL 后跟不完整的多字节字符、空行、只有 CR、BOM + start + NUL + 尾随内容等）。每种都分别以 bytes 与 str（surrogateescape）送入新会话，结果全部与 run_sim.gd 逐字节相同。Codex 顺带修复的行尾 LF 差异属实：未闭合字符串原先多出 LF，错误文字不同，现在一致。parse_scene / load_scene 仍拒绝行首 BOM 与原样 NUL，有测试锁定 | 已关闭 |
| R2 | 用 `git clone --no-local` 取得 dcbc513 的全新副本，没有 `.godot/` 与 `.venv`，直接运行 `uv run --project pysim --locked pytest`：334 项全部通过，耗时 60.5 秒。导入日志没有 ERROR。Godot 文件系统缓存只含 `res://tests/pysim_parity/`，没有 `res://pysim/`、`.venv` 或 site-packages | 已关闭 |
| R3 | `edge_probe.gd` 跑三次，119 KB 的普通数据上 StrictJson.stringify 分别为 JSON.stringify 的 1.09、1.12、1.16 倍，输出字节相同。`perf_probe.gd` 中每条协议消息的编码从 353 µs 降到 98.5 µs（原生 54.3 µs），服务端每条消息总耗时约为原生的 1.12 倍。剩余开销来自探针场景的名称大多含控制字符，这些消息仍走修复路径。D8 的全部用例与对拍通过 | 已关闭 |
| R4 | pysim 源码只剩两处 `assert accepted`，AST 核对断言中没有调用。实测 `python -O` 与普通运行的时间序列相同（15、20、24、30、40）。新增测试在 `-O` 子进程中跑含 directInput、observe、end、reset、close 的会话，输出与普通运行逐字节相同 | 已关闭 |
| R5 | `_KEY_EDGE_SPACE` 与上一轮对 Godot 逐字扫描得到的 26 个字符完全相同。重跑 `loader_diff.py`（9,978 个变异）：key_values 类判断全部一致，U+180E 的 4 处差异消失，只剩两组设计上的严格差异（19 个未排序 cells、12 个 terrain 条件字段） | 已关闭 |
| R6 | 两个新定点场景按 Godot 规则构造：unpickable 让不可拾取与可拾取物品叠在角色脚下，断言 pick 选中 object_2 且之后 pick 不可用；destroy_priority 在角色面前同一格放 camera、物品与不占位的墙，断言摧毁顺序为 camera → object_2 → terrain_2。重跑 `mutation_check.py`，10 种注入全部被默认 pytest 检出：之前漏检的两种各有 1 项失败（来自对应定点），其余 8 种 17–71 项失败 | 已关闭 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head dcbc513）：56 个 headless、34 个 native 共 90 个 Godot 套件 10,818 项检查，比上一轮多出 strict_json 的 1 项；pytest 334 项（56.8 秒）全部通过；日志中没有 SCRIPT ERROR / ERROR，整轮 5 分 52 秒，与返工汇报一致。日志在 `.godot/python-sim-review/p1r/full-native.log`。
- 独立对拍：150 个结构随机项目，23,963 行服务端消息全部逐字节一致，各项统计与上一轮完全相同（同一组种子）。这说明 pysim 的行解码改动和 Godot 写出的快速路径都没有改变正常消息的字节。
- 探针、加载差分、独立对拍与注入检查的脚本在 `.godot/python-sim-review/p1/`，本轮日志在 `.godot/python-sim-review/p1r/`，不纳入 Git。
- `git diff --check ab4fbd1..dcbc513` 通过；变更文档的 91 个本地链接与锚点全部有效。

## 非阻塞说明

以下事项沿用返工计划，本轮不处理：

1. Godot 读取浮点不精确（既有问题）：有效位数很多的值保存后重开会差最后一位，不影响对拍；是否另立任务修改 Godot 解析，由 PM 决定。
2. eliminated 错误在 AC2.2 对拍。
3. 不可拾取物品与 destroy 优先级目前各由一个定点场景守护。阶段 2 的行为树寻路与交互规则高度依赖几何，生成器应随机化位置与数量。
4. pytest 在 verify.sh 中约 57 秒，单套件上限 120 秒。阶段 2 默认不少于 120 个随机会话，需要并行运行对拍或给 pysim 单独的时限。

## 交接

阶段 1 验收通过，python-sim 进入阶段 2。由用户向 Codex 下达阶段 2 执行指令；阶段 2 的计划实现时请一并考虑非阻塞说明 3、4。
