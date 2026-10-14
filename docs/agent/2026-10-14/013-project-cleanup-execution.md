# project-cleanup：清理重构残留

- 任务 ID：project-cleanup
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：清理完成，待 Claude Code 验收
- 依据：用户直接要求删除 refactor 目录，清理重构后已无用途的旧代码，在新架构基础上继续；承接 [文档整理汇报](012-document-organization-execution.md)。
- Git 基线：fa034c7655f8fa3f2a351096662f8d05ff4f0814
- 审查目标：本报告与清理改动同一次提交，最终 SHA 由交接回复提供。
- 下一接手者：Claude Code（审查者）

## 完成范围与依据

| ID | 清理内容 | 依据 / 结果 |
| --- | --- | --- |
| AC1 | 删除 docs/refactor/ | 原目录仅剩迁移索引；来源表并入本报告，更新文档导航、开发文档、代理索引及上一汇报的链接 |
| AC2 | 删除 components/terrain_preset_card.tscn | 无路径或 UID 引用；实际 TerrainPanel 使用 terrain/terrain_preset_card.tscn，保留其脚本与 UID |
| AC3 | 删除 tools/icon_sheet.gd 与 UID | 基线遗留的图标总览探针，无应用、测试、验证 runner 或当前文档调用 |
| AC4 | 删除 EditorStyle.ACCENT / BORDER | 两个颜色常量只有声明，没有脚本、场景或测试引用；同步修正 TerrainPresets 的旧属性副本注释 |
| AC5 | 核对其余代码与资源 | 应用、测试及当前开发工具的资源图核对；旧模型 / controller / 兼容接口已经移除，没有额外保留层 |

已检查所有 editor 脚本 / 场景的资源路径及 class_name 引用、未使用 ext_resource、孤立脚本 UID、无调用函数和常量。引擎回调由 Godot 调用，不能按普通引用计数删除。当前 core / state / controller、验证套件和文档中使用的导出、schema、场景树及截图工具继续承担现有功能。

## 验证

- 资源 / 引用检查：删除的场景路径、场景 UID、工具脚本 / UID 和颜色常量均无活动引用；剩余脚本与 UID 配对完整，TerrainPanel 仍引用实际地形卡片。
- 文档检查：41 份 Markdown 的 175 个本地链接目标均有效，新导航锚点存在；原迁移表的 25 项来源信息完整保留。docs/refactor/ 已不存在。
- `./tools/verify.sh --native`：资源导入通过，28 个 headless 套件共 5481 项检查、17 个 native 套件共 1066 项检查，全部通过，0 失败；日志在 `.godot/verification/`。资源扫描计数因删除重复场景及旧工具减少 10 项，现有行为测试未删改。
- `git diff --check`：通过。重构提交与标签保持原值。

没有修改窗口控制或显示设置，未运行额外的 display 验证。尚未由 Claude Code 独立验收。

## 交接

请 Claude Code 核对 AC1–AC5，重点确认被删除内容没有运行时或工具入口引用、现有功能验证通过、历史记录链接有效。验收或返工继续使用当日 Markdown 和标注作者 / 动作的 Git 提交。

以下来源表来自文档整理提交 fa034c7 中的原迁移索引；本次调整位置和链接，保留各原文档的作者与提交信息。

## 重构归档来源

[文档导航](../../README.md) · [代理交接总索引](../README.md)

阶段 0–9 已于 2026-10-14 完成并验收，原设计、计划、实施汇报和评审共 25 份已归入 docs/agent/ 的日期目录。以下保留上次整理的原路径与提交来源。

### 归档依据

归档日期取文档首次纳入 Git 的提交时间，按 Asia/Singapore 转换；这不是对实际撰写时间的推断。归档保留截至整理基线的最终合并稿，包括原有追加返工和复审内容；首次提交与最后内容提交分别列在下表。更早版本可沿原路径与下列提交查询，迁移后可用 git log --follow 查询历史。

原文只更新可点击链接的目标；文中旧路径、类名、阶段规则和测试结果保留为历史证据。当前开发遵循根 AGENTS.md、共享 skill 和正式技术文档。实施 / 验收的作者归属依据原阶段计划与已有交接；设计和计划原文未标内容作者，保留“未标明”。原归档整理者为 Codex。

整理基线：`94f45f22d46c58b2f394dad3a4f57624d13d61f6`。最终代码标签为 `refactor-p9`，阶段 9 关闭验收提交为 `34a82ac`；这些提交与标签保持原值。

### 原路径与新位置

