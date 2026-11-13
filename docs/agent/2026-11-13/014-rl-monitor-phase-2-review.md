# rl-monitor：阶段 2 验收

- 任务 ID：rl-monitor
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 2）。AC7–AC13 全部通过；rl-monitor 两个阶段全部验收，任务完成
- 依据：
  - [计划](009-rl-monitor-plan.md)（交接提交 cfdad31，用户确认 D1–D11）；
  - [阶段 1 验收单](011-rl-monitor-phase-1-review.md)（40a19bf）；
  - [阶段 2 执行汇报](013-rl-monitor-phase-2-execution.md)（Codex）。
- Git 基线：sim-rl fdb412a1a681c0add6f9c7c56746ddae2547e885；sim-front 97608b9a55d8e8a817f6156e3206ed70824c739a
- 审查目标：
  - sim-rl 323d326c72e1c23588399963adaac07a7df894db（本阶段唯一的代码提交，main 分支）；
  - sim-front c2a0e2f6c97e0644b6f6dbe8342abb202a715d46（执行汇报、索引与说明同步）。
- 下一接手者：用户。任务已完成；是否推送、何时整理非阻塞项由用户决定

## 审查范围

逐行阅读了 sim-rl fdb412a..323d326 的 26 个文件：

- **监控包源码：** 规范 FORMAT.md 与两份 Schema；protocol、writer、reader、server；页面 index.html、app.js 和 style.css；标准库示例。
- **工具包：** PPO 接入改动和依赖声明。
- **测试：** 全部新增和修改的测试。
- **文档与锁文件：** 各 README、AGENTS.md 和 uv.lock。

另外阅读了 sim-front 97608b9..c2a0e2f 的说明同步与执行汇报。

另做六项独立核对：

1. **锁定与测试：** 运行 `uv sync --locked`、`uv run --locked pytest`，两个仓库都运行 `git diff --check`。
2. **独立安装：** 确认导入监控包不会加载重型依赖；单独构建 wheel，装进只有它的新环境运行示例。
3. **开销计时：** BatchEnv ×16 在阶段 1 与阶段 2 之间交替计时，各 3 次。
4. **端到端暂停：** 用新命令完整训练两次（BatchEnv ×16、面板 ×1），每次通过真实监控服务的 HTTP 接口暂停三次。
5. **接口与页面：** 检查接口安全、十万条记录、「无响应」状态；在无头 Chrome 中实际点击页面。
6. **其他：** 监控服务在真实 `runs/` 目录上的空闲开销，以及 Ctrl-C 退出。

## 结论

**通过。** D7–D10 都已实现，两种后端的训练结果与原始训练逐项相同。

**几处实现细节，核对后确认合理：**

- **暂停检查点：** PPO 在每次决策前调用 `before_decision`，PPO 更新和贪心评估期间不检查控制文件，符合 D8「更新完成后再暂停」。
- **计时：** 训练时钟由写入器提供并扣除暂停；`max_seconds` 判断和 metrics.json 的 seconds 都用这个时钟，没有暂停时与原来相同。
- **控制序号：** 写入器只响应比已确认值更大的 seq。新训练以旧 `control.json` 的 seq 为起点，不继承其中的 pause。
- **新训练识别：** status.jsonl 先写到临时文件、再原子替换，形成新的 inode；读取方据此识别新训练并重新开始读。
- **文件访问：** 监控服务不读取 `control.json`；接口只用不透明的训练 ID，打开文件时逐级使用目录描述符，不跟随符号链接。

## 验收标准

