# analyse-thread：独立分析线程执行汇报

- 任务 ID：analyse-thread
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：执行完成，待 Claude Code 验收
- 依据：[已确认计划](008-analyse-thread-plan.md)（05b0d8b），以及用户本次执行指令；[前序架构审查](006-architecture-review.md)、[A2 / A4 修复记录](007-architecture-review-claude-fix.md)（1db851a）。
- Git 基线：sim-front `05b0d8b`；工作区初始干净。
- 审查目标：实现、测试、文档、本报告与索引同提交，由本报告的引入提交确定实际 head，不预填自身 SHA。
- 下一接手者：Claude Code（独立验收 AC-T1–AC-T7）

## 完成与证据

| AC | 实际结果 | 证据 / 状态 |
| --- | --- | --- |
| AC-T1 | **105 / 105** 组完整结果逐字节相同：50 张质量图的低 / 中档共 100 组，40×30 高档 1 组，含路线点的动态图主任务 / 自定义专用任务 2 组，静态主任务 / 自定义专用任务 2 组。包括事件、复核、显示轨迹、失败信息和诊断，不删结果字段。 | 已完成；`.godot/analyse-thread/equivalence-summary.json` 及 `equivalence/{quality,high,extras}/` 的逐组双份 JSON。 |
| AC-T2 | 100×100 中档分析的主线程处理窗口最长 **9.474 ms**，中位数 **0.029 ms**，P95 **0.196 ms**；包含分析启动及结果回填。计时窗口定义见下。 | 已完成；`after-editor-large-medium.json`、`performance.json`。 |
| AC-T3 | 40×30 高档：编辑器 79.833330 s / 命令行 79.764195 s = **1.000867**。100×100 中档：80.050573 s / 78.440212 s = **1.020530**。两者均小于 1.15。改动前编辑器分别为 **185.399348 s / 173.087620 s**。 | 已完成；同机顺序运行，日志与指纹见性能记录。 |
| AC-T4 | 点取消、编辑、撤销 / 重做、切图、重新加载、开始运行、关闭项目均即时清空会话中的任务结果，线程请求至 join 小于 1 秒；取消后可立即请求新任务，旧线程回收后启动，旧结果不再发布。 | 已完成完整 headless / native 回归；最大请求至 join 为 0.310416 s。`analysis_ui` 记录各入口请求至 join 的保守上界；`analysis_thread` 覆盖静态 / 动态取消与立即重启。 |
| AC-T5 | 关闭项目同步取消并 join；实际退出测试在独立 Godot 子进程中用主快捷键退出，退出码 0，无 WARNING / ERROR 或线程销毁警告。 | 已完成；`analysis_thread_ui` headless / native 均通过。 |
| AC-T6 | 登记表、AnalysisRules、四处静态 RegEx、主线程专用 API 逐项核对；无需修改 scene 或仿真核心。额外保护了测试 Logger 的跨线程错误字段。 | 已完成；逐项核对表见下。 |
| AC-T7 | architecture / development / AGENTS 线程约定及 A4 已同步；新增套件登记到 verify.sh。pysim、editor/core/sim、editor/core/scene 均未改。 | 已完成；完整验证 123 PASS / 0 FAIL。 |

## 实现与生命周期

- `AnalysisController` 在开始任务时调用 `SceneDocument.overlay({}, [])`，任务仅持有节点表副本与共享的冻结节点；参数和规则也由任务复制。编辑 / 撤销 / 重载后的原地图不会改到工作快照。
- `AnalysisTimelineCache.lookup / store / clear` 加 Mutex。条目在发布后只读，节点身份和顺序的原检查不变；即使取消与清空后旧线程存入旧快照的记录，也不能命中新图的节点身份。
- `AnalysisTask` 保留原 `step / checkpoint / run / cancel` 接口。计算字段由驱动线程独占，锁内发布 phase、progress、repair_round、自动时限、done、result。新增 `request_cancel()` 只设置锁内请求，不在主线程恢复协程；原 cancel() 的按步即时语义保留。
- 新增控制器层 `AnalysisWorker`：每任务专用 Thread，用 1,000,000 µs 的预算循环 step。正常完成先在线程内释放大块工作缓冲，再允许主线程消费结果。取消任务进入退役列表，结束后 wait_to_finish；新任务可立即排入，但退役线程结束前不启动第二个计算线程。关闭项目 / _exit_tree 同步回收全部线程。
- 主线程每帧只 poll 一次状态快照，不直接读线程中的计算字段；结果、提示、缓存说明及自定义任务串接仍在主线程。短阶段的摘要随快照传回，显示为「已过」，防止一帧内完成的预演 / 复核完全丢失状态提示。
- 静态任务也走线程。为保留取消检查，Task 调用已有的协作 Graph / Search 版本，保持 SceneAnalysis 同步静态接口的操作与合并顺序；默认测试另与同步结果比较。静态自定义路线保持跨段破坏记录。没有改搜索算法、候选顺序、预算、内核行为或保存格式。
- 为满足启动帧预算，仅调整分析表单的无变化提交：没有待提交文本时省去一次完整控件重建，有修改 / 拒绝时仍在原地图规范化。`AnalysisRuleRow.commit()` 返回是否存在待提交文本；现有跨地图输入、非法输入恢复、保存与关闭回归保留。

