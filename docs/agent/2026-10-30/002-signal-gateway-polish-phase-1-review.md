# signal-gateway-polish：阶段 1 验收

- 任务 ID：signal-gateway-polish
- 日期：2026-10-30（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1）
- 依据：[计划](../2026-10-29/009-signal-gateway-polish-plan.md)（交接提交 0d1d064）的阶段 1、T1–T8、P1–P8 与 AC1.1–AC1.8；[Codex 阶段 1 执行汇报](001-signal-gateway-polish-phase-1-execution.md)
- Git 基线：0d1d0640c5a70c9639c4c20c895eafcd001b9b32
- 审查目标：c5ec5c1f029e8e5023c1e68c33a4023d9eb7adc4（signal-gateway-polish 阶段 1 执行提交）
- 下一接手者：用户（可向 Codex 下达阶段 2 执行指令）

## 审查范围

0d1d064..c5ec5c1 的 22 个文件：

- **编辑器（Godot）：**
  - 新增 `NodeTypes.signal_declaration`，按 signal_payload 的 keys_from 判断某属性是否为字段声明；
  - Inspector 的同步入口、KeyValuesEditor 的占位与添加按钮、SceneOps 的同步与切换目标、SignalFields、规则模板的默认 payload，都改用这份登记；
  - 测试：signal_gateway 加分类检查；signal_gateway_ui 加两种按钮文字、占位文字，以及物品自定义属性用真实操作编辑且不触发同步；verify_sim_protocol 与 editor_export 改掉 notice 旧称。
- **中间件（pysim.gateway）：**
  - 错误摘要省略空段；切换来源时场景根路径返回 `$`；
  - Origin 同时接受 localhost；
  - 外部端口、面板端口与记录文件的中文错误说明；
  - 客户端连接重置归为客户端断开；转发按读端 / 写端归因；
  - panel.js 显示错误时省略空段。
- **pytest：** 新增 test_gateway_polish（19 项）；test_gateway 补两处断言。
- **文档：** python_sim、development、README。

逐行阅读差异，对照计划的 T1–T8、P1–P8 与 AC1.1–AC1.8。另做五项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 连接生命周期探针，以及「Godot 正在发送时客户端重置」30 次试验。
3. 命令行错误矩阵。
4. 浏览器：分别经 127.0.0.1 和 localhost 打开面板，走完整套面板流程。
5. 错误注入：Python 侧 29 种（副本中注入）、Godot 侧 8 种（就地注入后还原）。

## 结论

通过。AC1.1–AC1.8 全部满足。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | 满足。Inspector 与 KeyValuesEditor 不再按 signalFormatOut 或 fields 分支，编辑器中这个类型名只剩类型登记一处。是否同步、占位文字、按钮文字都由 keys_from 登记推导；SceneOps 与模板创建同样取自登记。通道「字段」按钮为「+ 添加字段」，物品「自定义属性」仍为「+ 添加属性」；真实操作编辑自定义属性后，通道与引用规则的节点身份不变。Godot 侧 8 种注入全部被检出（见下文） |
| AC1.2 | 满足。verify_sim_protocol 的两条说明改为 output signal，editor_export 的变量改为 channel，断言不变；`context.notice`（编辑器状态提示）未动 |
| AC1.3 | 满足。错误摘要按「代码 · 文件 · 路径 · 原因」排列并省略空段；切换来源时根路径返回 `$`。浏览器中显示「JSON_SYNTAX · $ · 对象键必须使用双引号（line 1）」和「BACKEND_UNAVAILABLE · 127.0.0.1:端口 · 原因」，整条时间线没有空段；记录字段与高亮级别不变 |
| AC1.4 | 满足。外部端口被占时为「无法监听 127.0.0.1:端口（外部端口）：原因」，面板端口为「（面板端口）」，记录目录不存在时为「无法打开记录文件 路径：原因」；均以 1 退出，stdout 为空。其余错误（SOURCE_LOOP、文件不存在、无 formatInput）不变 |
| AC1.5 | 满足。Origin 为 127.0.0.1 或 localhost 的面板端口时 POST 正常，其他 Origin 返回 ORIGIN。经 `http://localhost:面板端口/` 打开面板，用表单切换来源、用真实文件选择打开记录都成功，整套浏览器检查通过 |
| AC1.6 | 满足。会话中途 RST，两种来源都记为「意外断开 · 客户端断开」，没有 io_error（此前 Python 来源记「连接 IO 失败」）。Godot 正在发送时客户端重置，30 次都记为「客户端断开」（此前 30 次都是「Godot 后端断开」）。Godot 被杀仍记为「Godot 后端断开」。三种半关闭仍三方逐字节一致；普通 IO 错误仍记 CONNECTION_IO |
| AC1.7 | 满足。test_gateway_polish 纳入默认 pytest。上一轮存活的 5 种变异（切换不校验 Python 文件、启动不查 SOURCE_LOOP、不查 Origin、回放不查版本、快照带出内部字段）现在全部被检出。「立即转发的时延」按 P8 不加计时测试 |
| AC1.8 | 满足。`./tools/verify.sh --native` 全部通过；python_sim、development、README 已同步；172 处本地链接有效；`git diff --check` 通过 |