| ID | 结论与证据 |
| --- | --- |
| AC7 | **通过：**<br>- FORMAT.md 定义了 rl-status v1 与 rl-control v1 的字段、空值、编码、流顺序、兼容策略和指标声明约束，并附示例；<br>- 默认测试校验了文档示例、写入器的全部记录和反例；<br>- 我用 Schema 逐条校验两次完整训练写出的 80 条记录，全部通过；<br>- wheel 中包含 FORMAT.md 和两份 Schema |
| AC8 | **通过：**<br>- 两次完整训练各 40 条记录：第一条是唯一的 run 记录，之后有 25 条 progress、5 条 evaluation、状态变化与心跳；<br>- progress 的各项与 metrics.json 曲线逐条相等（次数、步数、回合、用时、吞吐、成功率、平均回报、loss）；<br>- evaluation 与贪心评估一一对应；<br>- 还没有回合时成功率和平均回报为 null，failed / interrupted 都有测试覆盖；<br>- metrics.json、curve.csv 除计时外与原始训练相同 |
| AC9 | **通过**，独立实测见下文：<br>- 两种后端共 6 次暂停，都在 1 秒内确认；<br>- 暂停期间没有新的 progress；<br>- 暂停时间被扣除；<br>- 结果与不暂停逐项相同；<br>- 遗留的 `control.json`（pause=true）没有生效 |
| AC10 | **通过**，独立实测见下文：只监听本机；Host / Origin 校验；越界请求被拒绝；十万条记录有界且增量；「无响应」；页面上的曲线、卡片和暂停 / 继续实际可用；只请求本机地址，没有脚本报错 |
| AC11 | **通过：**<br>- 用隔离模式（`-I`）导入 rl_monitor 的全部模块，不会加载 torch、pysim、sim_rl 或 jsonschema；<br>- 单独构建的 wheel 装进新环境后，那里找不到 torch / pysim / sim_rl，示例照常运行并写出合规记录；<br>- 依赖方向测试增加了监控包的检查和反例 |
| AC12 | **通过：** 交替计时的中位数，阶段 1 为 44.99 秒、阶段 2 为 44.43 秒，相差 −1.24%（门槛 ±3%），看不出开销；6 次训练都与 `runs/batch` 逐项相同 |
| AC13 | **通过：**<br>- 监控包 README 写明安装、命令、写入工具、增量 / 抽样和安全约束；<br>- 根 README、工具包 README、场景 README 和 AGENTS.md 同步；<br>- sim-front 的 README、docs/README.md、roadmap.md 同步；<br>- `uv sync --locked` 通过，`uv run --locked pytest` 107 passed（14.24 秒），两个仓库的 `git diff --check` 都通过 |

## 独立实测

**开销计时（AC12）：**

- **方法：**
  - 机器 93.5% 空闲，按「阶段 1、当前」的顺序交替各跑 3 次 BatchEnv ×16，seed=0，4 线程；
  - 阶段 1 的源码取自 Codex 留下的工作树（停在 fdb412a，未改动），用 PYTHONPATH 选中；
  - 阶段 1 的三次都没有写出 status.jsonl，说明确实用的是旧代码。

| 版本 | 训练用时（秒） | 中位数 |
| --- | --- | ---: |
| 阶段 1（fdb412a） | 44.99、45.04、44.26 | 44.99 |
| 阶段 2（323d326） | 44.87、44.43、44.34 | 44.43 |

- **结果：** 6 次的 metrics.json（除计时）、curve.csv（除计时列）和检查点权重都与 `runs/batch` 相同。

**端到端暂停（AC8 / AC9）：**

- **准备：**
  - 用空闲端口启动监控服务；
  - 先在输出目录放一个 seq=5、pause=true 的 `control.json`，再启动训练；
  - 第 3、9、15 次 progress 之后，通过 `POST /api/control` 各暂停一次，分别暂停 3、3、6.5 秒，然后继续。
- **遗留控制：** 两次训练的第一条状态记录都是 running、control_seq=5，没有因为遗留的暂停而停下。

| 后端 | 三次暂停的确认用时（秒） | 三次继续的确认用时（秒） | 暂停期间新增 progress | 6.5 秒暂停中的心跳 | 训练用时（共暂停 12.5 秒） | 与原始训练比较 |
| --- | --- | --- | --- | --- | --- | --- |
| BatchEnv ×16 | 0.194、0.201、0.197 | 0.005、0.225、0.150 | 0 | 1 条 | 44.36 秒（墙钟 58.15） | 与 `runs/batch` 相同 |
| 面板 ×1 | 0.007、0.162、0.190 | 0.219、0.167、0.154 | 0 | 1 条 | 58.81 秒（墙钟 73.37） | 与 `runs/panel-1-long` 相同 |

- **相同的含义：** metrics.json 除计时外、curve.csv 除计时列外逐项相同，检查点权重也相同。
- **监控视角：** 暂停期间，监控接口返回的状态为 paused。
- **计时：** 训练用时与不暂停时一致，说明 12.5 秒的暂停没有计入。

**接口安全与页面（AC10）：**

- **接口：**
  - **只接受本机地址：** Host 为外部域名、或为 `localhost:<端口>` 时返回 403；Origin 不同的控制请求返回 403。
  - **非法请求：**
    - 错误的 Content-Type 返回 400；
    - 未知查询参数返回 400；
    - 静态路径和训练 ID 中的路径穿越都返回 404。
  - **控制限制：**
    - 未声明 pause 的训练不能控制，返回 400「does not support pause」；
    - 已结束的训练不能控制，返回 400「has ended」；
    - 以上请求都没有写出任何 `control.json`。
