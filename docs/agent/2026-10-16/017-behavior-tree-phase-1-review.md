# behavior-tree：阶段 1 复审

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1；R1–R3 已关闭）
- 依据：[计划](013-behavior-tree-plan.md)（交接时的提交 c07ca36）；[阶段 1 返工计划](015-behavior-tree-phase-1-rework-plan.md)（交接时的提交 6e0edc3）；[Codex 返工汇报](016-behavior-tree-phase-1-rework.md)；[Codex 阶段 1 执行汇报](014-behavior-tree-phase-1-execution.md)
- Git 基线：6e0edc3f7498b221637f46e9989b928117f65e0d
- 审查目标：040a8c1（behavior-tree 阶段 1 返工提交）
- 下一接手者：用户（向 Codex 下达阶段 2 执行指令）

## 审查范围

6e0edc3..040a8c1 的 6 个文件：

- BehaviorTreeData：at / move_to 的 target 先检查是字符串且属于允许的三项，再决定是否需要 cell 字段；参数循环中重复的 target 检查删除。
- behavior_format：新增 24 项检查，覆盖 at / move_to × 整数、数组、对象、布尔、小数、null × 文本与事务两条路径。
- node_codec：恢复上一版本节点的独立拒绝用例。
- scene_format「外部读取与校验」；交接索引与返工汇报。

逐行阅读差异，聚焦 R1–R3 及受影响范围。重跑上一轮的边界探针，并把结果与修复前逐行比对；重跑协议 v2 黑盒会话；重跑 `./tools/verify.sh --native`。

## 结论

通过。R1–R3 均已修复并验证。连同[返工计划](015-behavior-tree-phase-1-rework-plan.md)中已核对的其他各项，阶段 1 的 AC1.1–AC1.12 全部满足，阶段 1 结束。

## 问题与处置

| ID | 修复与核对 | 状态 |
| --- | --- | --- |
| R1 | 探针 `probe_bounds.gd`、`probe_target.gd`：五种非字符串 target 在文本中都返回 PROPERTY_RANGE，定位到 target 及其行号；通过事务设置同样被拒绝；全过程没有脚本错误。其余 24 种畸形的树、10 种路线、9 种 null、运行时事务、缩小网格和磁盘读取的结果与修复前逐行相同。只有一处诊断顺序变化：target 为 null 且多出 cell 时，现在先报 target 而不是 cell，两者都是拒绝，先报根因更合理。新增的 24 项检查还核对了失败后模型、节点文本、导出和撤销 / 重做历史都不变 | 已关闭 |
| R2 | 恢复的用例输入版本 6 且网格总数超限的 grid 节点，要求恰好一条 VERSION 诊断、消息为「仅支持 sim-node 格式版本 7」，同时证明版本检查先于场景规则 | 已关闭 |
| R3 | 「外部读取与校验」补充了 behaviorTree 导出 name、root 并链接树的结构规则，补充了 REQUIRED_REFERENCE、behavior 的目标类型，以及路线点和树中 cell 参数的网格边界；链接与锚点有效 | 已关闭 |

## 验收证据

- 协议 v2 黑盒核对：40 个随机项目的会话全部通过，3,212 条消息与参考模型逐字节一致，3 次重跑记录相同；40 份消息记录与上一轮审查时逐字节相同，说明返工没有改变协议输出。
- `./tools/verify.sh --native`（Godot 4.7.2，head 040a8c1）：76 个套件共 9,648 项检查全部通过，比上一轮多出 R1 的 24 项和 R2 的 1 项；日志中没有 SCRIPT ERROR / ERROR，总数与返工汇报一致；结束后用户数据目录只有引擎目录和 workspace_preview_v7。日志在 `.godot/behavior-tree-review/p1-rework/full-native.log`。
- `git diff --check 6e0edc3..040a8c1` 通过；变更文档的本地链接和锚点全部有效。
- 探针、日志与会话记录在 `.godot/behavior-tree-review/p1-rework/` 和 `.godot/behavior-tree-review/p1/`，不纳入 Git。

## 非阻塞说明

1. 返工汇报记录了首轮全量中 native_grid_calibration、native_scene_layers、native_scene_context 各失败一次，单独重跑和第二次全量都通过。本次改动不涉及这些界面，我的全量运行中这三个套件也都通过。如果以后再次出现，应单独排查这几处真实输入测试的稳定性。
2. 返工计划中关于观测编码耗时的说明继续有效，留给阶段 2 处理，并在 AC2.8 的测量中关注。

## 交接

阶段 1 验收通过。用户可以向 Codex 下达阶段 2（行为树执行）的执行指令；阶段 2 按[计划](013-behavior-tree-plan.md)的「行为树规格」实现，验收时我会用独立参考模型逐字节比对行为树角色的动作。
