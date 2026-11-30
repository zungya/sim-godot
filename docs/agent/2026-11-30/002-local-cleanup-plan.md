# local-cleanup：清理本机遗留的测量产物、副本和旧项目

- 任务 ID：local-cleanup
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（确认范围：「删除」各项，以及「待用户决定」的全部 5 项也删除；「保留」各项不动）
- 依据：用户指令，按时间顺序：
  1. 「W1 用风险代价，W4 保留合并，确认，不需要保留旧项目了，另外再开一个清理任务」；
  2. 「都删掉吧，确认。」
- Git 基线：sim-front c5deaf2
- 下一接手者：Claude Code（执行）

## 目标与范围

只清理本机上 Git 之外的遗留文件，不改仓库里的任何文件。

- **清单来源：** 2026-11-30 盘点，下列大小按文件字节计。快照保存在 `.godot/local-cleanup/inventory.json`。
- **执行规则：** 只删清单里的条目。执行期间新出现的文件一律不动，例如 Codex 执行 analyse-risk-cost 时产生的文件。

## 删除（默认）

| 类别 | 条目 | 大小 |
| --- | --- | --- |
| 旧格式项目（用户确认不保留） | - 用户数据目录 `~/Library/Application Support/Godot/app_userdata/sim-front/` 下的开发预览项目 `workspace_preview_v7`、`workspace_preview_v8`、`workspace_preview_v9`；<br>- 验收包 `/Users/zungya/Project/godotProject/sim-front-analyse-acceptance`（v9） | 约 1.8 MB |
| 测试中断后残留的临时目录 | 用户数据目录下的 `ui_project_*`（4 个）、`ui_settings_*`（3 个）、`ui_source_*`（4 个），日期为 10-29 至 11-26 | 约 0.15 MB |
| 旧的 git worktree | `.godot/analyse-polish-phase2/baseline`（d86aebe）、`.godot/analyse-polish-stage1/baseline`（d86aebe）、`.godot/navigation-perf/baseline`（8fc1f06）。先用 `git worktree remove --force` 移除，再 `git worktree prune` | 含在下一行 |
| `.godot/` 下已结束任务的产物 | - 105 个目录，见附录：各任务的探针、测量、审查输出和副本，最早到 10 月；<br>- 根目录下 109 个零散文件：97 个 `.log`、5 个 `.txt`、7 个 `probe_phase4_*.gd` | 约 4.0 GB |
| `.godot/` 中两个目录的大部分 | - `analyse-polish-2b/`：只留下 analyse-risk-cost 验收要用的两份基线；<br>- `navigation-perf/`：只留下 pysim 测试每次会重写的 `parity/` 和 `parity-summary.json` | 约 0.5 GB |

合计约 4.5 GB。

## 待用户决定（用户确认：全部删除）

| 条目 | 内容 | 大小 |
| --- | --- | --- |
| `.godot/demo-example/` | 11-04 的演示：编辑器和面板截图、演示项目、演示脚本 | 27.4 MB |
| `.godot/previews/` | 11-08 前的界面截图 | 4.9 MB |
| `.godot/examples/key-door` | 钥匙门示例 | 很小 |
| `.godot/refactor-backup/source.zip` | 10-11 重构前的源码压缩包，内容在 Git 历史里都有 | 0.16 MB |
| `/Users/zungya/Project/sim-front-project/` | 你自己的文件夹，已经没有项目文件：<br>- `122` 是空文件夹；<br>- `test1` 里只有开发底图的原图 `example.png` | 44 KB |

## 保留

- **Godot 自己的缓存：**
  - `.godot/` 下的 `.gdignore`、`editor/`、`imported/`、`shader_cache/`、`global_script_class_cache.cfg`、`uid_cache.bin`、`scene_groups_cache.cfg`；
  - 用户数据目录下的 `settings.cfg`、`logs/`、`shader_cache/`、`vulkan/`、`objectdb_snapshots/`。

  编辑器正开着这个项目，这些都不动。
- **测试与工具每次运行会重写的输出：**
  - verify.sh 的 `verification/`；
  - pysim 测试的 `pysim-parity/`、`pysim-gateway-parity/`、`protocol-schema/`；
  - 测量工具的默认输出 `analyse-phase-4a/`。
