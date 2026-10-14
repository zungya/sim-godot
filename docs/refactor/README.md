# 重构历史索引

[文档导航](../README.md) · [代理交接总索引](../agent/README.md)

阶段 0–9 已于 2026-10-14 完成并验收，原设计、计划、实施汇报和评审共 25 份已归入 docs/agent/ 的日期目录。本目录保留迁移索引，便于从旧路径找到记录。

## 归档依据

归档日期取文档首次纳入 Git 的提交时间，按 Asia/Singapore 转换；这不是对实际撰写时间的推断。归档保留截至整理基线的最终合并稿，包括原有追加返工和复审内容；首次提交与最后内容提交分别列在下表。更早版本可沿原路径与下列提交查询，迁移后可用 git log --follow 查询历史。

原文只更新可点击链接的目标；文中旧路径、类名、阶段规则和测试结果保留为历史证据。当前开发遵循根 AGENTS.md、共享 skill 和正式技术文档。实施 / 验收的作者归属依据原阶段计划与已有交接；设计和计划原文未标内容作者，保留“未标明”。本次归档整理者为 Codex。

整理基线：`94f45f22d46c58b2f394dad3a4f57624d13d61f6`。最终代码标签为 `refactor-p9`，阶段 9 关闭验收提交为 `34a82ac`；这些提交与标签保持原值。

## 原路径与新位置

| 原路径（docs/refactor/ 下） | 新位置 | 原作者 / 角色 | 首次提交 | 最后内容提交 |
| --- | --- | --- | --- | --- |
| `design.md` | [2026-10-12/001-refactor-design.md](../agent/2026-10-12/001-refactor-design.md) | 未标明 | `4d38321` | `34a82ac` |
| `phases.md` | [2026-10-12/002-refactor-plan.md](../agent/2026-10-12/002-refactor-plan.md) | 未标明 | `4d38321` | `609ea13` |
| `reports/phase-0.md` | [2026-10-12/003-refactor-phase-0-execution.md](../agent/2026-10-12/003-refactor-phase-0-execution.md) | Codex（实施） | `b76e6fd` | `b76e6fd` |
| `reports/phase-1.md` | [2026-10-12/004-refactor-phase-1-execution.md](../agent/2026-10-12/004-refactor-phase-1-execution.md) | Codex（实施） | `2880549` | `3a5516a` |
| `reviews/phase-0-1.md` | [2026-10-12/005-refactor-phase-0-1-review.md](../agent/2026-10-12/005-refactor-phase-0-1-review.md) | Claude（验收） | `3a5516a` | `784e681` |
| `reports/phase-2.md` | [2026-10-12/006-refactor-phase-2-execution.md](../agent/2026-10-12/006-refactor-phase-2-execution.md) | Codex（实施） | `784e681` | `bea91cd` |
| `reviews/phase-2.md` | [2026-10-12/007-refactor-phase-2-review.md](../agent/2026-10-12/007-refactor-phase-2-review.md) | Claude（验收） | `bea91cd` | `bea91cd` |
| `reports/phase-3.md` | [2026-10-12/008-refactor-phase-3-execution.md](../agent/2026-10-12/008-refactor-phase-3-execution.md) | Codex（实施） | `b7b1924` | `b7b1924` |
| `reviews/phase-3.md` | [2026-10-13/001-refactor-phase-3-review.md](../agent/2026-10-13/001-refactor-phase-3-review.md) | Claude（验收） | `558c5f9` | `558c5f9` |
| `reports/phase-3b.md` | [2026-10-13/002-refactor-phase-3b-execution.md](../agent/2026-10-13/002-refactor-phase-3b-execution.md) | Codex（实施） | `558c5f9` | `d0ca3b8` |
| `reviews/phase-3b.md` | [2026-10-13/003-refactor-phase-3b-review.md](../agent/2026-10-13/003-refactor-phase-3b-review.md) | Claude（验收） | `54096fb` | `54096fb` |
| `reports/phase-4a.md` | [2026-10-13/004-refactor-phase-4a-execution.md](../agent/2026-10-13/004-refactor-phase-4a-execution.md) | Codex（实施） | `1b97c2c` | `1b97c2c` |
| `reviews/phase-4a.md` | [2026-10-13/005-refactor-phase-4a-review.md](../agent/2026-10-13/005-refactor-phase-4a-review.md) | Claude（验收） | `4bdc0a9` | `4bdc0a9` |
| `reports/phase-4.md` | [2026-10-13/006-refactor-phase-4-execution.md](../agent/2026-10-13/006-refactor-phase-4-execution.md) | Codex（实施） | `5668292` | `5668292` |
| `reviews/phase-4.md` | [2026-10-13/007-refactor-phase-4-review.md](../agent/2026-10-13/007-refactor-phase-4-review.md) | Claude（验收） | `2b17043` | `2b17043` |
| `reports/phase-5.md` | [2026-10-14/002-refactor-phase-5-execution.md](../agent/2026-10-14/002-refactor-phase-5-execution.md) | Codex（实施） | `c5c7ad9` | `6b34754` |
| `reviews/phase-5.md` | [2026-10-14/003-refactor-phase-5-review.md](../agent/2026-10-14/003-refactor-phase-5-review.md) | Claude（验收） | `7b366e6` | `7b366e6` |
| `reports/phase-6.md` | [2026-10-14/004-refactor-phase-6-execution.md](../agent/2026-10-14/004-refactor-phase-6-execution.md) | Codex（实施） | `e914cbf` | `d9d4f70` |
| `reviews/phase-6.md` | [2026-10-14/005-refactor-phase-6-review.md](../agent/2026-10-14/005-refactor-phase-6-review.md) | Claude（验收） | `1dd5e52` | `1dd5e52` |
| `reports/phase-7.md` | [2026-10-14/006-refactor-phase-7-execution.md](../agent/2026-10-14/006-refactor-phase-7-execution.md) | Codex（实施） | `1dd5e52` | `7e87054` |
| `reviews/phase-7.md` | [2026-10-14/007-refactor-phase-7-review.md](../agent/2026-10-14/007-refactor-phase-7-review.md) | Claude（验收） | `479304f` | `479304f` |
| `reports/phase-8.md` | [2026-10-14/008-refactor-phase-8-execution.md](../agent/2026-10-14/008-refactor-phase-8-execution.md) | Codex（实施） | `d00f267` | `d00f267` |
| `reviews/phase-8.md` | [2026-10-14/009-refactor-phase-8-review.md](../agent/2026-10-14/009-refactor-phase-8-review.md) | Claude（验收） | `032d043` | `032d043` |
| `reports/phase-9.md` | [2026-10-14/010-refactor-phase-9-execution.md](../agent/2026-10-14/010-refactor-phase-9-execution.md) | Codex（实施） | `833a62d` | `609ea13` |
| `reviews/phase-9.md` | [2026-10-14/011-refactor-phase-9-review.md](../agent/2026-10-14/011-refactor-phase-9-review.md) | Claude（验收） | `609ea13` | `34a82ac` |