## 第 6 条线程安全核对

| 项目 | 核对与处理 |
| --- | --- |
| NodeTypes | ITEM_TYPES 与 _registry 在类型构造时建立。生产调用仅遍历 / 查找；Spec 元数据只在构造期设置，Inspector / 事务改的是节点值。工作前已有经校验的文档，初始化已完成。无需 scene 改动。 |
| LogicTypes | _registry 构造后不变；模块实例的 id / category / label 只在 _init 写入，parameters() 创建新 Spec，matches / accepts 只读，execute 改的是该次 Simulation。没有跨任务的模块运行状态。 |
| InteractionRules | MODULES 为常量；map_properties / map_settings 创建新 Spec，create 为每个内核创建新规则实例，运行状态不共享。未改 editor/core/sim。 |
| LocalSettings.CATEGORIES | 构造后只读，各 LocalSettings 的 _values 为实例数据。分析调用链不读取 EditorContext / 本机设置实例，不把设置对象传入线程。 |
| AnalysisRules | _types 仅在构造时写入，规则类型模块没有运行期自身修改。UI 的增删改作用于会话规则，Task 使用深复制的规则数组；共享的 solver.registry 仅查找。 |
| NodeTypes._id_pattern | 一次编译，后续只有 search，无并发 compile / clear；保留静态实例。 |
| PropertySpec._edge_space / _asset_pattern | 同上，检查输入仅产生本次调用的匹配结果。表单校验与工作副本校验可并发，不改共享 RegEx。 |
| StrictJson._raw_controls | 编译后只读；Reader 的游标 / 结果为每次 parse 的新实例。分析使用 encode 数据入口，字符串输出主要由主线程工具执行；不增加共享解析状态。 |
| ProjectStorage._uid_pattern | 项目读取 / 保存仍在主线程，不放进 Worker；该 RegEx 也只编译一次后 search。无需加锁或复制。 |
| RegEx 原生实现依据 | 核对 Godot 4.7 的 [RegEx::search](https://github.com/godotengine/godot/blob/4.7/modules/regex/regex.cpp#L196-L255)：方法只读已编译模式，每次调用单独创建 match context、match data 和返回对象。未并发重新编译或销毁这些静态实例。 |
| 核心 / 内核 API | 分析数据、Graph、Simulation 均为任务私有的 RefCounted 数据对象；SceneNode 是数据模型，不是 Godot Node。未调用场景树、Control、Engine.get_process_frames、渲染或网络入口。Engine.get_process_frames 只留在主线程 Controller。源码核对结合真实工作线程探针与 105 组重跑。 |
| 额外共享对象 | VerifySuite.ErrorWatch 的 Logger 回调可能来自工作线程，为错误字符串读写加 Mutex。工作缓存和状态另分别由 Cache / Task 的 Mutex 保护；没有关闭 Godot 线程安全检查。 |

默认 `analysis_thread` 还在工作线程活动期间反复执行主线程的 ID / 名称 / JSON 校验和 schema 读取，核对登记内容不变；覆盖快照节点身份共享、原图编辑后隔离、缓存失效、请求式取消、静态与动态取消、立即重启及 shutdown。

**editor/core/scene 改动清单：空。** 线程安全不需要修改场景模型、事务、编解码或静态 RegEx 实现。

## 性能测量与口径

环境：Godot 4.7.2、Apple M5 / Metal。先在 `.godot/analyse-thread/base` 的 05b0d8b 冻结 worktree 测改动前编辑器，再在实现上顺序测命令行与编辑器；不与 verify / 对拍并行。开始前确认 screen_locked=false，测量进程期间用 caffeinate -di 防止空闲锁屏，不修改真实设置。

| 图 / 强度 | 改动前编辑器 | 最终命令行 | 最终编辑器 | 编辑器 / CLI | 处理窗口最大 / 中位 / P95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 40×30 / 高 | 185.399348 s | 79.764195 s | 79.833330 s | 1.000867 | 8.555 / 0.027 / 0.072 ms |
| 100×100 / 中 | 173.087620 s | 78.440212 s | 80.050573 s | 1.020530 | 9.474 / 0.029 / 0.196 ms |

主线程逐帧窗口从 process_frame 开始，到最高 process_priority 的采样节点排入的 deferred 标记结束，覆盖 Controller、面板、画布及当时已排队的延后回调；分析启动与结果呈现都计入。**不包含 RenderingServer 同步 / 图形驱动等待及帧限睡眠**。这是场景树 / 脚本处理窗口，不能与包含图形等待的整帧间隔混用。Godot 原生 [TIME_PROCESS 的实现](https://github.com/godotengine/godot/blob/4.7/main/main.cpp#L4689-L4762) 按秒发布峰值，初版工具把该读数当成逐帧分布，已校正并保存初测数据。

校正采样后的初测曾出现 12.503 / 12.505 ms 的启动帧。阶段归因表明它来自启动而非收尾；去掉无待提交内容的完整表单刷新后，最终为 9.474 ms。另保留结果交付前完成工作缓冲清理的生命周期处理。没有缩小地图、修改内核、调整算法或降低验收门槛；初测与最终记录均保留。

- 最终记录：`.godot/analyse-thread/performance.json`、`performance-sequence.jsonl`、`performance-source-hashes.json`、`after-{cli,editor}-*.json` / `.log`。
- 早期记录：`preliminary-performance/`、`before-handoff-fix/`、`before-form-fix/`；旧编辑器基线为 `before-editor-*.json` / `.log`。
- 复跑工具：`tools/measure_analysis_editor.gd`、`tools/measure_analysis_dynamic.gd`。测量时 HEAD 为 05b0d8b 加本次实现，执行源码指纹随记录保存，交付前再次核对与实际源码一致。

## 完整结果验收与测试调整

顺序执行 `tools/verify_analysis_worker.gd -- quality ...`、`-- high ...`、`-- extras ...`；记录在 `final-acceptance.log` 与三份 equivalence 日志。质量集 seed=20261127，基准 seed=20261126 且保留原生成消耗顺序。AnalysisResultWriter 沿用已有测量工具的完整固定键序编码，不排除任何结果字段。105 组各有 stepped / threaded 原文及 SHA-256。

新增默认 `analysis_thread` 与 headless / native 的 `analysis_thread_ui`；大批对拍单独运行，避免挤入默认快套件时限。原 UI 测试在需要结果的位置改为等待异步完成，不再假定松开按钮后若干固定帧即可完成；原交互、数据、像素与持久化断言保留。取消用例新增等待退休与请求至 join 的一秒断言。未改原 analysis / analysis_dynamic 算法断言。

## 完整验证与交接

运行命令：

```sh
SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node /usr/bin/caffeinate -di ./tools/verify.sh --native
git diff --check
git diff 1db851a..HEAD -- pysim editor/core/sim editor/core/scene
```

- 完整验证 **123 PASS、0 FAIL**，其中 **45 个 native 套件**；pysim **704 passed in 172.62s**。日志：`.godot/analyse-thread/full-native.log`。
- analysis 5,669 项、analysis_dynamic 15,746 项、analysis_settings 119 项，全部通过。新 analysis_thread 本次 240 项；analysis_thread_ui 两种模式各 5 项，包含实际退出子进程。UI 的等待断言数量随调度帧数变化，不作为固定覆盖数字。
- 全量两种模式的取消请求至 join 上界：点取消 / 进度观察者取消最大 2.425 ms，编辑 / 撤销 / 重做最大 17.891 ms，切图 4.741 ms，重新加载 7.180 ms，开始运行 310.416 ms，关闭项目 0.612 ms。均小于 1 秒；这些值包含主线程观察和回收延迟，不把它们伪称为线程的精确退出时刻。原文在 `final-analysis_ui.log` / `final-native_analysis_ui.log`。
- `git diff --check` 通过；对 1db851a 的 pysim、editor/core/sim、editor/core/scene 差异为空（也检查工作区内容）。计划文件未改。
- 最终性能执行源码指纹仍与交付内容相同，105 组完整结果记录全通过；汇总 `.godot/analyse-thread/final-checks.json`。
- 真实 `settings.cfg` 及 `~/.config/sim-front/` 文件集合、SHA-256 与 mtime_ns 前后相同。native / 测量前均确认屏幕未锁定；临时项目 / 设置由夹具创建清理，不打开真实浏览器，不新增固定端口。用户原 Godot 编辑器 PID 81476 仍在。
- 初期局部回归发现了原 UI 测试对静态同步完成的假定，已改为等待真实异步结果；核心错误结果按完整编码比较，避免把新建 Diagnostic 的对象身份当成数据差异。测量工具校正与启动帧修复均在最终测量前完成，失败 / 初测记录保留，未用失败数据冒充通过。

未改计划，不处理 N13，不改 pysim、仿真、协议或数据格式；不使用独立进程实现分析。退出回归的子进程仅用于测试真实应用关闭。完成后不推送，停止等待 Claude Code 验收。
