# analyse-destroy-route：执行汇报

- 任务 ID：analyse-destroy-route
- 日期：2026-12-03（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现与验证完成，待 Claude Code 验收；AC-D4 性能退化交 PM 取舍
- 依据：[计划](008-analyse-destroy-route-plan.md)（1b2d59b，已确认）；用户本次执行指令。
- Git 基线：1b2d59b91a83f44f4900a845ed87d0f5df6401d6（master）；开始时 project.godot 已有用户修改（删除 locale/fallback），保留、不纳入本提交。
- 实际范围：D1、D2 与相应测试、文档、测量；本报告与实现同提交，实际 head 由报告引入提交解析。
- 下一接手者：Claude Code（验收）；PM（AC-D4 性能数据取舍）。

## 完成与证据

| ID | 改动 / 验证 | 状态 |
| --- | --- | --- |
| AC-D1 | graph.breach 不再要求匹配 destruction PD 规则；仍需 destroy 动作、所有阻挡目标可破坏，并保留 camera → object → terrain / 文档顺序、转向与动作耗时。独立 oracle 单独解除同一旧条件 | 已完成，完整验证通过 |
| AC-D2 | 耗时计算未改；新增五种 Quota × 有／无规则的精确时刻与内核重放，PD 规则仅计风险，无规则 PD 为 0 | 已完成，完整验证通过 |
| AC-D3 | 静态、动态与自定义路线共用图；动态 blocking camera 只能靠无规则破坏到达，在三档及自定义路线中复核，并由独立 replay 再核对 | 已完成，完整验证通过 |
| AC-D4 | 基线、新实现九组测量顺序运行。已发现超过 1.5 倍退化，完整数据见下表；未增加任何限制，交 PM 决定 | 已测，交 PM 取舍 |
| AC-D5 | 旧语义断言按原目的更新，清单见下文；新增反例，不放宽断言 | 已完成，完整验证通过 |
| AC-R1 | 已走／未走均为 4 屏幕像素的连续圆角描边；先灰后青，等待不打断移动点列，跳跃仍为直线。先合并共线点，再用批量线段与半径 2 的抗锯齿圆形连接／端帽，避免 miter 尖角、直线珠点和外侧缺口 | 已完成，native 65 项通过 |
| AC-R2 | 线路之后的标记绘制顺序保留；补起终点、等待环像素检查，原有破坏／PD／CDP／断点和真实时间链输入检查保留 | 已完成，native 65 项通过 |
| AC-G1 | verify.sh --native、diff 检查、源码哈希与设置隔离 | 已完成，完整验证通过 |
| AC-G2 | 中英使用说明同步破坏权限、默认墙门、PD 风险、QuotaCost / Quota 与完成时刻，以及颜色、线宽、圆角和跳跃 | 已更新 |

## 旧测试调整清单

1. verify_analysis 的无规则破坏：由拒绝改为可达，核对 4 个前置／阻挡目标、零事件／零 PD、228 时间单位与真实内核重放。
2. 同套件的独立阻挡 camera：由拒绝改为可达并重放，另加不可破 camera 的拒绝；缺 destroy 与不可破墙仍拒绝。
3. 地形种类占位检查：入侵者移除 destroy，仍逐项判断 wall / entrance 阻挡、ground / floor / unloaded 不阻挡。
4. 不连通自定义路线：墙显式设为不可破，仍定位 segments[1]。
5. analysis_dynamic 的 camera_permissions：保留「动态规则不改变通行／破坏权限／静态事件」图比较；旧的「三档均拒绝、不预演」改为三档均复核无规则破坏，并用独立 oracle 校验时间、事件与指标；增加动态自定义路线与不可破 camera 反例。
6. analysis_oracle 的目标枚举不再把缺少 PD 规则视为禁止破坏；随机独立对照每四次移除 destruction 规则，仍保持原有最优性、PI、重放和重复求解一致性断言。
7. verify_analysis 的 _risk_ties：隔开两条走廊的墙显式设为不可破，保留原有事件顺序无关、同风险取更早路线及全部原始指标断言；动态摄像头前置目标用例仅将说明改为「camera 先于 wall」，目标顺序断言不变。analysis_settings、analysis_polish、analysis_polish_high、analysis_thread、analysis_ui 的原有断言均保持不变，局部复跑通过。

8. 验证环境隔离：workspace_slice 原先直接读取真实 settings.cfg，用户的 zh_CN 导致保存按钮英文断言失败；1b2d59b 基线独立复现同一失败（baseline-workspace-slice.log）。按 AGENTS.md 补一行临时 settings_path；断言不改，真实语言不改。不是 D1 的产品行为变化。

## AC-D4 测量

基线在 `.godot/analyse-destroy-route/base` 临时 detached worktree（1b2d59b），新实现使用本工作区。保留该 worktree 供复核。所有产物位于 `.godot/analyse-destroy-route/`，不入库。