- **十万条记录：**
  - 由同一个写入器生成，用时 0.58 秒；
  - 首次详情请求 9 毫秒，231 KB，返回 866 个抽样点；
  - 带游标的增量请求只有 872 字节，0 个新点。
- **无响应：** 最后一条记录在 2 分钟前的运行中训练，列表显示「无响应」。
- **无头 Chrome：**
  - **环境：** 独立 profile、空闲调试端口，被监控的是正在运行的标准库示例。
  - **列表：** 60 毫秒出现，显示 4 条训练及其状态和计数。
  - **详情：** 点开后 0.73 秒出现 4 张曲线（窗口 / 评估成功率、平均回报、吞吐，以及声明的「Squared error · 越低越好」）和计数卡片，0.8 秒内能看到计数更新。
  - **暂停 / 继续：** 点「暂停」0.74 秒后显示「已暂停」，2.5 秒内计数不再变化；点「继续」1.27 秒后恢复「运行中」。示例的 status.jsonl 中依次出现 running → paused → running 的确认。
  - **请求与报错：** 页面只请求该监控的本机地址，没有控制台错误或脚本异常。
- **空闲开销：** 以真实的 sim-rl `runs/` 为根目录（6 层内 1,775 个条目），监控服务空闲时约占单核 4.6%，列表接口 1 毫秒内返回。
- **退出：** 收到 SIGINT 后退出码 0，没有 traceback。

## 非阻塞后续项

接续阶段 1 的 N1–N2。

| ID | 位置与说明 | 建议 |
| --- | --- | --- |
| N3 | **抽样重复最后一个点：** `reader.py` 中点数超过 1024 时执行 `points[::2] + [points[-1]]`。此时长度总是 1025（奇数），`[::2]` 已经包含最后一个点，所以每次抽样都会多出一个重复点。不影响显示和增量游标 | 改为 `points[:-1:2] + [points[-1]]` |
| N4 | **只认 `127.0.0.1`：** Host 校验只接受 `127.0.0.1:<端口>`。习惯用 `http://localhost:<端口>/` 打开时会得到 403「Loopback host required」。按 ready 行给出的网址打开没有问题 | 同时接受 `localhost:<端口>`（仍能防 DNS 重绑定），或在 README 注明只能用 127.0.0.1 |
| N5 | **控制文件写坏会中止训练：** 训练运行中，如果 `control.json` 被改成非法 JSON、不合规的内容或符号链接，`before_decision` 会抛出异常，训练以 failed 结束。监控服务总是原子写入合法文件，所以只在手工编辑时出现 | 运行中遇到非法控制文件时记录原因并忽略，或在 FORMAT.md 注明手工改坏控制文件会中止训练 |
| N6 | **残留工作树：** Codex 为计时对照建立的阶段 1 工作树仍登记在 sim-rl 中（`runs/rl-monitor-phase-2/baseline`，停在 fdb412a，未改动）。本次审查也复用了它 | 不再需要时运行 `git -C sim-rl worktree remove runs/rl-monitor-phase-2/baseline` |

## 验收证据与交接

审查脚本在 sim-front 的 `.godot/review-rl-monitor/phase2/`，产物在 sim-rl 的 `runs/review-rl-monitor-phase-2/`，都不入库：

| 核对 | 脚本 | 产物 / 日志 |
| --- | --- | --- |
| 开销计时 | `ac12_timing.py` | `time-*`、`timing.json`；`ac12.log` |
| 端到端暂停 | `pause_e2e.py` | `live/pause-batch`、`live/pause-panel-1`、`pause-e2e.json`；`pause-e2e.log` |
| 接口与页面 | `web_check.py`、`monitor_page.mjs` | `web/`、`web-check.json`；`web-check.log` |
| 独立安装 | 会话内命令（构建产物在 Claude 的临时目录） | 结论见上 |

- **测试环境：** 测试、监控、训练和浏览器都使用空闲端口和临时目录；Chrome 用无头模式和独立 profile，没有打开真实浏览器；子进程保留 HOME 等环境；没有写入真实设置。
- **卫生检查：**
  - 真实 settings.cfg 仍为 38 字节，修改时间未变；`~/.config/sim-front/` 与 sim-front 根 `Godot/` 都不存在；
  - 没有残留的审查进程，用户的 Godot 编辑器一直在运行。
- **工作区中不属于本次审查的改动：** 以下内容审查没有改动，也没有纳入提交：
  - sim-front 中用户未提交的两处表格对齐改动（`docs/instruction/formatinput-interface.zh.md`、`usage.zh.md`）；
  - sim-rl 中由 Finder 生成的两个 `.DS_Store`。

**交接：** 阶段 2 验收通过，rl-monitor 两个阶段全部完成。两个仓库都没有推送。
