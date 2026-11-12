# transport-perf：阶段 1 传输链路提速执行汇报

- 任务 ID：transport-perf
- 日期：2026-11-12（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 已执行，待 Claude Code 验收 AC1–AC4
- 依据：用户本轮阶段 1 执行授权；[已确认计划](001-transport-perf-plan.md)，交接提交 `720c87eb828cf4825d84f4563a745f26357d50e3`，D1–D9 已确认。
- Git 基线：`2c6f88ecbed93067ea776a738342f03c1de7aefe`。计划的基线为 `c55654012deb68964bdd237b1677796d18796e18`；其后有计划提交与用户的文档排版提交 `2c6f88e`。开始时工作区干净，计划提到的两处用户排版改动已提交，因此无需再次请求处理；本次保留了它们。
- 审查目标：基线到引入本报告的同一提交；代码、测试、正式文档、报告和索引同提交，不预填自身 SHA。
- 下一接手者：Claude Code；只验收阶段 1，未开始阶段 2 或阶段 3。

## 完成与证据

| AC | 实现与实际结果 | 验证证据 | 状态 |
| --- | --- | --- | --- |
| AC1 | 编码主体改用标准库 json C 路径；输出边界保留 int64、有限数值、代理项与类型拒绝。仅含浮点时跳过字符串，按原 Grisu2 重写数字记号；负零、指数、控制字符、Unicode、空容器与顺序不变。 | 完整 `./tools/verify.sh` 通过；内部链路和经面板真实 Godot/pysim 对拍、floats.json 全部位模式、controls.json 与新增定点测试通过。 | 已完成，待验收 |
| AC2 | 仅 tools/run_sim.gd 在 headless 关闭默认帧休眠；最近收发后 10 ms 使用 20 µs 等待，之后退至 2 ms。ready、退出码、接收/推进、close/EOF 不变。钥匙场景直连 2,921.4/s、经面板 1,973.9/s；fps 也超过阈值。 | 新基准重复 3 次取中位数；连接并等待动作 10.16 s 的 ps 累积 CPU 差为 0.25 s，平均单核 2.46% ≤5%；现有 runner/link 套件通过。 | 已完成，待验收 |
| AC3 | 面板投影只保存紧凑 JSON；选中详情才格式化，浏览器不重解析数字或排序键。搜索流式检查原缩进形式，含空白、跨 token 的旧子串仍匹配；无新增常驻缩进副本。记录、回放、预检、转发和内存上限保持原逻辑。 | 钥匙场景 pysim 直连 6,482.7/s、经面板 3,635.0/s、4 套 10,452.5/s；fps 也达标。gateway / updates / replay / HTTP 资源与 Node 格式化/搜索测试通过。 | 实现与自动验证完成；网页真实点击由 Claude Code 独立验收 |
| AC4 | 新增不依赖 torch 的 benchmark_transport.py，覆盖两个场景全部 12 条路径，固定 seed、预热、3 次重复、中位数、每次消息摘要与空闲 CPU；同步性能、运行器等待和中英常见问题。 | `.godot/transport-perf-phase-1/before.json`、`after.json`、`benchmark-check.json`；实验产物均未入库；本仓 `git diff --check` 通过。 | 已完成，待验收 |

## D 项与范围核对

