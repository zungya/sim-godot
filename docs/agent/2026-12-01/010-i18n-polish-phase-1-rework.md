# i18n-polish：阶段 1 修复 R1–R2 返工汇报

- 任务 ID：i18n-polish
- 日期：2026-12-01（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：待复审（R1–R2 已修复，验证完成）
- 依据：[R1–R2 返工单](009-i18n-polish-phase-1-rework-plan.md)，交接提交 `9a52456a5529fbad77c34796a479af16921acac1`；[原计划](007-i18n-polish-plan.md)（`ac47f92`）；[阶段 1 执行汇报](008-i18n-polish-phase-1-execution.md)（`887f9c7`）。
- Git 基线：`9a52456a5529fbad77c34796a479af16921acac1`，`master`，开始时工作区干净。
- 审查目标：代码、测试、本报告与索引同提交；实际 head 从本报告的引入提交确定，不预填自身 SHA。
- 下一接手者：Claude Code。

## 按问题 ID 的修复与证据

| ID | 修复 | 验证与结果 | 状态 |
| --- | --- | --- | --- |
| R1 | 缺少 PyTorch 时的 ImportError 改为英文；SceneError 的行号改为 ASCII `(line N)`；Godot 与 pysim 的抓捕者发起抓捕、逃方碰撞被抓、health 击倒及掉落说明全部使用 ASCII 双引号包住名称 | Godot 英文契约 13 checks、交互规则 51 checks，均 0 failures；Python 英文契约与可选依赖检查共 33 passed。完整 `--native` 验证 124 个 PASS 条目、0 failed suites，pysim 737 passed | 已完成 |
| R2 | `sim_protocol.md` 开头的「错误代码、中文消息」和 `python_sim.md` GPU 说明中的「JSON 字符串、中文消息」均改为「消息文字」 | 对照返工单逐处检查，两份文档只有对应的一行文字变更，均不再含「中文消息」 | 已完成 |

### R1：契约和关联断言

- `verify_i18n_contract.gd` 与 `test_english_contract.py` 都在原有汉字范围外，增加对 U+3000–U+303F、U+FF00–U+FFEF 的拒绝检查；登记表 / schema、固定协议错误与库说明使用这一检查。
- 新增共用夹具 `tests/fixtures/i18n_messages.json`。两种内核各自实际执行两种抓捕、拾取后击倒与掉落，四条消息都与同一份 ASCII 英文夹具精确相等，保证两端文字一致。
- Python 新增三个测试：隔离子进程拦截 torch 导入，检查缺依赖时的完整英文 ImportError；实际运行 `python -m pysim check` 读取第二行缺闭合括号的 JSON，检查非零退出、空 stdout、`JSON_SYNTAX`、ASCII `(line 2)` 及无中文 / CJK 标点；检查四类库说明。
- 两份契约测试均保留用户数据往返，并用 `地图「样例」（Ａ）😀` 确认中文及 CJK 标点仍按用户输入保存、导出，不被英文模板检查误删。
- `verify_analysis_dynamic.gd` 的对象名称检查只针对 `eliminated` 原因改为要求 ASCII 双引号。其他分析 UI 说明仍按原有中文引号检查；code、step、time、tick、对象名称覆盖与其他语义断言不变。这是 R1 修改内核说明所需的关联断言，不改 N3 的界面文字。

## 验证与环境

产物全部位于 `.godot/i18n-polish-phase1-rework/`，不入库。

| 检查 | 实际结果 |
| --- | --- |
| `./tools/verify.sh i18n_contract interaction_rules` | 退出 0；英文契约 13、交互规则 51 checks，0 failures；`contracts-godot.log` |
| `uv run --project pysim --locked pytest pysim/tests/test_english_contract.py pysim/tests/test_optional.py` | `33 passed in 0.39s`；`contracts-python-recheck.log` |
| `SIM_FRONT_NODE=… ./tools/verify.sh --native` | 退出 0；124 个 PASS 条目（导入、77 个 Godot headless 套件、pysim、45 个 native 套件），0 failed suites；pysim `737 passed in 171.74s (0:02:51)`；`verify-native.log` |
| 两端生产代码核对 | 对照基线，Python 忽略字符串常量后 AST 相同；Godot 忽略字符串与注释后的代码相同；仅改固定文字 |
| `git diff --check` | 通过（空输出） |
| 真实设置、用户编辑器与范围核对 | 设置文件内容 SHA-256 / 纳秒修改时间与运行前完全相同，原先不存在的 gateway.json 仍不存在；编辑器 PID 76132 保留。N1–N3 指定的文字及界面布局保持原样；schema、版本、计划 / 既有交接记录未修改 |

定向检查首次发现新 Python 掉落测试场景没有登记 pick 动作，因此未产生掉落事件；只补齐测试角色的动作登记后通过，未改变仿真实现或语义。最终验证结果与该次调试日志分开保存。

运行 native 前通过 CGSession 确认屏幕未锁定，使用本次验证进程范围内的 `caffeinate -di`。Node.js 使用 `SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node`。测试使用隔离的项目 / 设置、空闲端口，不打开真实浏览器，不关闭用户原有的 Godot 编辑器。真实设置在验证前后比较 SHA-256 与纳秒修改时间。

完整协议覆盖仍为 internal `157/157`、panel-godot / panel-python 各 `56/56`，无缺失或额外用例；三链路汇总的 `matched` / `complete` 均为 true。统计副本为 `protocol-coverage.json`、`parity-summary.json`、`gateway-parity-summary.json`。

## 范围与交接

只修 R1–R2。R1 的 pysim.rl 改动仅为缺少可选依赖时的 ImportError 文字；不改张量编码、批量环境、观测或仿真语义。协议 / 导出 / 节点 / 项目 / 记录版本及 schema 不变。R2 只改指定两处文字；返工单 N1–N3、阶段 2 均未处理，计划与既有交接记录不改，不推送。

请 Claude Code 复审 R1–R2，重点核对 ASCII 标点、缺依赖与 CLI 错误的英文契约、两端共用消息夹具和完整验证结果。
