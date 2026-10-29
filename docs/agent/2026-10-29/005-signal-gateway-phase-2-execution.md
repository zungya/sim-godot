# signal-gateway：阶段 2 中间件与监控面板执行汇报

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 实现与验证完成，待 Claude Code 独立验收
- 依据：用户授权「开始 signal-gateway 阶段 2，按 docs/agent/2026-10-29/001-signal-gateway-plan.md（计划提交 ca2ccab）执行」；[计划](001-signal-gateway-plan.md)交接提交 `ca2ccabe789fcabeec63ecae8a70e36225f9887f`；[阶段 1 验收](003-signal-gateway-phase-1-review.md)（`2693718`）与[文档 R1 修复](004-signal-gateway-claude-fix.md)（`5e2e6e1`）。
- Git 基线：`5e2e6e1f50f8dd0bf71f0d0ae7056bf6df8f9a3f`。
- 审查目标：实现、测试、正式文档与本报告同提交；实际范围为上述基线至本报告引入提交，由该提交解析真实 head。
- 范围：阶段 2 AC2.1–AC2.7、P8–P13。保持节点 / 项目 / 导出 / 协议版本 9 / 9 / 8 / 5，不改变仿真语义、观测与 RL 输入。
- 下一接手者：Claude Code（独立验收阶段 2）。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | 新增标准库包 pysim.gateway：CLI、双来源 TCP、独立 HTTP 面板。默认监听外部 5578 / 面板 8765，来源 Godot 5577，固定 127.0.0.1；ready JSON 含 port、panel、source。错误参数、端口冲突、初始文件 / 受控角色错误非零退出 | test_gateway 的 CLI 参数 / 默认来源 / Python 来源 / 两端口冲突 / 就绪 / 退出测试；包资源检查 | 已完成，待验收 |
| AC2.2 | 空闲时由面板切换下一连接来源；服务端同步拒绝活动连接下切换。Python 每次连接重新 load_scene / Session，文件损坏或无 formatInput 时直接关闭，并记录 code / file / path / message；修复文件后可重连 | 本地文件丢失、JSON 损坏、NO_CONTROLLED、修改后重新读取与恢复；真实浏览器锁定 / 切换 / SCENE_IO 提示及修正 | 已完成，待验收 |
| AC2.3 | Godot 每个外部连接建立独立上游，立即转发原始字节，两端断开相互关闭。上游不可用关闭连接，只有监控事件，没有伪造协议消息。未修改 Godot | 任意字节 / CRLF / 无效 UTF-8 / 尾部残行精确转发；两端断开；Godot 来源 20 随机 + 全部 35 定点与独立直连 Godot 比较 | 已完成，待验收 |
| AC2.4 | Python 连接即 hello，第二连接复用现有 error 编码发 busy；LF 缓存分片，同次读取先 receive_line 全部完整行，再 advance；close 排空后断开，服务常驻，新连接新会话 | Python 来源另 20 随机 + 全部 35 定点；两来源均覆盖 busy、CRLF、分片（含拆开 emoji）、同批 actions / observe、无效 UTF-8 / JSON、end / reset / close；定点复用现有规则与行为观测断言 | 已完成，待验收 |
| AC2.5 | Journal 独立线程分行、投影与逐条写 JSONL，转发只提交非阻塞队列。精确字节用 raw_b64 保存，保留行尾、方向、UTC 时间、连接 / 来源和残行；持续追加不覆盖。裁剪后仍保留当前展示所需的真实源记录；下载后用同一投影回放 | 原始字节重组、追加、裁剪后观测 / 动作 / 事件一致、快照所有权、发布游标原子性、无效文件拒绝；慢解析与不读取的 SSE 客户端不阻塞 2 MB 转发；浏览器打开 / 下载字节一致 / 返回实时 | 已完成，待验收 |
| AC2.6 | 页面四个视图：时间线与完整 JSON、角色观测 / 回复动作、世界事件、按声明字段分表的信号。Python 做解析、摘要与 id 名称映射；页面只渲染。顶部显示来源、连接、场景、协议、回合和 tick；筛选、搜索、自动滚动开关、错误高亮、离线浏览均接入 | Projection / HTTP / 任意 JSON 不致停录测试；浏览器人工操作验证、截图与记录在 .godot/signal-gateway-phase-2/ | 已完成，待验收 |
| AC2.7 | 更新 python_sim、sim_protocol、README、development，并同步 architecture / roadmap、pysim README 和导航；新 pytest 自动纳入默认 pysim 套件，不新增 Godot 套件 | 完整 ./tools/verify.sh 退出 0：61 个 Godot headless 套件 / 9,150 项检查，Python 625 项；245 处本地链接有效，git diff --check 通过 | 已完成，待验收 |

## 实现与边界

