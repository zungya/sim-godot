# transport-perf：阶段 2 复审与验收

- 任务 ID：transport-perf
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（审查会话，即本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 2）。R1–R4 全部关闭，AC5–AC8 通过；阶段 3 等待用户下达执行指令
- 依据：
  - [计划](../2026-11-12/001-transport-perf-plan.md)（交接提交 720c87e，用户确认 D1–D9）；
  - [阶段 2 执行汇报](../2026-11-12/004-transport-perf-phase-2-execution.md)（85d137e）；
  - [阶段 2 返工计划](../2026-11-12/005-transport-perf-phase-2-rework-plan.md)（2d61873）；
  - [阶段 2 返工汇报](../2026-11-12/006-transport-perf-phase-2-rework.md)（Codex）。
- Git 基线：2d61873dafd972a28da4ceb11f94f68eaeddecbb（返工计划提交）
- 审查目标：2d4f3dd565a15fff5f4d040f54317df818977bbf（Codex 返工提交）。阶段 2 的全部改动为 5acef9b..2d4f3dd
- 下一接手者：用户（决定是否开始阶段 3）；阶段 3 由 Codex 在 sim-rl 执行

## 审查范围

2d61873..2d4f3dd 共 12 个文件，逐行阅读了：

- **测试接入：** `protocol_contract.py`、`conftest.py`、`test_gateway_parity.py` 和 `generate.gd` 的改动；
- **新增回归：** `test_protocol_contract.py`；
- **其他文件：**
  - `test_protocol_schema.py` 的格式调整；
  - pyproject 与 uv.lock；
  - 两份接口文档；
  - 返工汇报与索引。

另做六项独立核对：

1. **全套验证：** 重跑 `./tools/verify.sh` 并计时。
2. **文档说明：** 用脚本把修改前（5acef9b）两份接口文档代码块里的注释与现在逐条比对。
3. **格式调整：** 比较 85d137e 与返工后 `test_protocol_schema.py` 的 AST。
4. **两个校验器的差分：** 把真实消息随机变异后，分别交给 jsonschema-rs 与 jsonschema 判定并比较结论。规范副本上也做同样比较。
5. **对拍流变异：** 在规范副本上删掉只出现在对拍流里的字段和事件分支，只运行 test_parity.py，看快速校验器能否发现。
6. **覆盖完整性：** 在测试副本中让面板对拍少跑一个用例，再完整运行。

## 结论

**通过。** R1–R4 全部修复。阶段 2 的 AC5–AC8 在首次审查中已核实规范、编码规则与兼容策略、真实消息与枚举核对；当时的四项问题现已关闭，阶段 2 验收通过。

- **验证用时：** 完整验证与阶段 1 持平，逐行校验的条数与阶段 2 相同。
- **校验器替换：** 快速校验器在合法与非法输入上都与 jsonschema 结论一致。
- **覆盖完整性：** 完整运行时，覆盖不全会直接失败并列出缺少的用例。

## 问题与处置

| ID | 修复与复核证据 | 状态 |
| --- | --- | --- |
| R1 | **接口文档的逐字段说明已恢复。** 中英两版代码块各有 34 条注释，与 5acef9b 版本逐条比对：<br>① 33 条原文一字不差；<br>② global 一条原文带 `{ … }` 省略号，改为「仅 observation_level=global 的角色有 global 字段，完整结构见第 7.3 节」（英文对应），符合「不重新引入省略号」；<br>③ 代码块内没有省略号；<br>④ 章节号与 5acef9b 相同，「第 7 / 8 / 9 节」「第 7.3 节」的引用仍然正确；<br>⑤ 中英逐条对应，文档示例的规范校验通过 | 关闭 |
| R2 | **规范校验提速，仍逐行全量校验。** 真实消息流改用预编译的 jsonschema-rs 0.60.3，只在测试依赖中，有 macOS、Linux、Windows 的 abi3 wheel；jsonschema 继续负责元规范检查、文档示例和反例。<br>**用时：** 本次完整验证 pytest 160.55 秒、总计 197.85 秒。阶段 1 为 160 / 197 秒，阶段 2 返工前为 343 / 380 秒，增量远低于 30 秒的上限。<br>**条数：** 覆盖报告显示仍校验 22,470 条服务端行与 18,843 条客户端行，与阶段 2 相同，逐行校验累计 1.66 秒。<br>**结论一致：** 对拍消息是确定的，阶段 2 用 jsonschema 全部通过，本次用 jsonschema-rs 也全部通过。新增的默认测试还核对了两者在文档示例与反例上一致。审查差分与流内变异的结果见下文 | 关闭 |
| R3 | **只调整了格式。** 新旧两版 `test_protocol_schema.py` 的 AST 完全相同；现在是常规空格与换行 | 关闭 |
| R4 | **完整运行时覆盖不全直接失败。**<br>**预期用例：** 按生成器的 `cases.json` 加上新增的 `key-door-case.json` 计算预期用例 ID；面板路径与实际测试共用 `panel_cases` 选择随机子集，不再写死数量。<br>**完整运行：** `PYSIM_REQUIRE_GODOT=1` 时强制加载清单，结束时缺少或多出任一 ID 都失败，然后必做枚举比较。<br>**局部运行：** 只写报告；覆盖完整时仍做枚举比较。<br>**单元测试：** 新增测试覆盖缺用例、数量相同但 ID 不同、未加载清单和枚举不一致。<br>**实测：** 审查副本结果见下文 | 关闭 |

