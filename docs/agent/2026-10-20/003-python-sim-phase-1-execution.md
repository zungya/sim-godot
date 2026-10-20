# python-sim：阶段 1 执行汇报

- 任务 ID：python-sim
- 日期：2026-10-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待验收（阶段 1 实现和验证完成，待 Claude Code 独立审查）
- 依据：用户「开始阶段 1，按 docs/agent/2026-10-20/002-python-sim-plan.md 执行」；[计划](002-python-sim-plan.md)交接提交 `d3596ee001d5ec323b767dcdbd2faea64706f697`；用户在执行期间确认复现 Godot 的 NUL 解码行为并写入文档。
- Git 基线：`d3596ee001d5ec323b767dcdbd2faea64706f697`；计划正文记录的前置功能基线为 `7f612385c84c408390b08bb3fd34c789412f4087`。
- 审查目标：本报告与代码、测试、正式文档同一提交；实际 head 由本报告的引入提交解析，不预填自身 SHA。
- 下一接手者：Claude Code，独立验收阶段 1。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1 | 新建 uv 包、Python 3.12 固定版本、`requires-python >=3.12`、标准库运行依赖、pytest 开发组、锁文件、`.gdignore` 和缓存忽略规则 | 独立空环境运行指定命令，254 passed；Godot 资源缓存没有 pysim 包 / 虚拟环境 | 已完成 |
| AC1.2 | StrictJson.stringify 统一修复控制字符写出，接入 NodeCodec、清单、导出与协议；原有顺序 / 数字格式 / 版本保持 | Godot strict_json / node_codec / project_storage / scene_export / sim_protocol 全部通过，包含控制字符往返与第二次保存稳定 | 已完成 |
| AC1.3 | 严格 JSON 解析；有序 Unicode 编码；Godot Grisu2 浮点格式，包括负零和 1e15 端点 | 非法语法与 int64 / 嵌套 / Unicode 边界用例；1,010 个真实 Godot 浮点位模式对照；控制字符字节对照 | 已完成 |
| AC1.4 | 完整导出结构 / schema / requires / 引用 / 数量 / unique / 格子 / 路线 / 树 / 占位校验，稳定错误代码与路径；未知版本 / 类型 / 字段提示更新 | 单元测试；schema 副本字节一致；真实编辑器 Mod+E 与 export_scene.gd 导出相同文件并加载 | 已完成 |
| AC1.5 | 无规则核心内核、观测与命令行宿主逐字节一致；明确拒绝行为树控制和 capture / fps 会话 | 60 随机 + 7 定点完整会话，134 回合、3,617 条消息；9 种阶段 1 可达错误；协议文档完整示例 | 阶段 1 范围已完成，eliminated 随阶段 2 验证，见下文 |
| AC1.6 | Session 行 / 字典接口、receive / advance 批量宿主边界、7 个便捷方法；check / run 命令 | API / 游标 / 原子批次 / close 测试；对真实编辑器导出执行 check、run 与建立会话；错误文件路径测试 | 已完成 |
| AC1.7 | 默认及单选 pysim 纳入 verify.sh，缺 uv 明确失败，对拍在 verify 中禁止跳过 | pysim 单选验证通过；缺 uv 退出 2；强制无 Godot 退出 1；独立 pytest 才允许跳过 | 已完成 |
| AC1.8 | 新增 Python 仿真正式文档，更新 AGENTS 硬同步规则及指定的导航 / 架构 / 开发 / 格式 / 协议 / 路线图 | 文档和 226 个本地链接目标有效，git diff --check | 已完成 |
| AC1.9 | 全量 Godot / Python / 原生验证 | 最终 ./tools/verify.sh --native：90 个 Godot 套件、10,817 checks，Python 254 tests，0 failed suites | 已完成 |

## 实现范围

- `pysim/src/pysim/scene.py` 在文件 / 字典边界校验并取得独立数据；schema.json 是当前 Godot schema 的受测副本。未使用的行为树与 capture / fps 导出仍完整校验，会话才按阶段边界拒绝。
- json_text / _numbers 复现严格语法与 Godot 数字编码；Grisu2 来源、版权和完整 Apache 2.0 许可随包保留。
- cells / kernel / observation 实现八种标准动作、Priority 调度、60 单位时刻、整帧 camera / timer 顺序、占位 / 视野、检测 / 触发 / 开门、拾取 / 摧毁 / jump 及有序观测和世界事件。directInput 自动 wait，formatInput 外部决策。
- protocol 提供行 / 字典和便捷接口。receive 只收消息，advance 才推进，可重现同一轮 TCP 收取多个消息时的 not_waiting。exchange 与便捷方法自动推进；reset 重建回合并保留 world_state 设置；close 后忽略输入。
- Godot 生产修改仅为 D8 的 JSON 写出：StrictJson.stringify 修复控制字符，其他调用点共用它。未修改仿真内核或协议语义，节点 / 项目 7、导出 6、协议 3 不变。
- `tests/pysim_parity/` 经事务创建并保存真实项目，再导出给 Python；Python 通过 TCP 与真实 run_sim.gd 对拍，不使用第二份参考模拟器。新增 Godot 脚本与 `.gd.uid` 一起交付。

使用方式、错误代码、模块对应及后续同步要求见 [Python 仿真](../../python_sim.md)。行为树 / 交互规则实现属于阶段 2，torch、奖励适配与性能记录属于阶段 3，本次未提前实现。

## 验证与偏差

### 环境与命令