- **D1、D2：** 继续 JSON Lines，协议仍 v5、导出仍 v8；字段、字段顺序、控制字符、Unicode 与浮点文本不变。没有压缩观测或引入二进制格式。
- **D3：** 只改命令行运行器的等待，不改 SimulationLink、内核、编辑器宿主或每秒 4 tick 的观看节奏。未引入重连、重发或超时。
- **D4：** `json_text.dumps` 保持公开接口，connect / 面板 v5 消息的原调用都直接受益；未修改解析器。类型/范围在编码边界检查，字符串统一以 UTF-8 编码检查代理项。Python 的 float repr 可还原原双精度值，再由原 float_text 产生 Godot 数字；数字样式的字符串不改写。
- **D5：** 新纯展示模块 `gateway/static/json_view.js` 在详情选中时展开文本。保留 Python 原数字拼写、int64 和数值形状，避免 JSON.parse / JSON.stringify 损失精度、改写 1.0 或重排数字键。搜索按旧的缩进序列流式匹配，只缓存每行当前查询的布尔结果；投影仍按原方式生成摘要和状态，原始 raw_b64 不改。离线与实时共用此路径。
- **D6：** 不新增直连产品模式。仅基准夹具监听空闲端口、发送 link accepted，扮演面板拆分开销；正常外部程序仍经面板。
- **D7–D9：** 属后续阶段，本次未新增 JSON Schema、兼容策略或 jsonschema 依赖，未修改 sim-rl，未复跑训练。
- 没有改协议、导出格式、内核计算、仿真语义、pysim.rl、两份接口规范或已交接计划；新增 Python 测试由现有 verify.sh 的 pysim/tests 自动收集，无需新增 Godot 套件或改收集名单。

## 基准结果

同一 Apple M5（10 核）、macOS 26.5 arm64、Python 3.12.13、Godot 4.7.2；标准库 JSON 客户端，seed=0、world_state=true。每套先预热 120 次，再计时 1,200 次动作决策，重复 3 次取中位数。生成器生成的真实项目导出与提交示例逐字节核对。初始化、导入、项目生成和预热不计时；计时包含合法随机动作选择、TCP / JSON 往返以及 end / reset。多套由一个外部程序进程的多个线程并发驱动，按全部线程完成的总墙钟计算合计吞吐。

| 路径 | 优化前 决策/s | 优化后 决策/s |
| --- | ---: | ---: |
| key-door / pysim / direct ×1 | 3,326.5 | 6,482.7 |
| key-door / pysim / panel ×1 | 1,939.4 | 3,635.0 |
| key-door / godot / direct ×1 | 140.2 | 2,921.4 |
| key-door / godot / panel ×1 | 140.0 | 1,973.9 |
| key-door / pysim / panel ×4 | 6,356.7 | 10,452.5 |
| key-door / pysim / panel ×8 | 8,599.3 | 13,674.0 |
| fps / pysim / direct ×1 | 4,016.3 | 6,473.9 |
| fps / pysim / panel ×1 | 2,172.3 | 3,547.3 |
| fps / godot / direct ×1 | 125.0 | 3,140.8 |
| fps / godot / panel ×1 | 124.9 | 2,000.1 |
| fps / pysim / panel ×4 | 6,924.4 | 10,124.6 |
| fps / pysim / panel ×8 | 9,368.5 | 13,337.1 |

两种场景都满足 AC2 的 Godot 直连≥2,500、经面板≥1,800，以及 AC3 的 pysim 直连≥6,000、单套面板≥3,500、4 套合计≥10,000。8 套只报告数据，不追加门槛。并行不是把各线程自身吞吐相加，启动和预热均在统一开始计时前完成。

全部路径、全部重复和优化前后的服务端消息 SHA-256 分别固定为：

- key-door：`b2b82e545ba32dd5efab7158d35aea421ccdaaa2044ebd4d9c40abb8c872b411`
- fps：`3096abf45ba054cc7700cdfce6678e464caa4599375f37526806373701dffb45`

摘要含 hello、预热与计时期间的全部服务端行，不含带临时端口的 stdout ready。直接和经面板两条路径都真实启动仿真进程，面板路径也真实启动 gateway。基准不导入 torch，另用 runpy 探针核对 sys.modules 中没有 torch。

Godot 空闲测量：连接、start 得到 request 后不再提交动作，先静置 1 秒排除启动 CPU，再用 ps 采样 10 秒。优化前平均单核 1.67%，优化后 2.46%；输出保留每秒 ps 生命周期 %CPU 样本，判断采用累积 CPU 时间差/实际墙钟，避免启动峰值混入。所有测量独立于 verify.sh 和训练运行，常驻应用为低负荷，未运行其他执行者压测；`machine-idle-after.txt` 记录后台快照（83.7% CPU idle）。