## 独立实测

**全套验证：** `./tools/verify.sh` 退出 0，65 个流程项全部 PASS，695 项测试全部通过。pytest 160.55 秒，总计 197.85 秒。覆盖报告 complete=true：内部 156、面板 Godot 55、面板 pysim 55，与预期 ID 完全相同。用户的 Godot 编辑器在验证期间保持打开（与此前各次验证相同，CPU 约 0.7%），没有关闭。

**两个校验器的差分：** 素材取自 key_door、fps 和 30×30 探针三个场景，每个场景分别用 world_state 为 true 和 false 运行，得到全部五种服务端消息：

- 1,582 条服务端消息与 1,054 条客户端消息；
- error 消息包含 7 种错误码。

在这些消息上做了 36,000 个随机变异：删字段、加字段、换类型、换枚举字符串、改数值范围、改列表、替换子树。

- **真实规范：** 共比较 38,636 条，其中 31,192 条被 jsonschema 判为非法，两个校验器的结论全部一致。
- **15 个规范副本：** 首审的 14 个变异加上 area_exit 事件分支删除，每个副本抽样 800 条（服务端、客户端各 400 条），又比较了 12,000 次，也全部一致。

**对拍流变异：** 两个规范副本都在约 7 秒内被发现。只运行 test_parity.py，且没有设置 `PYSIM_REQUIRE_GODOT`，所以失败只可能来自逐行校验。两次都在 `protocol_contract.py:58`（快速校验器）抛出 `jsonschema_rs.ValidationError`：

- **删去 dropEvent 的 source：** `test_phase_two_fixed[fps_detection_order]` 的真实 ended 消息被拒绝；
- **从 worldEvent 删去 eliminatedEvent 分支：** `test_phase_two_fixed[runner_into_catchers]` 的真实 ended 消息被拒绝。

返工汇报另外删去了 area_exit 分支，同样被拒绝。

**覆盖完整性：** 测试副本只把 `test_gateway_parity.py` 的参数范围改成 `range(RANDOM_CASES + FIXED_CASES - 1)`，即面板对拍少跑最后一个固定用例 signal_fields。这模拟以后增删用例时忘了同步参数的情况。

在 `PYSIM_REQUIRE_GODOT=1` 下完整运行：693 项通过，1 个错误，退出 1。错误是会话收尾时的「Protocol schema coverage incomplete」，明确列出 panel-godot 与 panel-python 都缺少 20154，内部链路完整。

这与返工汇报中「漏跑内部 logic_nochange（20153）」的实验互补：一个是面板路径，一个是内部路径；一个改参数范围，一个用 deselect。

**非阻塞，记为后续整理项，本次不处理：**

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N8 | `test_protocol_contract.documented_values` 与 `test_protocol_schema.test_all_documented_json_blocks_and_inline_messages` 重复了一套文档代码块和行内消息的提取逻辑。这是因为 R3 限定原文件只改格式 | 后续整理时合并成一个共用的提取函数 |
| N9 | **Godot 回环接入检查偶发失败。** 返工首轮完整验证中，interaction_protocol 的「Rule protocol attaches to a real loopback panel link」失败过一次，单独重跑和最终验证都通过。原因是 `tests/helpers/simulation_panel_fixture.gd` 的 `accept()` 发出 link accepted 后只泵一帧就返回；`SimulationLink.accepted()` 要在 `poll()` 读到这一行之后才为真，回环数据晚到时检查就会失败。这次返工没有改动该夹具或链路，问题来自 gateway-hub | `accept()` 发出结果后，像等待连接那样有上限地泵到 `_link.accepted()` 或 `_link.ended()` |

此前的 N1–N7 仍作为后续整理项，本次未处理。

## 验收证据与交接

审查脚本与日志都在 `.godot/review-transport-perf/`，不入库：

| 核对 | 脚本 | 日志 |
| --- | --- | --- |
| 全套验证 | `./tools/verify.sh` | `verify-rework.log`。覆盖报告的数字在验证结束后立即读取；`.godot/protocol-schema/coverage.json` 随后被变异运行覆盖 |
| 文档说明比对 | 会话内脚本，比对 `interface-zh-before.md` / `interface-en-before.md` | — |
| 两个校验器的差分 | `schema_differential.py` | `schema-differential.log` |
| 对拍流变异 | `schema_mutants.py`（stream-field、stream-branch） | `stream-field-rework.log`、`stream-branch-rework.log` |
| 覆盖完整性 | `r4_omit_case.py`（测试副本在 `r4-copy/`） | `r4-omit-case.log` |

测试使用夹具分配的空闲端口，子进程保留 HOME 等环境；没有打开浏览器，也没有写入真实设置。

阶段 2 验收通过，阶段 3（sim-rl 客户端）待用户下达执行指令后由 Codex 执行。本次未推送。
