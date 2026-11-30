# local-cleanup：执行记录

- 任务 ID：local-cleanup
- 日期：2026-11-30（Asia/Singapore）
- 内容作者：Claude Code（本任务的 PM 对话，用户指定直接执行）
- 当前角色：执行者
- 状态：已完成
- 依据：
  - [清理计划](002-local-cleanup-plan.md)（20bd591，用户已确认）；
  - 用户：「都删掉吧，确认。」
- Git 基线：sim-front 20bd591
- 审查目标：本记录与索引同提交，仓库里没有其他文件变化
- 下一接手者：用户（任务已结束）

## 结果

按计划的清单快照（`.godot/local-cleanup/inventory.json`）逐项删除，删除前后都核对了。

| 类别 | 条目 | 大小 |
| --- | --- | --- |
| `.godot/` 下已结束任务的产物 | 105 个目录、109 个零散文件 | 3,964.7 MB |
| 用户确认删除的待定项 | `demo-example`、`examples`、`previews`、`refactor-backup` | 32.5 MB |
| 部分清理 | `analyse-polish-2b/`、`navigation-perf/` 中除保留项外的 96 项 | 492.2 MB |
| 用户数据目录 | `workspace_preview_v7`、`v8`、`v9`，以及 11 个测试残留临时目录 | 0.7 MB |
| 旧项目 | 验收包 `/Users/zungya/Project/godotProject/sim-front-analyse-acceptance` | 0.2 MB |
| 用户的文件夹 | `/Users/zungya/Project/sim-front-project`（空的 `122` 和 `test1/example.png`） | 0.04 MB |

- **合计：** 330 项，4,490 MB。
- **worktree：** 3 个旧 worktree 先用 `git worktree remove --force` 移除，再执行 `git worktree prune`。它们的内容由 git 删除，没有计入上表。
- **磁盘占用：** `.godot/` 从 5.0 GB 降到 374 MB（du 统计），剩余主要是 pysim 测试每次重写的 `pysim-parity/`。
- **逐项日志：** `.godot/local-cleanup/deleted.json`，不入库。

## 验收

| ID | 结果 |
| --- | --- |
| AC-C1 | 清单内条目全部删除，没有缺失项；`.godot/` 下剩下的正好是保留清单：<br>- Godot 自己的缓存；<br>- 测试与工具输出；<br>- `analyse-acceptance/`；<br>- 两份基线文件；<br>- 本任务的 `local-cleanup/`。<br>两份基线文件删除前后的 SHA-256 相同 |
| AC-C2 | `git worktree list` 只剩主仓库；`git status` 干净 |
| AC-C3 | - 真实 `settings.cfg` 的 SHA-1 与修改时间不变（19851bf…，1794127520）；<br>- 用户数据目录只剩 `settings.cfg`、`logs`、`shader_cache`、`vulkan`、`objectdb_snapshots`；<br>- Godot 编辑器一直开着，没有关闭；<br>- 清理后 `./tools/verify.sh analysis_polish` 通过（19 项）；<br>- 没有打开浏览器 |
| AC-C4 | 本记录 |

## 说明

- **开发底图的原图已删除：** `tests/fixtures/workspace/README.md` 写着开发底图来自 `/Users/zungya/Project/sim-front-project/test1/example.png`，这个原图已按用户确认删除。仓库里的 `tests/fixtures/workspace/example.png` 不受影响。说明里的来源路径已不存在，按计划本任务不改仓库文件，保留原样。
- **两份基线：** `.godot/analyse-polish-2b/equivalence.json` 和 `final/benchmark-small-high.json` 留给 analyse-risk-cost 的 AC-W3 使用，该任务验收后可以删除。