- **验收包的生成脚本：** `.godot/analyse-acceptance/`。
- **analyse-risk-cost 的基线：** `.godot/analyse-polish-2b/equivalence.json` 和 `.godot/analyse-polish-2b/final/benchmark-small-high.json`。该任务验收后可以再删。

## 执行与验收

- **执行者：** 建议用户确认后由 Claude Code 直接执行，因为只删本机文件、不改代码。
- **验收标准：**

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC-C1 | 清单内的条目已删除，保留项都在；两份基线文件的哈希不变 | 删除前后的清单对比 |
| AC-C2 | `git worktree list` 只剩主仓库；`git status` 干净，仓库文件没有变化 | 实际运行 |
| AC-C3 | - 真实 `settings.cfg` 的哈希和修改时间不变；<br>- 没有关闭用户的 Godot 编辑器；<br>- 清理后 `./tools/verify.sh analysis_polish` 通过，说明项目照常可用 | 实际运行 |
| AC-C4 | 执行记录列出实际删除的条目数、释放的空间，以及保留下来的待定项 | 记录 |

- **记录：** 执行记录写入本日期目录并提交，只提交记录与索引。

## 后续（不在本任务）

UI 测试中途中断时，会在用户数据目录留下 `ui_project_*` 等临时目录。如果需要，以后可以让测试在开始前清掉上次的残留。

## 附录：`.godot/` 下删除的 105 个目录

`agent-workflow-validation`、`analyse`、`analyse-phase-4-execution`、`analyse-phase-4-spike`、`analyse-phase-4b`、`analyse-phase-5a`、`analyse-phase-5b`、`analyse-polish-2b-fix`、`analyse-polish-phase2`、`analyse-polish-stage1`、`analyse-spike`、`behavior-tree-1`、`behavior-tree-2`、`behavior-tree-3`、`behavior-tree-review`、`behavior-tree-rework-1`、`character`、`character-phase-2`、`character-review`、`document-organization`、`event-layer`、`gateway-hub-phase-2`、`gateway-hub-rework`、`interaction-rules-1`、`interaction-rules-2`、`interaction-rules-review`、`logic-rules`、`logic-rules-phase-2`、`logic-rules-review`、`logic-rules-rework`、`object-placement`、`object-placement-phase2`、`object-placement-phase3`、`object-placement-review`、`object-signals`、`object-signals-review`、`phase4-original-tests`、`phase5`、`phase5-review`、`phase6`、`phase6-review`、`phase7`、`phase7-review`、`phase8`、`phase8-review`、`phase9`、`phase9-review`、`phase9-rework`、`pm-analyse-polish`、`probes`、`pycache`、`python-sim-1`、`python-sim-phase-2`、`python-sim-phase-2-rework`、`python-sim-phase-3`、`python-sim-plan`、`python-sim-review`、`python-sim-rework-1`、`redblue-rollback`、`refactor`、`review-analyse-phase-1`、`review-analyse-phase-2`、`review-analyse-phase-3`、`review-analyse-phase-4a`、`review-analyse-phase-4b`、`review-analyse-phase-5a`、`review-analyse-phase-5b`、`review-analyse-polish-1`、`review-analyse-polish-2`、`review-gateway-hub`、`review-gateway-launcher`、`review-navigation-perf`、`review-rl-keydoor`、`review-rl-monitor`、`review-transport-perf`、`review-transport-rl-polish`、`rl-keydoor-phase-1`、`rl-keydoor-phase-2`、`rl-probe`、`run-polish`、`run-polish-review`、`signal-gateway-phase-1`、`signal-gateway-phase-2`、`signal-gateway-phase-2-rework`、`signal-gateway-polish-2`、`signal-gateway-polish-2-review`、`signal-gateway-polish-3`、`signal-gateway-polish-3-review`、`signal-gateway-polish-phase-1`、`signal-gateway-polish-phase-2`、`signal-gateway-polish-review`、`signal-gateway-review`、`sim-interface-3a`、`sim-interface-3b`、`sim-interface-review`、`simulation-phase-1`、`simulation-phase-2`、`simulation-review`、`transport-perf-phase-1`、`transport-perf-phase-2`、`transport-perf-phase-2-rework`、`transport-perf-phase-3-rework`、`transport-probe`、`transport-rl-polish`、`verify`