- Godot `4.7.2.stable.official.ed1daf0bf`；uv `0.11.5`；Python `3.12.13`，macOS arm64。
- `uv run --project pysim --locked pytest`：将 UV_PROJECT_ENVIRONMENT 指向仓库 `.godot/python-sim-1/clean-env` 的绝对路径，使用全新环境，254 passed，49.91 秒，退出 0。183 个 JSON / 场景 / 几何 / API 测试，71 个真实 Godot 相关测试。日志 `.godot/python-sim-1/clean-env.log`。
- `./tools/verify.sh pysim`：已验证单选接入；随后全量再次运行最终 254 项 Python 测试。
- D8 定向 `./tools/verify.sh strict_json node_codec project_storage scene_export sim_protocol`：分别 63 / 832 / 553 / 53 / 81 checks，全部 0 failures。日志 `.godot/python-sim-1/godot-json-final.log`。
- `./tools/verify.sh --native`：最终整轮退出 0，资源导入、56 个 Godot headless + 34 个 native 套件、Python 套件全部通过，0 failed suites。Godot 汇总 10,817 checks（不计 Python 互操作子进程中的 5 项 UI 检查），pytest 254 passed，51.74 秒。完整日志 `.godot/python-sim-1/full-native-final.log`，本轮各套件日志存 verification-final/，汇总 final-results.json，对拍快照 parity-final.json。
- 负向门禁：缺少 uv 明确退出 2；`PYSIM_REQUIRE_GODOT=1` 且指定不存在的 Godot 时退出 1；不要求 Godot 的独立 pytest 则跳过。这些是刻意验证拒绝分支，记录在 `.godot/python-sim-1/gates.json` 及 gate-*.log。
- `bash -n tools/verify.sh`、`git diff --check` 通过。所有缓存、临时项目、探针与日志均留在忽略的 `.godot/` 或 Python 缓存目录，未写入仓库 fixture。

### 对拍覆盖

最新完整会话结果见 `.godot/pysim-parity/summary.json`，各次运行独立统计在 results/generated-*/；不会累加旧轮次。

| 项目 | 结果 |
| --- | --- |
| 完整会话 | 60 个随机、7 个定点；各 2 回合，共 134 回合 |
| 服务端消息 | 3,617 条，从 hello 开始全部逐字节一致 |
| 观测 / Quota / 控制 | local、map、global；Quota 1–5；formatInput 与 directInput；60 个随机会话含分数时刻 |
| 动作 | up、down、left、right、wait、pick、destroy、jump |
| 动作失败 | blocked、destination_blocked、out_of_grid、target_missing |
| 世界事件 | action、enter、exit、event_trigger、event、open、notice、timer |
| 协议错误 | malformed_json、invalid_message、unknown_type、not_started、missing_actions、unknown_character、invalid_action、not_waiting、episode_ended |
| 定点场景 | 同刻抢格、拾取抢同一目标、目标先被摧毁、跳跃终点占位、越界、切帧 / timer、视野角落 |
| 独立对照 | close-before-start、合法 NUL 转义、schema / 版本 / 浮点、真实编辑器与 CLI 导出；这些不计入上面的 67 个完整会话 |

失败时会保存客户端 / 两侧服务端记录、第一处字节差异与复现项目到 `.godot/pysim-parity/failures/case-<seed>/`。完成的对拍轮次没有服务端字节差异。

### P6 确认与阶段解释

1. 探针发现合法 `\u0000` 经 Godot 现有解析变成 U+FFFD（�）。按 P6 交回用户，用户明确选择「复现 Godot，并在文档说明」。pysim 因此复现该解码行为，原样未转义 NUL 仍拒绝；实际 TCP 用例核对 unknown_type 中文消息，正式文档说明读写差别。未改动 Godot 解析器。
2. AC1.5 的「全部协议错误（busy 除外）」按阶段边界验证：阶段 1 的无规则内核不产生出局，eliminated 只能在阶段 2 的 capture / fps 场景触发。此次覆盖全部 9 种阶段 1 可达错误；eliminated 留给 AC2.2，不伪造运行状态去声称已经对拍。busy 仍为连接层错误，按计划不在 Python 进程内模拟。
3. 开发中修正测试假设：项目清单每次保存都会更新 revision，第二次保存比较排除该字段而保持节点文本逐字节核对；target_missing 定点场景的交互动作恰好全可用，不要求每个场景都有 unavailable，改由随机场景覆盖，并让定点断言实际产生对应失败原因。还修正了测试夹具参数重名与碰撞位设置。没有为测试改变 Godot 生产语义。
4. 首轮全量中的 native_scene_context 在首个综合断言失败，日志保留于 `.godot/python-sim-1/full-native.log` 和 verification-first/native_scene_context.log。未修改代码，单独 `./tools/verify.sh --native scene_context` 复跑的 headless / native 各 18 checks 均通过；从头重跑的第二轮完整 --native 也全部通过。失败未重现，未将其宣称为已定位或已修复的问题；保留首轮失败与两次成功复验的证据供独立审查。

## 交接

范围为执行基线到本报告引入提交的全部差异。请 Claude Code 独立核对 AC1.1–AC1.9，重点检查加载校验完整性、D8 输出范围、内核 / 观测 / 游标顺序、对拍生成器的有效覆盖及 verify 门禁；一并核对 NUL 的用户确认和 eliminated 的阶段 2 续验说明。实现完成和独立验收通过分别记录；阶段 2 等用户另行授权。