完整数据在 `.godot/transport-perf-phase-1/`：`before.json`、`after.json`、`benchmark-before.log`、`benchmark-after.log`、`benchmark-check.json`。临时进程日志与项目由工具放在该目录下创建并在完成后清理；性能数据未进入 Git。

复跑最终工具（在 sim-front 根目录、机器空闲时）：

```sh
/opt/homebrew/bin/uv run --project pysim --locked python pysim/examples/benchmark_transport.py --steps 1200 --warmup 120 --repeats 3 --seed 0 --idle-seconds 10 --output .godot/transport-perf-phase-1/review.json
```

默认配置为 3,000 次计时 / 200 次预热。最终工具 stdout 输出一个完整 JSON，stderr 输出逐路径进度，--output 同时保存 JSON；本次计时版在数据记录后才调整进度输出流，未改计时、动作、路径或收发实现。基准不要求修改 sim-rl，后续训练提速由阶段 3 验证。

## 验证、失败处理与环境

| 检查 | 实际结果 | 日志 |
| --- | --- | --- |
| 优化前 `./tools/verify.sh` | 0 failed suites；654 Python tests；303.90 s | `verify-before.log`、`verify-before.json` |
| 定点开发回归 | json_text、transport_perf、gateway、gateway_updates 共 141 passed | `targeted.log` |
| 首次优化后全量 | 1 failed / 674 passed，原因是新增 HTTP 测试夹具把 JavaScript 响应按 JSON 解码；改用 urlopen 并核对 MIME 与脚本文本，单项回归通过 | `verify-after-first.log`、`pytest-first-failure.log`、`static-resource-test.log` |
| 最终 `./tools/verify.sh` | 0 failed suites；675 Python tests；199.75 s | `verify-after.log`、`verify-after.json` |
| `git diff --check` | 通过 | 提交前检查 |

日志均在 `.godot/transport-perf-phase-1/`；Godot 原始套件日志在 `.godot/verification/`。verify 用时只作参考，不是性能门槛。最终真实内部链路、经面板对拍和浮点/控制字符检查没有跳过，新增 Node 单元检查实际运行、没有跳过。

新增定点覆盖真实 hello 中难舍入浮点和非 ASCII / 垂直制表符，所有控制字符沿用既有全范围用例，补 int64 两端、嵌套越界、空容器、代理项键/值、原本拒绝的数值子类与浮点样式字符串。网页模块直接与旧 Python indent=2 的文本对照，覆盖大整数、1.0 / -0.0、数字键顺序、嵌套/空容器、转义/Unicode、无法解析原文，以及所有子串边界和缓存查询；不依靠浏览器重新解析内层数字。

遵守本阶段环境约束：没有打开真实浏览器，没有占用默认 5577/5578/8765；基准与验证使用独立空闲端口和临时 --config，保留子进程 HOME 等环境。本轮没有写真实 user://settings.cfg 或 ~/.config/sim-front；最终元数据/进程核对见 `hygiene.json`。网页真实点击按 AC3 交给 Claude Code 独立验收，执行者用服务端回归、HTTP 资源检查和纯网页模块测试提供证据。

未跑可选 torch_tests：本阶段不改通道、特征、掩码或 pysim.rl，计划明确不要求。未做阶段 2 的规范/兼容文字或阶段 3 的客户端/训练。未发现需 PM 决策的范围或语义缺口。未推送。

## 交接

本报告与全部阶段 1 代码、测试、正式文档和索引同提交，审查者以报告引入提交解析 head，范围从 `2c6f88e` 到该提交。请 Claude Code 独立复核 AC1–AC4，复跑空闲机器基准、10 秒 CPU 与完整 verify，并按 AC3 在网页检查详情、搜索、离线回放和保存记录。当前是执行完成、待验收，在此停止，不进入阶段 2。
