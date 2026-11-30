# analyse-thread：R1 复审与最终验收

- 任务 ID：analyse-thread
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过，任务验收结束
- 依据：
  - [计划](008-analyse-thread-plan.md)（05b0d8b）；
  - [验收与返工计划](010-analyse-thread-rework-plan.md)（591d3cb）；
  - [R1 返工汇报](011-analyse-thread-rework.md)（Codex）；
  - 用户：「任务已完成」。
- Git 基线：sim-front 591d3cb9d52b82abf9758544dbae770eb7c40444（代码基线 1a113c8）
- 审查目标：34ff070bc011d222ef66af806a0ed027a27e462d（`task.gd`、返工汇报与索引同提交）
- 下一接手者：用户（任务已结束）

## 结论

- **R1 通过：** 发布状态和读取取消标记改为限频后，纯计算速度恢复到与改动前相差约 1.2%，结果不变，取消照常及时。
- **整体通过：** AC-T1–AC-T7 已在返工计划中通过，本次改动只涉及 `checkpoint()` 和 `update_progress()`，不影响那些结论。analyse-thread 验收结束。

## R1 复审

| 项目 | 结果 |
| --- | --- |
| 代码 | `task.gd` 只改了两处：<br>- `checkpoint()` 平时只读时间，约每 1 ms，或在强制让出、到达截止时间时，才进入锁内发布状态，并顺带读取取消请求；<br>- `update_progress()` 只在进度数值变化时发布。<br>阶段变化、完成和取消仍然立即发布。取消请求合并到 `_publish()` 的同一把锁里。按步驱动下 `cancel()` 的语义不变，算法和计算顺序不变 |
| 性能 | 我用原始 JSON 复算：40×30 中档基准交替各跑两次，搜索耗时 05b0d8b 为 7.8105 / 7.8415 秒，返工后为 7.9190 / 7.9266 秒。均值差 +1.24%，满足 ≤ 2%；返工前是 +8.5% |
| 结果 | 四次运行的完整结果 SHA-256 相同。我复算了 high / extras 共 5 组，按步版与线程版逐字节相同 |
| 取消 | 18 次取消记录中最长 0.212 秒（开始运行），其余都在 7 ms 以内；关闭项目的回收断言和带活动分析的退出子进程检查都通过 |
| 测试 | 全部通过，0 个失败：<br>- `analysis_thread`：214 项；<br>- `analysis_thread_ui`：headless 和 native 各 5 项；<br>- `analysis_ui`：headless 357 项、native 307 项。<br>后两个套件的检查数会随异步等待的帧数变化 |
| 一致性 | 提交中 `task.gd` 的 SHA-256 与测量时记录的相同（d847c109…）；`git diff 1db851a..34ff070 -- pysim editor/core/sim editor/core/scene` 为空，`git diff --check` 通过；真实设置文件的哈希和修改时间不变 |

## 遗留

- **非阻塞观察：** 返工计划的 N1–N4 照旧留作以后。
  - N1：静态分析流程有两份，以后可让同步接口直接驱动任务，并一并消除 A2 的重复；
  - N2：状态区的「已过」摘要；
  - N3：一处多余空行；
  - N4：线程启动失败只有 `assert`。
- **本机文件：** 改动前代码的临时 worktree（`.godot/analyse-thread/base`）已移除，可随时从提交重建。测量与对拍证据仍在，都不入库：
  - `.godot/analyse-thread/`：139 MB；
  - `.godot/analyse-thread-rework-r1/`：14 MB；
  - `.godot/review-analyse-thread/`：本次审查的短测试输出。
- **推送：** 尚未推送，用户要求时经 SSH 推送。