### 错误注入

**Python 侧（29 种，副本中注入，跑 test_gateway 与 test_gateway_polish）：** 检出 28 种。

- 本阶段 17 种全部检出：错误摘要保留空段、POST 根路径为空、三处命令行说明改回系统原文、不接受 localhost、不查 Origin、Python 来源 RST 记为 IO、Python 来源隐藏全部 OSError、转发写失败归读端、读失败归对端、转发隐藏全部 OSError、切换不校验文件、启动不查 SOURCE_LOOP、回放不查版本、快照带出内部字段、快照只浅复制。
- R1、R2 的回归 12 种中检出 11 种。存活的 1 种是「转发写端的连接错误改为直接抛出」，见非阻塞说明 2。

**Godot 侧（8 种，就地注入，跑 signal_gateway、signal_gateway_ui、logic_editor_ui、logic_templates_ui）：** 全部检出，原因见下：

- **由对应断言检出（6 种）：**
  - Inspector 不经同步直接修改 → signal_gateway_ui「改名保留三个动作的值」；
  - 任意属性都算字段声明 → signal_gateway 的分类检查；
  - 添加按钮固定为「+ 添加属性」→ signal_gateway_ui 的按钮文字；
  - 声明的占位改回「属性名」→ signal_gateway_ui 的占位文字；
  - 同步时重置为默认值 → signal_gateway 与 signal_gateway_ui 的改名保留值；
  - 切换目标不保留同名值 → signal_gateway、signal_gateway_ui、logic_templates_ui 的切换断言。
- **测试走到该路径时出现运行时错误、套件立即中止（2 种）：**
  - 自定义属性也走同步 → signal_gateway_ui 编辑自定义属性时，在 SceneOps 中访问空声明；
  - 模板默认 payload 丢失 → 新建的规则行无效、未被创建，三个 UI 套件在取行时中止。
  - 两种都不是变异代码本身的语法错误。

## 验收证据

- **默认验证：** `./tools/verify.sh --native`（Godot 4.7.2，head c5ec5c1）。61 个 headless、37 个 native，共 98 个 Godot 套件、11,161 项检查全部通过；signal_gateway 49 项，signal_gateway_ui 在两种模式下各 36 项；pytest 659 项通过（324.3 秒）。与汇报一致。
- **本次默认对拍：**
  - 内核：120 个随机、35 个定点会话，310 回合、13,970 条消息全部一致。
  - 网关：两种来源各 20 个随机、35 个定点会话，各 110 回合、4,150 条消息全部一致。
- **生命周期探针：**
  - 三种半关闭在直连、Python 来源、Godot 来源之间逐字节一致，运行器以 0 退出；
  - 记录重组的服务端字节与客户端实际收到的一致；
  - 断开原因与级别见 AC1.6。
- **浏览器：** 127.0.0.1 与 localhost 各 45 项全部通过，截图在 `browser-*/`。
- **工作区：** Godot 注入后已用 git 还原，工作区干净。
- **脚本与日志：** 在 `.godot/signal-gateway-polish-review/p1/`，不纳入 Git。

## 非阻塞说明

1. **多组声明时会丢 payload：** `SceneOps.set_signal_fields` 用 `SignalFields.synchronize` 返回的单键字典替换整个 payload，而 `set_signal_target` 和模板创建会合并全部声明。现在每种通道只有一组声明，结果相同；若以后一个通道有多组声明，同步一组时会丢掉其他组，应改为只替换对应的键。
2. **一个方向的写失败没有测试：** 「客户端还在发送、Godot 一侧先重置」时，转发向 Godot 写失败应记为「Godot 后端断开」。按代码阅读，现在的归因是对的，但没有测试覆盖：把写端连接错误改为直接抛出的变异会被 `_client` 统一记为客户端断开，现有测试发现不了。
3. **暂缓的事项：** 计划中的 T9（面板性能）属于阶段 2，按计划另行执行。

## 交接

阶段 1 验收通过。用户可向 Codex 下达阶段 2 执行指令，按计划（0d1d064）的阶段 2 与 AC2.1–AC2.4 执行。阶段 2 验收时，Claude Code 复跑计时、吞吐与浏览器检查。
