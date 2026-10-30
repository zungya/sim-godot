# signal-gateway-polish：阶段 2 T9 执行汇报

- 任务 ID：signal-gateway-polish
- 日期：2026-10-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 实现与验证完成，待 Claude Code 独立验收
- 依据：用户授权执行[计划](../2026-10-29/009-signal-gateway-polish-plan.md)（交接提交 `0d1d0640c5a70c9639c4c20c895eafcd001b9b32`）的阶段 2；承接[阶段 1 验收单](002-signal-gateway-polish-phase-1-review.md)（`52dd60a`）。
- Git 基线：`52dd60afb291ec1861a7f747e2e560c34fde236b`。
- 审查目标：实现、测试、正式文档与本汇报同提交；真实范围为上述基线至本汇报引入提交，由该提交解析 head。
- 范围：T9、P9、AC2.1–AC2.4。节点 / 项目 / 导出 / 协议保持 9 / 9 / 8 / 5，记录格式保持 sim-gateway-record / 1；不改仿真内核、schema、观测与 RL 输入。
- 下一接手者：Claude Code（阶段 2 独立验收）。

## 完成与证据

| AC | 实现与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | 时间线仅渲染最近 2,000 条匹配行，计数为「显示 / 匹配 / 共」。筛选、搜索和类型索引覆盖全部文件；复用当前 DOM 行，点选直接更新详情，隐藏页签在切换时刷新 | 同一 51.4 MiB / 18,963 行记录：打开 3,806 → 3,350 ms，点选 481 → 106 ms，单字搜索 557 → 195 ms；9 项大记录检查通过，含旧记录搜索、组合筛选、最新匹配行和完整离线投影 | 已完成，待验收 |
| AC2.2 | Journal.changes 按游标取得新增记录和触及的会话；StreamUpdates 仅发送变化字段 / 角色及有界列表的 drop + append。订阅重建、删除和游标缺口均处理。事件流按 1 秒合批，协商 gzip，逐记录编码并按 64 KiB 缓冲输出。实时行只解析一次，供原 Projection 与 busy 记录复用 | 三次 3,000 步 Chrome / 无面板耗时比为 1.0914、1.0885、1.0820；事件流 181,435,555 → 11,657,868–11,692,881 字节，约原来的 6.4%；记录追平均低于 0.4 秒 | 已完成，待验收 |
| AC2.3 | /api/state 保持完整投影；页面按增量合并，补回摘要 / JSON / 连接 id 构成的搜索文本。/api/replay 只返回投影；离线保存使用浏览器 File，返回实时释放离线文件与索引 | 50 项真实浏览器检查通过；长会话裁剪后所有记录、会话和 status 与 /api/state 逐字段一致。离线数据与 /api/replay 一致；真实文件选择 / 下载保留额外空白与 CRLF；转发继续运行、来源锁定、名称、信号列序、高亮与三种窗口布局通过 | 已完成，待验收 |
| AC2.4 | 更新 python_sim、development；新增 test_gateway_updates 由默认 pytest 收集，不新增 Godot 套件 | 完整 native：98 个 Godot 套件 / 11,161 项检查、667 项 Python 测试通过；内核 / 网关对拍一致；打包、154 处文档链接与 git diff --check 通过 | 已完成，待验收 |

## 实现与契约

- `Projection._message`、展示字段与各列表上限不变。`apply` 可接收 Journal 已解析的同一条实时行，避免重复解码 / 解析；回放仍走原解析器。`snapshot` 可选会话集合，默认仍返回完整且归调用者所有的快照。原始记录写入、失败诊断、下载与保留源记录的规则不变。
- 新订阅 / 重连用 replace 重建会话；正常更新用 set、按角色更新和列表尾部补丁，裁剪会话用 removed。游标落后窗口时重建最近记录和全部会话。未变化的会话 / status 不重复传输，空闲只发送心跳。删除标记与记录窗口同样有界。
- gzip 仅在请求接受时使用，普通事件流仍支持；每帧 flush，浏览器原生解压。编码将孤立 surrogate 保留成 JSON 转义。停止期间保留本次请求的 Journal 引用，并在合批等待后检查停止事件，避免已关闭服务的引用被清空后仍读快照。
- 监控批次窗口最终为 **1 秒**，对应页面显示更新周期；TCP 仍按原方式逐块转发。计划未规定推送周期，本次将它作为减少快照 / 编码争用的实现参数，并同步正式文档。没有新增依赖、来源类型、远程访问或仿真控制入口。
- DOM 缓存仅持有当前显示行，以记录对象区分行，不按 seq / 时间戳合并离线重复记录；切换筛选时释放离开的行。搜索缓存为 WeakMap；打开新文件 / 返回实时清理离线索引引用。

## 性能测量

