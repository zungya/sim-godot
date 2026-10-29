# signal-gateway-polish：阶段 1 T1–T8 执行汇报

- 任务 ID：signal-gateway-polish
- 日期：2026-10-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 实现与验证完成，待 Claude Code 独立验收
- 依据：用户授权「开始 signal-gateway-polish 阶段 1，按 docs/agent/2026-10-29/009-signal-gateway-polish-plan.md（计划提交 0d1d064）执行」；[计划](../2026-10-29/009-signal-gateway-polish-plan.md)交接提交 `0d1d0640c5a70c9639c4c20c895eafcd001b9b32`，承接[signal-gateway 阶段 2 复审](../2026-10-29/008-signal-gateway-phase-2-review.md)（`20a9ac0`）。
- Git 基线：`0d1d0640c5a70c9639c4c20c895eafcd001b9b32`。
- 审查目标：代码、测试、正式文档与本汇报同提交；真实范围为上述基线至本汇报引入提交，由该提交解析 head。
- 范围：阶段 1 T1–T8、P1–P8、AC1.1–AC1.8。阶段 2 T9 未实施。节点 / 项目 / 导出 / 协议保持 9 / 9 / 8 / 5，记录格式仍为 sim-gateway-record / 1；不改内核、观测或 RL 输入。
- 下一接手者：Claude Code（阶段 1 独立验收）。

## 完成与证据

| AC | 结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1（T1–T2） | 新增 NodeTypes.signal_declaration，由 signal_payload.keys_from 判断声明属性。Inspector 与 KeyValuesEditor 不再按类型名 / fields 属性名分支；SceneOps、SignalFields 与默认 payload / 切换目标从同一登记取得声明及 payload 名。通道按钮「+ 添加字段」，物品保留「+ 添加属性」 | signal_gateway 49 项；signal_gateway_ui headless / native 各 36 项，新增按钮 / 占位与物品真实编辑检查，物品编辑后通道和三个引用动作所属规则身份保持；原有同步、撤销、Script 拒绝与切换断言保留 | 已完成，待验收 |
| AC1.2（T3） | 两条 verify_sim_protocol 说明改为 output signal；editor_export 变量改为 channel，断言不变；context.notice 未改 | 差异核对；默认协议 / 编辑器导出测试 | 已完成，待验收 |
| AC1.3（T4） | error_summary 统一省略空文件 / 路径段，POST 场景根路径显示 $，panel.js 同样省略空段。记录字段、高亮与信号 / 观测投影不变 | 错误摘要 3 项；切换到坏 JSON / 不存在文件的返回代码、路径与原来源保持；localhost 浏览器实际显示「JSON_SYNTAX · $ · 对象键必须使用双引号（line 1）」 | 已完成，待验收 |
| AC1.4（T5） | 启动 IO 边界为外部 / 面板端口、记录文件补中文上下文，__main__ 沿用原非零退出与 stderr；没有改变退出码或就绪行 | 两端口占用断言明确端口和用途；记录文件打不开断言具体路径，均 stdout 为空 | 已完成，待验收 |
| AC1.5（T6） | POST 接受本面板端口的 localhost / 127.0.0.1，其他 Origin 拒绝，无 Origin 行为保留；就绪行仍为 127.0.0.1 | 4 种 Origin 分别检查 source / replay；浏览器从 http://localhost:8769/ 应用来源并通过真实文件选择打开 JSONL | 已完成，待验收 |
| AC1.6（T7） | Python 客户端 ConnectionError 归为客户端断开；Godot 两方向分别辨认读端 / 写端，按先完成的转发结果归因。发送时向客户端写失败仍归客户端，Godot 首先 EOF 仍归上游。半关闭继续排空，其他 OSError 保留 CONNECTION_IO | 实际 RST 覆盖 Python / Godot 空闲 / Godot 发送中；发送用例安排接收错误晚一个事件循环，强制检验发送端归因；假上游首先关闭检查；两来源注入 EIO 正向检查；4 项真实半关闭 / 完整关闭回归 | 已完成，待验收 |
| AC1.7（T8） | 新增默认 test_gateway_polish：无效来源切换、SOURCE_LOOP、Origin、仅改版本的完整记录、事件 / 回复无内部字段且快照修改不回写；不加立即转发计时测试 | 新文件 19 项通过；11 种源码副本变异均检出，包含 P8 全部缺口，见下表 | 已完成，待验收 |
| AC1.8 | 更新 python_sim、development 与 README；测试由默认 pytest 收集，Godot 套件名单不变 | 完整 ./tools/verify.sh --native：98 个 Godot 套件 / 11,161 项检查、659 项 Python 测试通过，内核与网关对拍一致；173 处文档链接、git diff --check 通过 | 已完成，待验收 |

## 实现说明

