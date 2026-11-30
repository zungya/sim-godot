# analyse-thread：R1 检查点发布开销返工

- 任务 ID：analyse-thread
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：R1 已修复，指定验证通过，待 Claude Code 复审
- 依据：[返工计划](010-analyse-thread-rework-plan.md)（591d3cb9d52b82abf9758544dbae770eb7c40444）、[原计划](008-analyse-thread-plan.md)（05b0d8b）与用户仅修 R1 的授权
- Git 基线：591d3cb9d52b82abf9758544dbae770eb7c40444；代码基线为其父提交 1a113c8733e5b8f35839f0ac781e2e6cac8c43e2
- 审查目标：代码、此汇报及索引同提交；实际 SHA 由本文件的引入提交确定
- 下一接手者：Claude Code（复审 R1）

## R1：限频发布与取消轮询

仅修改 `editor/core/analysis/task.gd`：

- `checkpoint()` 保留原来的计时、让出位置和计算顺序；通常只检查时间，约每 1 ms 才进入锁内发布状态并读取取消请求。强制让出或到达本步截止时间时立即发布。
- 将取消请求的读取合入 `_publish()` 的同一把锁，省去原先每个检查点的两次锁定及状态字典分配。
- 阶段变化、实际进度变化、每步结束、完成和取消时仍发布。重复的相同进度不再重建状态字典。
- `request_cancel()` 仍只写请求标记，按步驱动的 `cancel()` 语义不变。未修改搜索算法、候选顺序、修正顺序或结果计算。

| R1 验收项 | 实测结果 | 状态 |
| --- | --- | --- |
| 与 05b0d8b 交替各跑两次 40×30 中档 | 平均搜索时间 +1.23644%，两组分别约 +1.39%、+1.08%，均在 2% 内；四次完整结果字节相同 | 已完成 |
| 指定局部 headless / native 套件与取消回收 | 6 项 PASS（含 import），0 个失败套件；18 次取消记录最长 211,984 μs，关闭项目的专门生命周期断言也在 1 秒内通过 | 已完成 |
| high / extras 与按步版完整结果相同 | 共 5 组，逐字节比较及 SHA-256 均相同 | 已完成 |

## 性能对比

使用现有 `.godot/analyse-thread/base`，实际基线为 `05b0d8b857549e94755b182269555d33ab8c8e27`。Godot 4.7.2、同一台 Apple M5 机器，按下表顺序串行运行；没有与验证并行。命令为：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path <baseline-or-current> \
  -s res://tools/measure_analysis_dynamic.gd -- benchmark small medium \
  --output-dir=<case-directory> --snapshot=<case-directory>/result.json
```

| 顺序 | 代码 | 搜索耗时（秒） | 整体耗时（秒） |
| --- | --- | --- | --- |
| 1 | 05b0d8b，第 1 次 | 7.810528 | 8.429624 |
| 2 | R1，第 1 次 | 7.918979 | 8.547549 |
| 3 | 05b0d8b，第 2 次 | 7.841483 | 8.468436 |
| 4 | R1，第 2 次 | 7.926560 | 8.565034 |
| 平均 | 05b0d8b | 7.826006 | 8.449030 |
| 平均 | R1 | 7.922770 | 8.556292 |

搜索均值相差 **+1.23644%**，满足 ≤ 2%。四次完整结果的 SHA-256 都是 `e6fbf52f36f9545911de46a516352aae76f0f5cec385f09d5037a34fe68c2b7c`。

测量时当前 HEAD 为 591d3cb，另含本次 `task.gd` 补丁；测量后未再修改源码。该文件 SHA-256 为 `d847c109e9671e07566dc870791f9a487022e7235b2a546fb6e5ba76d36c20ed`，交付前已再次核对。原始命令、顺序、耗时、快照及日志保存在 `.godot/analyse-thread-rework-r1/benchmark.py`、`benchmark.json` 和 `base-1/`、`rework-1/`、`base-2/`、`rework-2/`。

## 回归验证

运行 native 前通过只读 `CGSessionCopyCurrentDictionary` 检查，`screen_locked=false`；使用临时 `caffeinate -di` 保持验证期间唤醒。

```sh
./tools/verify.sh --native analysis_thread analysis_thread_ui analysis_ui
```

| 套件 | 断言数 | 失败数 |
| --- | --- | --- |
| analysis_thread | 214 | 0 |
| analysis_thread_ui（headless） | 5 | 0 |
| analysis_ui（headless） | 357 | 0 |
| analysis_ui（native） | 307 | 0 |
| analysis_thread_ui（native） | 5 | 0 |

取消按钮、进度回调取消、修改 / 撤销 / 重做、切换地图、外部重新加载、开始运行、关闭入口均覆盖。headless / native 合计 18 次取消记录；最长为开始运行的 0.211984 秒。另有关闭项目的 1 秒回收断言，以及有活动分析时快捷键退出子进程的检查：退出码 0，无 WARNING / ERROR。日志副本及汇总为 `.godot/analyse-thread-rework-r1/native.log`、各套件同名 `.log` 和 `cancellation.json`。

随后顺序执行：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
  -s res://tools/verify_analysis_worker.gd -- high \
  /Users/zungya/Project/godotProject/sim-front/.godot/analyse-thread-rework-r1/equivalence/high
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
  -s res://tools/verify_analysis_worker.gd -- extras \
  /Users/zungya/Project/godotProject/sim-front/.godot/analyse-thread-rework-r1/equivalence/extras
```

40×30 高档、动态含路线点、动态自定义路线、静态主任务、静态自定义路线，共 5 组完整结果全部逐字节相同。额外用 Python 直接比较文件字节并复算 SHA-256；汇总在 `.godot/analyse-thread-rework-r1/equivalence-summary.json`，完整文件与两份运行日志均保留。

## 范围与交接

- `git diff --check` 通过。
- `git diff 1a113c8 -- pysim editor/core/sim editor/core/scene` 为空；整个原任务的 `git diff 1db851a -- pysim editor/core/sim editor/core/scene` 也为空。
- 未修改计划、已有测试断言、算法或其他生产文件；返工单的 N1–N4 未处理。按授权未重跑完整 verify 与 105 组全量对拍。
- 没有打开真实浏览器、写入真实设置或关闭用户的 Godot 编辑器。真实设置的内容哈希及修改时间与运行前一致，证据为 `.godot/analyse-thread-rework-r1/settings-before.json`、`settings-after.json`；用户原有编辑器进程仍在运行。
- 原始基线 worktree 与复审产物保留；未推送。请 Claude Code 复审 R1 的限频逻辑、性能及取消与结果回归，提交后停止执行。