- 环境：同机 Chrome 156.0.8078.49、uv 管理的 Python 3.12.13；验证使用 Godot 4.7.2。
- 复用原验收目录 `.godot/signal-gateway-review/p2/` 的 `throughput_probe.py`、`perf_probe.mjs`、`panel_probe.mjs` 和原大记录；副本与本次日志在 `.godot/signal-gateway-polish-phase-2/`。
- 记录为 53,891,842 字节、18,963 行，SHA-256 `a3459c00526555f7496ac82dbcae39e148938872e9b340c7bfa00d08c1497581`。吞吐使用同一场景 p42、world_state=true、随机种子 3、3,000 次交互；每次均发布 6,008 行。
- 基线从 `52dd60a` 的独立包副本启动，已核对实际导入路径和全部 23 个包文件与该提交一致（`baseline-proof.json`）。保持场景、脚本与机器相同；SSE 计数器在基线 / 实现两边都请求 `Accept-Encoding: gzip`，计实际网络字节。基线服务不压缩，实现使用协商的压缩；Chrome 同样自动协商。离线测量仅更改预期渲染行数，测量动作与等待方式不变，追加的语义检查在计时结束后运行。

| 样本 | 无面板（秒） | Chrome（秒） | 比值 | SSE 网络字节 | Chrome 记录追平（秒） |
| --- | --- | --- | --- | --- | --- |
| 基线 | 4.02 | 4.77 | 1.1866 | 181,435,555 | 0.40 |
| 实现 1 | 3.72 | 4.06 | 1.0914 | 11,692,881 | 0.39 |
| 实现 2 | 3.73 | 4.06 | 1.0885 | 11,681,298 | 0.38 |
| 实现 3 | 3.78 | 4.09 | 1.0820 | 11,657,868 | 0.38 |

- 无面板也因避免重复解析而变快，没有人为增加基线开销。测量为同机样本，不宣称其他机器的绝对时延；原始堆读数保留在日志，未校准 GC，不作为计划未规定的额外内存门槛。
- 汇总 `performance-summary.json`；基线 `throughput-before-negotiated.json`、`perf-before.log`；实现 `throughput-second-1/2/3.json`、`perf-latest.log`。计时过程中没有运行全量验证或其他性能探针。

## 验证与偏差

- `uv run --project pysim --locked pytest pysim/tests/test_gateway.py pysim/tests/test_gateway_polish.py pysim/tests/test_gateway_updates.py -x`：70 项通过，20.60 秒（`local-authoritative.log`）。新增文件 8 项覆盖会话 / 角色增量、有界尾部、删除与 reset、快照所有权、普通 / gzip 事件流、Last-Event-ID 重连、孤立 surrogate、离线接口及合批期间关闭服务。
- 原 slow-monitor 注入函数新增可选 line 参数并转交原 apply，保持原 20 ms 延迟和转发断言。首次上传测试误加了非法空行，改成有效 JSON 行的额外空白与 CRLF，未放宽解析。
- 最初的投影增量不足以达吞吐目标；gzip 后流量达标，但复制 / 编码与重复渲染仍使部分样本超过 1.1。最终采用分块编码、DOM 复用、单次解析和 1 秒合批；保留中间日志，不以首轮未达标样本冒充最终结果。
- 旧浏览器脚本有四项在最新合批发布前比较观测 / 动作 / 事件，改为等待明确游标后检查。最终 50 项全部通过（`browser-authoritative.log`，`browser/panel-probe.json`），另有 9 项大记录检查（`perf-latest.log`、`browser/perf-checks.json`）。真实文件选择、下载与 HTML 文本安全、实时 / 离线切换均保留。临时服务与浏览器由探针清理。
- `uv build --project pysim --out-dir .godot/signal-gateway-polish-phase-2/dist` 成功；wheel / sdist 均含三份页面资源，wheel 中资源逐字节与源码一致（`build.log`、`package-summary.json`）。
- 按最新 AGENTS 的 UI 验证约定额外运行 `./tools/verify.sh --native`，覆盖计划要求的默认验证：退出码 0，0 个失败套件；61 个 headless 套件 / 9,156 项检查、37 个 native 套件 / 2,005 项检查，共 98 个 Godot 套件 / 11,161 项检查。667 项 Python 测试通过，332.50 秒。日志 `full-native.log`，逐套件汇总 `verification-summary.json`。
- 内核对拍：120 个随机 + 35 个定点会话，310 局、13,970 条服务端消息，matched / complete 均为 true（`kernel-parity.json`）。网关两种来源各 20 个随机 + 35 个定点会话、110 局、4,150 条服务端消息，matched / complete 均为 true（`gateway-parity.json`）；合计 110 个会话、220 局、8,300 条消息。
- 变更 Markdown 的 154 处本地链接 / 锚点检查通过（`check_links.py`、`links.json`）；`git diff --check` 通过。日志、测量、打包与人工截图统一保留在 `.godot/signal-gateway-polish-phase-2/`，不纳入 Git。
- 仿真、协议、schema 与 RL 输入未变，不另跑 torch / display。阶段 1 验收单的其他非阻塞建议没有扩展到 T9 实现，历史交接保持冻结。

## 交接

请 Claude Code 以本汇报引入提交为 head，独立验收 AC2.1–AC2.4：复跑同组测量、完整回归与浏览器流程，重点检查增量重建 / 删除 / 尾部裁剪与完整状态相等、全文件筛选及最新 2,000 行、原文件字节下载和关闭期间的事件流。实现与验证完成不等于独立验收通过。