- server 只负责宿主 / 转发 / 本地 HTTP。Godot 不做解析或改写；Python 不另写协议判定，使用既有 Session。转发不依赖网页是否打开或消费速度。
- recording.Projection 是实时与回放的唯一展示投影。名称和信号列取 hello 的场景，事件 name 不替代通道身份；JSON 结构不适合展示时仍保留完整原文，后端自己决定是否接受。
- 原始记录格式 sim-gateway-record / 1，字段、错误与 64 MiB 导入限制见[记录文件](../../python_sim.md#记录文件)。记录中没有派生视图；保存当前记录包含必要的真实源消息，因此跨裁剪后的回放不会丢失当前角色观测、动作时间或事件。内存窗口与各视图上限已公开。
- TCP 接收与记录工作分线程；IO 未完成时不提前发布游标，避免 SSE 跳过记录。网页用 textContent 渲染记录，不插入记录中的 HTML；文件解析在 HTTP IO / 文本边界，非法输入拒绝并保留视图。
- HTTP 只有展示 / 记录 / 来源配置接口，没有仿真控制接口。来源变化只在无连接时接受；Godot 端口指向自己的外部监听时拒绝，防止转发环。
- 测试复用既有独立定点断言，将 phase_two_choices、check_phase_two_fixed、assert_trace 改为公共测试辅助函数；未修改其语义。网关对拍统计单独写入 .godot/pysim-gateway-parity/，不冒充原 155 个内核会话统计。
- 阶段 1 验收中的三项非阻塞说明属于既有 Godot Inspector / 测试文案打磨，不在本阶段中间件范围，未扩展处理；R1 已由前序 Claude 文档提交关闭。

## 验证与偏差

- `uv run --project pysim --locked pytest pysim/tests/test_gateway.py -x`：32 项通过（7.28 秒），日志 `.godot/signal-gateway-phase-2/gateway-local.log`。覆盖真实 socket / HTTP 与记录文件，不使用第二套协议实现。
- `uv run --project pysim --locked pytest pysim/tests/test_gateway_parity.py -x`：110 项通过（160.85 秒），两种来源各 20 个随机 + 全部 35 个定点，每会话 2 回合；日志 `gateway-parity-local.log`。开发时新轨迹遗漏 locked_hidden 定点中途 observe，70 项通过后断言失败；补齐原定点观察请求后整轮通过，字节判定未放宽。
- 本地测试最初把文件解析错误码误写为协议 malformed_json，对照既有文件读取契约改为 JSON_SYNTAX；根路径在面板明确显示 $，没有改变后端错误判断。
- `uv build --project pysim` 成功；wheel / sdist 都含三个页面资源。隔离 Python 从 wheel 导入 gateway 并读取资源，与当前全部 7 个网关源文件逐字节核对一致；日志 `package.log`、`package-assets.json`。
- 真实浏览器人工验证：已检查连接锁定、错误与忙连接高亮、角色观测展开、回复动作、信号字段顺序和空字段、组合筛选与完整 JSON、空闲切换与文件错误恢复、离线打开 / 保存字节一致与返回实时。修正全局状态优先显示有效场景，保留观测 / 事件详情展开，返回实时清除旧详情。
- 完整 `./tools/verify.sh`：退出 0，资源导入与 61 个 Godot headless 套件 / 9,150 项检查通过；Python 625 项通过，320.93 秒。日志 `.godot/signal-gateway-phase-2/full.log`；逐套件检查数与汇总 `verification-summary.json`。
- 最终默认内核对拍仍为 120 随机 + 35 定点、310 回合、13,970 条服务端消息，matched / complete 均为 true；副本 `kernel-parity-summary.json`。
- 最终默认网关对拍：Godot 来源和 Python 来源各 20 随机 + 35 定点、各 110 回合 / 4,150 条主会话服务端消息，matched / complete 均为 true；两来源各自 10 项信号特性覆盖齐全，字段数 0 / 1 / 2 / 3。共 110 个主会话、220 回合、8,300 条消息，辅助 busy 连接另核对，不加入主会话计数；副本 `gateway-parity-summary.json`。
- 浏览器最后打磨了来源文件上传保留原始字节、返回实时清空旧详情与无匹配筛选提示；CLI 空白 scene / record 参数明确拒绝，发布关闭事件前清除活动连接计数，避免来源控件短暂保留旧状态。随后重新运行网关局部 32 项（7.32 秒）及空白参数检查通过，日志 `gateway-final-local.log`、`cli-empty.log`；真实浏览器确认新消息到达后自动滚动关闭仍保持 top=0，详情展开不丢失。人工操作清单 `browser-qa.json`、截图 `panel-final.png`；测试服务、连接与临时浏览器已关闭。
- 本次变更 Markdown 的 245 处本地链接 / 锚点有效（`links.json`），`git diff --check` 通过。计划与阶段 1 的执行 / 验收 / 修复记录保持冻结。
- 不涉及仿真 / RL 输入变化，按阶段 2 计划运行默认 verify，不额外重复 torch 或 Godot native / display 套件。没有新增依赖，无产品决策变更。

## 交接

请 Claude Code 以本报告引入提交为 head，独立验收 AC2.1–AC2.7，复跑默认两来源真实 TCP 对拍，并在浏览器检查来源锁定 / 切换、完整消息、按通道字段分表、错误高亮、保存 / 离线打开与返回实时。重点复核 TCP 接收批次、busy、close 排空、断线清理和裁剪后回放，不把本汇报的测试结果代替独立验收。