- 同一机器、同一 Godot；用户暂停／结束自己的运行窗口，编辑器保持打开。先基线九组，再新实现九组，每组单独 headless 进程；不与 verify 并行。order.jsonl 记录顺序。
- bench.gd 复用 measure_analysis_dynamic 的 AnalysisDynamicFixture.generate 与种子 20261126，依次消费同样的 patrol / small / large 图，测 40×30、100×100 两组动态图。只保留 vision / camera 动态规则，不挂破坏规则。
- 静态大图为 100×100、room=10、无守卫／摄像头、seed=20261203，规则为空。三组地图入侵者均带 destroy，墙按预设默认可破、QuotaCost 5。
- 每组计时不含建图与结果写盘，驱动 create_task / step(12000) 到完成，包含分析各阶段；同时保存各阶段耗时、内存峰值、结果指标、规模与 warning。表中内存为 Godot Performance.MEMORY_STATIC_MAX（十进制 MB，包含夹具建图），不是进程 RSS。base-measure-sources.json / new-measure-sources.json 记录分析核心和共享夹具哈希，已核对与交付分析核心逐文件一致。

| 场景 | 档 | 基线秒 | 新实现秒 | 倍率 | 新实现峰值 MB | 提示 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| 40×30 动态 | low | 1.273 | 1.908 | 1.498× | 81.4 | 无 |
| 40×30 动态 | medium | 5.484 | 13.731 | 2.504×（>1.5） | 105.6 | 无 |
| 40×30 动态 | high | 28.268 | 104.655 | 3.702×（>1.5） | 198.3 | 无 |
| 100×100 动态 | low | 13.088 | 24.503 | 1.872×（>1.5） | 165.2 | 无 |
| 100×100 动态 | medium | 48.426 | 96.667 | 1.996×（>1.5） | 397.7 | 无 |
| 100×100 动态 | high | 98.856 | 530.107 | 5.362×（>1.5） | 717.7 | 8000 万状态上限：基线保留 5 → 新实现 4 |
| 100×100 静态 | low | 0.573 | 0.796 | 1.390× | 81.4 | 无 |
| 100×100 静态 | medium | 0.577 | 0.783 | 1.355× | 81.4 | 无 |
| 100×100 静态 | high | 0.569 | 0.782 | 1.375× | 81.4 | 无 |

五项超过 1.5 倍，100×100 高档还触发既有状态上限提示；基线高档原本也有同一上限提示（保留量降到 5），新实现进一步降到 4。新实现所有组均成功完成。comparison.json 可复算全部数字。

100×100 高档的搜索阶段由 84.752 秒增至 514.303 秒，预演 3.258 → 3.303 秒、复核 10.457 → 11.743 秒。两边最终指标均为 198 tick、PD 0、0 次破坏，四类合并；这里只比较这些实测指标，不宣称完整结果字节相同。

超过 1.5 倍的项按计划交 PM 决定是否接受；没有改保留量配置、走廊宽度、规模上限或自动降级规则。

## 验证与隔离

- 首轮局部验证发现新增夹具使用无效 terrain all 目标、未归一化界面设置，以及独立动态 replay 未取得自动时间上限；修正夹具后复跑，未修改校验、时间算法或放宽断言。首次日志 verify-local.log 保留在本轮产物中。
- 局部 analysis 5074、analysis_dynamic 15778、analysis_settings 119、analysis_polish 19、analysis_polish_high 22、analysis_thread 206、analysis_ui 348 checks，均 0 failures；日志 verify-related.log / verify-local2.log（后者仍含修正前 _risk_ties 失败，最终 analysis 结果以 verify-related 为准）。最终渲染版 native analysis_timeline_ui 65 checks，0 failures，见 native-route-local2.log。最终完整验证 129 个 PASS、0 failed suites，752 passed in 179.23s；见 verify-native.log。最终 129 份套件日志已复制到 verification/，均无 SCRIPT ERROR / ERROR；摘要 verification-summary.json。
- 手工截图由未登记进默认测试的 shot.gd 生成，覆盖 route-3.0 / 5.0 × false / true，以及 markers-60 / 240.png；最终日志 shots-final.log（65 checks，0 failures）。已人工核对两色等宽、连续圆角、跳跃直线及标记覆盖。圆角图是无实际底图的合成路线夹具（界面显示 No basemap），动态标记图使用已加载的临时示例底图。自动套件不输出截图。
- 未改 pysim、仿真、场景模型、导出、协议和 schema；对应路径 diff 为空；git diff --check 通过。真实 settings.cfg 的 SHA-256 与 mtime 前后完全相同（保持用户的 zh_CN），gateway.json 始终不存在，见 real-settings-before / after.json。
- 首轮完整验证为消除截图中的直线珠点而主动停止（仅停止自有测试进程树，未关闭用户编辑器），日志 verify-before-collinear.log 不作为通过证据；最终源码清单在重新完整验证前更新，其后完整运行有 2 处 workspace_slice 语言隔离失败，见 verify-before-settings-isolation.log；修复夹具后重新完整复跑，最终复跑 0 failed suites（见上条），失败日志仅用于记录定位过程。
- project.godot 用户原有修改的哈希保存在 user-project.sha256，最终哈希一致，排除提交。

- verified-sources.json 覆盖最终七份非文档任务文件，完整验证开始后未再改源码，最终 SHA-256 全部一致。

## 交接

按计划交 Claude Code 验收，AC-D4 的明显退化交 PM 取舍；未推送，不改原计划。
