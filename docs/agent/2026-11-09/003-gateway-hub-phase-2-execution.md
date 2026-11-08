# gateway-hub 阶段 2 执行汇报

- 任务 ID：gateway-hub
- 日期：2026-11-09（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收
- 依据：[阶段 2 计划](002-gateway-hub-phase-2-plan.md)（交接提交 `f8eff84`，用户确认 P1–P6），[原计划](../2026-11-08/001-gateway-hub-plan.md)（`f939384`）的 D10、H2、D13、H8 与 AC9–AC12，以及[阶段 1 验收单](001-gateway-hub-phase-1-review.md)。
- Git 基线：`f8eff849b315408412bbc3d207e8fa8151de4c86`。
- 审查目标：代码、测试、产品文档、代理索引与本汇报同一提交。以本文件的引入提交为审查 head，范围从上述基线到该提交。
- 下一接手者：Claude Code 独立审查 AC9–AC12 与 P1–P6。

## 完成与证据

| AC | 实现 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC9 | [Hub](../../../pysim/src/pysim/gateway/hub.py) 计算当前待回复的记录与可用条件。[服务端](../../../pysim/src/pysim/gateway/server.py) 执行时重查会话、消息和确认，再向当前外部连接发送原始字节。[记录](../../../pysim/src/pysim/gateway/recording.py) 保留来源序号、当时标记、确认、目标和实际字节。待回复的 request 超出窗口后仍可从网页选取。 | [网关测试](../../../pysim/tests/test_gateway.py) 核对请求更新、回复、拒绝、reset、断开、过期确认、回放限制、窗口外请求和 CRLF 原样转发。真实 pysim 走通人工开始、外部接入与吸收重复 start、手动转发、外部动作与自动转发。无界面 Chrome 用网页点击核对人工转外部、过期确认的取消和确认。 | 已实现，待独立验收 |
| AC10 | [预检](../../../pysim/src/pysim/gateway/preflight.py) 按两条有序字节流推断可证实的回合及待回复状态。诊断随行保存，网页和离线回放显示同一原因。 | [经面板对拍](../../../pysim/tests/test_gateway_parity.py) 核对每条外部输入的转发字节、标注与真实 Godot / pysim 回错，覆盖非法 JSON / 对象 / 类型、未开始、已结束、角色集合、动作不存在。真实 pysim 另验证在列表中但不可用的动作。BOM、NUL、NUL 后非法 UTF-8、start / reset 在途、已回复后的批量 actions / observe、close 后消息都有定点覆盖。 | 已实现，待独立验收 |
| AC11 | [面板设置](../../../pysim/src/pysim/gateway/settings.py) 和 `--config` 管理外部程序端口。空闲时先绑定新端口，再关闭旧监听并原子保存。设置诊断、端口变更、绑定失败、保存结果进入记录。 | 网关测试核对实时生效、旧监听关闭、连接时拒绝、同端口无操作、绑定失败保留原监听、保存失败仍生效、保存后重启、`--listen` 临时覆盖，以及各类设置文件。无界面 Chrome 点击修改端口并核对连接期间锁定。编辑器真实面板测试传临时 `--config`。 | 已实现，待独立验收 |
| AC12 | 同步 [协议](../../sim_protocol.md#外部程序与面板)、[Python 仿真与记录](../../python_sim.md#面板中间件)、[开发文档](../../development.md#面板中间件开发与验证) 和 [README](../../../README.md)。测试增补在已有套件内，由默认流程收集。 | `./tools/verify.sh --native` 和 `git diff --check` 通过。 | 已验证，待独立验收 |

## P1–P6 核对

| 决定 | 落地结果 |
| --- | --- |
| P1 | 实时、外部模式、已有仿真与外部程序连接时，可以选择当前接入的完整内核行转发。消息类型不限，离线视图和其他接入的行会收到 409。服务端可查时间线与投影保留的原始行，网页在时间线之外另提供当前待回复 request 的入口。 |
| P2 | 内核请求在等待、回复在途、动作被拒绝、新请求、reset 与断开时重新计算。过期请求必须明确确认，服务端按执行当时的状态判断。提示说明外部回复会作用于内核当前待回复请求，actions 不带编号。 |
| P3 | 文本与字段检查复用 v5 协议的纯函数。对可能推进的 actions、start 和 reset 结合已发输入、收到的请求与错误作保守判断。仅在回错可证实时写入标注，转发仍采用原有的逐批写入。 |
| P4 | 设置文件缺失或缺键时使用 5578。非法顶层或端口回退，未知键报告并保留，合法端口可继续使用。无法读取或解析的文件保留原文，保存失败提示先修复或删除。命令行测试均传临时设置路径，进程内 Gateway 缺省不访问设置文件。 |
| P5 | 新端口绑定成功后替换监听，再保存设置。绑定失败保留原端口和文件。保存失败的新端口本次仍可接入，状态注明「未保存」。同端口申请无操作。 |
| P6 | 记录版本保持 2。回放接受阶段 1 行和新增的手动转发、预检及端口事件，并校验新增字段的类型和组合。已有其他版本与未知类型拒绝测试继续通过。 |

## 验证与偏差

- `./tools/verify.sh --native` 退出 0，0 个失败套件。资源导入通过。Godot headless 63 个套件、9,303 项检查，native 39 个套件、2,090 项检查。pysim 650 项通过，耗时 270.19 秒。日志在 `.godot/gateway-hub-phase-2/verify-native-final.log` 和 `.godot/verification/`。
- 内部链路对拍共 120 个随机与 35 个定点会话，13,970 条服务端消息逐字节一致。经面板对拍的 Godot 和 pysim 各有 20 个随机与 35 个定点会话，各 4,162 条服务端消息逐字节一致。两个汇总均为 matched、complete，分别在 `.godot/pysim-parity/summary.json` 和 `.godot/pysim-gateway-parity/summary.json`。
- `git diff --check` 通过，245 处本地 Markdown 链接和锚点有效。测试结束后检查进程列表，面板、pysim 接入、Godot 运行器和浏览器探针均已退出。
- 定点对拍的两个真实宿主测试通过。无界面 Chrome 使用独立临时配置和空闲端口，点击验证端口保存、连接时禁用、外部接手当前 request、取消与确认过期转发，并看到实际回错对应的「预计被拒」。窗口外请求入口移到时间线筛选区后，用缩小的记录窗口在 Chrome 中点选并完成转发，页面与窗口相关 pytest 的 2 项检查也通过。日志在 `.godot/gateway-hub-phase-2/browser-check.log`、`.godot/gateway-hub-phase-2/browser-pinned.log` 和 `.godot/gateway-hub-phase-2/page-window.log`。
- 回合结束的保守处理。编辑器在 `end` 或自然结束后关闭链路，命令行宿主继续处理。仅凭 `ended` 无法区分，直到收到结束后的 `episode_ended` 或后续回合的 request 才能证明链路仍处理消息。首次遇到这种不确定性时省略预检标注。编辑器暂停时可能以 `not_waiting` 拒绝动作，标注代码描述已知请求里的字段、角色或动作问题。
- Python 仿真同步。为复用完全一致的 UTF-8 / BOM / NUL 解码、类型和字段校验，从 `protocol.py` 提取纯函数，Session 使用同一实现。协议版本、消息、Session 回合逻辑、仿真内核、观测、导出、schema 与 pysim.rl 均沿用原契约。编辑器侧新增测试可指定的设置路径，常规启动参数仍为 `--sim-port`。
- 验证范围采用 `--native`。本阶段涉及面板网页与编辑器启动测试，窗口模式验证和 torch 专项不在本次验证范围。

## 交接

请 Claude Code 用本汇报的引入提交与基线 `f8eff84` 核对 AC9–AC12，重点实测网页转发确认和端口修改，并复核预检在合批、分片、reset 在途与链路结束时的保守判定。代码、测试、正式文档、代理索引与本汇报同一提交。两份计划沿用交接版本，提交保留在本地。