- 登记 helper 返回对应 payload PropertySpec，普通属性返回 null。SceneOps.set_signal_fields 的声明属性参数由属性行传入；设置属性、同步值及新建 / 切换通道 payload 都使用 keys_from / name。SignalFields 的 payload / synchronize 接收登记名，没有增加序列化字段。
- KeyValuesEditor 的声明 / 固定字段显示状态由登记推导；共用静态模板的物品默认按钮文案不变，绑定声明时更新为「+ 添加字段」。物品自定义属性依旧经普通 EditorContext.edit 事务，不触发通道同步。
- 中文启动错误在实际文件打开 / 监听边界补上下文，避免 CLI 猜测失败发生在哪一个端口。普通 IO 错误与连接重置分开处理，没有把所有 OSError 当成正常关闭。
- Godot 转发使用 as_completed 获取最先观察到的结束，返回包含方向、实际失败端和 EOF 的结果；写向谁失败就归因谁。客户端 EOF 仍向 Godot write_eof 并等待反向转发。协议字节、调度与记录结构不变。
- T9 的推送 / 离线渲染、计数和性能上限均未实施，留待阶段 1 验收后由用户另行下达阶段 2 指令。

## 验证与偏差

- `./tools/verify.sh signal_gateway signal_gateway_ui logic_editor_ui logic_templates_ui` 的初轮中，新测试变量 item 与既有局部变量重名导致解析错误，改名为 custom_item；随后物品用例因新建后未等布局就点击未命中，改用与既有物品套件相同的 frames 等待，并在取行前断言实际创建成功。没有添加生产控件生命周期守卫。
- `./tools/verify.sh --native signal_gateway_ui object_signals`：headless 36 / 41、native 36 / 42 项通过（`godot-ui-local.log`）；signal_gateway 49、logic_editor_ui 49 与 logic_templates_ui 91 的相关检查通过，最终以完整 native 汇总为准。
- `uv run --project pysim --locked pytest pysim/tests/test_gateway.py -x`：43 项通过，8.67 秒（`python-local.log`）。新 `test_gateway_polish.py -x`：19 项通过，5.76 秒（`polish-local.log`）。
- 真实生命周期局部命令 `pytest pysim/tests/test_gateway_parity.py -k 'half_close or full_close_after_close' -x`：4 项通过、110 未选择，10.32 秒（`lifecycle-local.log`）。
- 以下变异只在 `.godot/signal-gateway-polish-phase-1/mutations/` 的独立源码副本中运行，确认导入路径确为副本；每个变异由对应语义断言或 pytest.raises 拒绝条件检出，不以导入 / 脚本错误充数。脚本 `check-mutations.py`，汇总 `mutations/summary.json`；检查脚本最初只识别 AssertionError，已补上 pytest.raises 的 DID NOT RAISE 结果识别，再整轮通过。

| 变异 | 检出检查 |
| --- | --- |
| 切换不校验 Python 文件 | 无效文件返回代码 / 路径，来源不变 |
| 启动不检查 SOURCE_LOOP | 禁止输出 ready，非零退出且 stderr 含 SOURCE_LOOP |
| 忽略 Origin | 外部 Origin 的 source / replay 被拒 |
| 忽略记录版本 | 对有效记录只把 version 改为 2，必须拒绝 |
| 事件快照直接带出内部行 | 无内部字段 / 所有权 |
| 回复快照直接带出内部行 | 无内部字段 / 所有权 |
| 事件快照嵌套值不复制 | 修改快照后 Journal 保持原值 |
| 隐藏所有 IO 错误 | EIO 必须记录 CONNECTION_IO / error |
| Python RST 仍记 IO 错误 | 必须是客户端断开，无 io_error |
| 发送写失败归读端 | 发送中 RST 必须归客户端 |
| 错误摘要保留空段 | 完整期望摘要 |

- localhost 浏览器实际验证成功应用有效 Python 来源，坏 JSON 根路径提示没有空段，真实文件选择打开记录进入离线回放；证据 `browser-qa.json`、`localhost-replay.png`。临时服务与浏览器已关闭。
- 完整 `./tools/verify.sh --native` 退出码 0，0 个失败套件。headless 61 个套件 / 9,156 项检查，native 37 个套件 / 2,005 项检查，共 98 个 Godot 套件 / 11,161 项检查；659 项 Python 测试通过，324.52 秒。日志 `full-native.log`，逐套件汇总 `verification-summary.json`。
- 内核真实对拍：120 个随机 + 35 个定点会话、310 局、13,970 条服务端消息，matched / complete 均为 true（`kernel-parity.json`）。网关两种来源各 20 个随机 + 35 个定点会话、110 局、4,150 条服务端消息，各自 matched / complete 均为 true；合计 110 个会话、220 局、8,300 条消息（`gateway-parity.json`）。
- 173 处本次变更 Markdown 的本地链接 / 锚点检查通过（`check_links.py`、`links.json`）；`git diff --check` 通过，历史交接文件未修改。日志与人工证据统一在 `.godot/signal-gateway-polish-phase-1/`。
- 阶段 1 不改变仿真、schema 或 RL 输入；按计划运行完整 native（含 Python 与真实对拍），不额外运行 torch / display。没有产品决策或范围变更。

## 交接

请 Claude Code 以本汇报引入提交为 head，验收 AC1.1–AC1.8：重点复核登记推导、物品编辑不走同步、两种本地 Origin、错误文案、RST 的读 / 写端归因与普通 IO 不隐藏，并复跑相应变异、真实生命周期与完整 native。独立通过后，再由用户决定开始阶段 2 T9。