| 原路径（docs/refactor/ 下） | 新位置 | 原作者 / 角色 | 首次提交 | 最后内容提交 |
| --- | --- | --- | --- | --- |
| `design.md` | [2026-10-12/001-refactor-design.md](../2026-10-12/001-refactor-design.md) | 未标明 | `4d38321` | `34a82ac` |
| `phases.md` | [2026-10-12/002-refactor-plan.md](../2026-10-12/002-refactor-plan.md) | 未标明 | `4d38321` | `609ea13` |
| `reports/phase-0.md` | [2026-10-12/003-refactor-phase-0-execution.md](../2026-10-12/003-refactor-phase-0-execution.md) | Codex（实施） | `b76e6fd` | `b76e6fd` |
| `reports/phase-1.md` | [2026-10-12/004-refactor-phase-1-execution.md](../2026-10-12/004-refactor-phase-1-execution.md) | Codex（实施） | `2880549` | `3a5516a` |
| `reviews/phase-0-1.md` | [2026-10-12/005-refactor-phase-0-1-review.md](../2026-10-12/005-refactor-phase-0-1-review.md) | Claude（验收） | `3a5516a` | `784e681` |
| `reports/phase-2.md` | [2026-10-12/006-refactor-phase-2-execution.md](../2026-10-12/006-refactor-phase-2-execution.md) | Codex（实施） | `784e681` | `bea91cd` |
| `reviews/phase-2.md` | [2026-10-12/007-refactor-phase-2-review.md](../2026-10-12/007-refactor-phase-2-review.md) | Claude（验收） | `bea91cd` | `bea91cd` |
| `reports/phase-3.md` | [2026-10-12/008-refactor-phase-3-execution.md](../2026-10-12/008-refactor-phase-3-execution.md) | Codex（实施） | `b7b1924` | `b7b1924` |
| `reviews/phase-3.md` | [2026-10-13/001-refactor-phase-3-review.md](../2026-10-13/001-refactor-phase-3-review.md) | Claude（验收） | `558c5f9` | `558c5f9` |
| `reports/phase-3b.md` | [2026-10-13/002-refactor-phase-3b-execution.md](../2026-10-13/002-refactor-phase-3b-execution.md) | Codex（实施） | `558c5f9` | `d0ca3b8` |
| `reviews/phase-3b.md` | [2026-10-13/003-refactor-phase-3b-review.md](../2026-10-13/003-refactor-phase-3b-review.md) | Claude（验收） | `54096fb` | `54096fb` |
| `reports/phase-4a.md` | [2026-10-13/004-refactor-phase-4a-execution.md](../2026-10-13/004-refactor-phase-4a-execution.md) | Codex（实施） | `1b97c2c` | `1b97c2c` |
| `reviews/phase-4a.md` | [2026-10-13/005-refactor-phase-4a-review.md](../2026-10-13/005-refactor-phase-4a-review.md) | Claude（验收） | `4bdc0a9` | `4bdc0a9` |
| `reports/phase-4.md` | [2026-10-13/006-refactor-phase-4-execution.md](../2026-10-13/006-refactor-phase-4-execution.md) | Codex（实施） | `5668292` | `5668292` |
| `reviews/phase-4.md` | [2026-10-13/007-refactor-phase-4-review.md](../2026-10-13/007-refactor-phase-4-review.md) | Claude（验收） | `2b17043` | `2b17043` |
| `reports/phase-5.md` | [2026-10-14/002-refactor-phase-5-execution.md](002-refactor-phase-5-execution.md) | Codex（实施） | `c5c7ad9` | `6b34754` |
| `reviews/phase-5.md` | [2026-10-14/003-refactor-phase-5-review.md](003-refactor-phase-5-review.md) | Claude（验收） | `7b366e6` | `7b366e6` |
| `reports/phase-6.md` | [2026-10-14/004-refactor-phase-6-execution.md](004-refactor-phase-6-execution.md) | Codex（实施） | `e914cbf` | `d9d4f70` |
| `reviews/phase-6.md` | [2026-10-14/005-refactor-phase-6-review.md](005-refactor-phase-6-review.md) | Claude（验收） | `1dd5e52` | `1dd5e52` |
| `reports/phase-7.md` | [2026-10-14/006-refactor-phase-7-execution.md](006-refactor-phase-7-execution.md) | Codex（实施） | `1dd5e52` | `7e87054` |
| `reviews/phase-7.md` | [2026-10-14/007-refactor-phase-7-review.md](007-refactor-phase-7-review.md) | Claude（验收） | `479304f` | `479304f` |
| `reports/phase-8.md` | [2026-10-14/008-refactor-phase-8-execution.md](008-refactor-phase-8-execution.md) | Codex（实施） | `d00f267` | `d00f267` |
| `reviews/phase-8.md` | [2026-10-14/009-refactor-phase-8-review.md](009-refactor-phase-8-review.md) | Claude（验收） | `032d043` | `032d043` |
| `reports/phase-9.md` | [2026-10-14/010-refactor-phase-9-execution.md](010-refactor-phase-9-execution.md) | Codex（实施） | `833a62d` | `609ea13` |
| `reviews/phase-9.md` | [2026-10-14/011-refactor-phase-9-review.md](011-refactor-phase-9-review.md) | Claude（验收） | `609ea13` | `34a82ac` |
