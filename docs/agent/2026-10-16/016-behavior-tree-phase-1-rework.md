# behavior-tree：阶段 1 修复 R1–R3

- 任务 ID：behavior-tree
- 日期：2026-10-16（Asia/Singapore）
- 内容作者：Codex
- 当前角色：修复者
- 状态：R1–R3 已修复并验证，待 Claude Code 复审
- 依据：用户指令「修复 R1–R3」；[阶段 1 返工计划](015-behavior-tree-phase-1-rework-plan.md)，交接提交 `6e0edc3f7498b221637f46e9989b928117f65e0d`；承接[阶段 1 执行汇报](014-behavior-tree-phase-1-execution.md)和[原计划](013-behavior-tree-plan.md)
- Git 基线：`6e0edc3f7498b221637f46e9989b928117f65e0d`；原执行提交为 `fca48f0d2ddc624f227f37e4070bb6bff9cb73b0`
- 审查目标：本汇报与修复代码、测试、正式文档及索引同提交，实际 head 由本汇报的引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| R ID | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| R1 | BehaviorTreeData 在判定 target=cell 和发现条件字段之前，先验证 target 为字符串且属于允许集合；非法值返回 PROPERTY_RANGE，不能进入规范化、模型或导出。删除原参数循环中的重复 target 检查；ordered / cells 继续只读取已通过边界校验的数据 | behavior_format 新增 24 项检查：at / move_to × 整数、数组、对象、布尔、小数、null × 文本 / 事务两条路径。12 项文本检查精确代码、完整嵌套路径与行号；12 项通过 EditorContext.edit 调用 SceneTransaction.set_value，检查相同诊断，以及模型 / 节点身份、节点文本、导出与已有 redo 历史不变 | 已修复，待复审 |
| R2 | 恢复独立的上一版本拒绝用例，输入版本 6 和同时违反网格规则的节点；要求 node 为空且恰有一条 VERSION，消息精确为「仅支持 sim-node 格式版本 7」 | node_codec 增加 1 项，套件共 803 项通过；原版本循环 6、8、7.0、"7"、null 保留 | 已修复，待复审 |
| R3 | scene_format「外部读取与校验」补充 behaviorTree 导出 name / root，并链接树结构规则；补充行为树 Controller 的必填 behavior / REQUIRED_REFERENCE、引用目标类型及路线点 / 树 cell 的网格边界 | 文档逐项核对返工要求，本地链接与 diff 检查见下方 | 已修复，待复审 |

## 验证与偏差

先只加入 R1 回归，在原实现上运行 `./tools/verify.sh behavior_format`：复现非法 target 的脚本错误与误接受，日志 `.godot/behavior-tree-rework-1/target-before.log`。修复后运行 `./tools/verify.sh behavior_format node_codec`，资源导入、behavior_format 的 69 项与 node_codec 的 803 项全部通过，无脚本错误；日志为同目录 `targeted-after.log`。

复跑原审查文件 `.godot/behavior-tree-review/p1/probe_target.gd` 与 `probe_bounds.gd`，均退出码 0，无 SCRIPT ERROR / ERROR。核对探针输出：非法树 `accepted=false diagnostics=1`，事务 `errors=1`；五类非字符串 target 均为 PROPERTY_RANGE 且定位 target。其余原边界样例的合法 / 拒绝结果保持一致。探针本身仅打印结果，不能代替新增的 24 项断言。日志为 `.godot/behavior-tree-rework-1/probe-target-after.log`、`probe-bounds-after.log`。

最终完整验证命令：

```sh
./tools/verify.sh --native
```

Godot 4.7.2 资源导入通过，最终完整重跑的 47 个 headless、29 个 native 套件，共 76 个套件、9648 项检查全部通过，0 失败，无 SCRIPT ERROR / ERROR。最终完整日志为 `.godot/behavior-tree-rework-1/full-native-final.log`，各套件日志归档为同目录 `verification-final/`，计数摘要为 `verification-summary.json`。`git diff --check` 与变更 Markdown 的本地链接检查通过。

首轮完整验证中，native_grid_calibration 的 MeasureTool 预览、native_scene_layers 的 Image / Toolbar 显隐、native_scene_context 的创建菜单各出现一次真实输入断言失败，其余 73 个套件通过。未修改相关代码，隔离运行 `./tools/verify.sh --native grid_calibration scene_layers scene_context` 后三套的 headless / native 均通过，再完整运行上面的命令也全部通过；首轮失败未再次复现，原因未确定。首轮日志为 `full-native-first.log` / `verification-first/`，隔离复跑为 `native-rerun.log` / `native-rerun-logs/`，均保留在上述返工日志目录。

本次范围仅 R1–R3，没有改变树格式、协议、版本、运行语义或 UI。返工单中的观测编码性能建议留待阶段 2；原计划、执行汇报和返工计划未修改。

## 交接

请 Claude Code 以本汇报基线到引入提交的真实范围复审 R1–R3，重点核对非字符串 target 在文本 / 事务边界均被拒绝且没有脚本错误、失败后的模型与历史不变、版本诊断精确性及外部校验清单。修复与验证完成不替代独立验收；阶段 1 仍待复审结论。
