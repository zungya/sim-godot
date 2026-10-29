# signal-gateway：阶段 2 复审与验收

- 任务 ID：signal-gateway
- 日期：2026-10-29（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2）。R1–R2 已修复关闭；signal-gateway 阶段 1–2 全部验收通过，任务完成
- 依据：
  - [返工计划](006-signal-gateway-phase-2-rework-plan.md)：交接提交 2b64aad，用户确认本次只修 R1–R2；
  - [Codex 返工汇报](007-signal-gateway-phase-2-rework.md)；
  - [计划](001-signal-gateway-plan.md)（ca2ccab）的 AC2.1–AC2.7。
- Git 基线：2b64aade6cead70d1b1082272554a28e78f6b397
- 审查目标：1309233f9146e874544448c559b5674311f815d9（R1–R2 返工提交）
- 下一接手者：用户（任务完成；非阻塞说明按用户决定以后另行安排）

## 审查范围

2b64aad..1309233 的 6 个文件：

- **`server.py` 的 `_relay`：**
  - 两个方向的转发遇到连接错误时返回结果，不再抛出；
  - 客户端 EOF 时向 Godot 转发 EOF，等 Godot→客户端方向结束后再清理；
  - Godot 先结束时，照旧清理两端。
- **test_gateway：** 32 项增至 43 项。
  - 新增：假后端读到 EOF 后才回复；完全关闭的 FIN 与 RST 两种情形；Projection 的行高亮 4 项、正常断开 3 项、意外断开 1 项。
  - 修改：信号字段改为 z、a、中文；scene_error 与 backend_unavailable 补上 level 断言。
- **test_gateway_parity：** 真实 run_sim.gd 上，close / end / observe 三种半关闭各 1 项，close 后完全关闭 1 项。
- **其他：** python_sim.md 的转发说明、返工汇报与索引。

复审只看 R1–R2 及受影响范围，即 Godot 来源的转发、对拍与记录。逐行读差异，并复跑以下四项：

- 生命周期探针；
- 三路随机分片对拍；
- 变异，含针对修法的新变异；
- 默认 verify。

## 结论

通过。R1、R2 已修复，AC2.3 与 AC2.6 现在满足。AC2.1、AC2.2、AC2.4、AC2.5、AC2.7 上一轮已满足，未受影响。阶段 2 验收通过，signal-gateway 阶段 1–2 全部完成。

| ID | 复核结果 | 状态 |
| --- | --- | --- |
| R1 | **代码：** 客户端 EOF 时转发 EOF，并等待 Godot 关闭；Godot 先关闭、或任一端出现连接错误时清理两端；ConnectionError 不再记为 CONNECTION_IO。**生命周期探针：** 发 close / observe / end 后半关闭，直连、Python 来源、Godot 来源收到的字节完全相同（先收到 ended / observation，然后 EOF），运行器都以 0 退出；中间件 `--record` 重组的服务端字节等于客户端实际收到的。完全断开与 RST 后，运行器以 0 退出并回到可切换状态，Godot 来源没有 io_error。Godot 中途被杀后 2 ms 内关闭外部连接；Godot 不可达时 0 字节即关闭。**三路对拍：** 40 个会话仍全部逐字节一致，统计与上一轮相同。**变异：** 还原为 EOF 即关闭、不转发 EOF、不等 Godot 回复、连接错误记为 IO，四种都被新测试检出。python_sim 的说明已同步 | 关闭 |
| R2 | 只改测试，recording 与 Projection 的实现没有变。**断言：** 字段改为 z、a、中文且值互不相同；补上 busy、无法解析的 JSON、无效 UTF-8、协议 error 的 level 与类型，scene_error 与 backend_unavailable 的 level，以及 close / ended / busy 之后的正常断开与无提示断开的分类。**变异：** 上一轮未检出的 5 种现在全部检出，分别是列按键名排序、值按键名排序、busy 不高亮、无法解析的行不高亮、正常 close 算作意外断开 | 关闭 |

## 验收证据

- **默认验证：** `./tools/verify.sh`（Godot 4.7.2，head 1309233）。资源导入与 61 个 Godot headless 套件共 9,150 项检查通过；pytest 640 项通过，用时 318.5 秒；与汇报一致。
- **本次默认对拍：**
  - 内核：120 个随机、35 个定点会话，310 回合、13,970 条消息全部一致。
  - 网关：两种来源各 20 个随机、35 个定点会话，各 110 回合、4,150 条消息全部一致；signal_features 10 项齐全，字段数 0 / 1 / 2 / 3 都出现。
  - 新增的 4 项真实生命周期测试单列计数。
- **三路对拍：** 40 个会话、4,153 片、每路 2,243 行回复，全部逐字节一致。两个中间件的 `--record` 重组、下载与回放均与上一轮同样一致。
- **变异：** 共 37 种，检出 31 种。存活 6 种，都属于返工计划非阻塞说明 5：立即转发的时延、切换到无效 Python 文件、启动时的 SOURCE_LOOP、Origin、回放版本、快照复制。按用户决定，不在本次范围。
- **未重复的检查：** recording、Projection 与页面都没有改动，浏览器检查沿用上一轮结果（44 项通过）。
- **其他：** 变更 Markdown 的 94 处本地链接有效；`git diff --check 2b64aad..1309233` 通过。
- **脚本与日志：** 在 `.godot/signal-gateway-review/p2/`（`*-rework.log`），不纳入 Git。

## 非阻塞说明

1. **复审中另见：** 客户端在会话中途 RST 时，Python 来源记为 io_error「连接 IO 失败」（error 行），Godot 来源记为「意外断开 · 客户端断开」。这是阶段 2 原有的行为，客户端观察不到差别，只是面板显示不同；可与下一条一起后续处理。
2. **已决定暂缓的事项：** [返工计划](006-signal-gateway-phase-2-rework-plan.md#非阻塞说明)的非阻塞说明 1–6 与阶段 1 的三项遗留说明，按用户 2026-10-29 的决定以后另行安排。

## 交接

signal-gateway 阶段 1–2 全部验收通过，任务完成。以上非阻塞事项需要处理时，由用户另行发起整理任务。
