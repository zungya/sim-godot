# project-workflow：建立项目协作与交接流程

- 任务 ID：project-workflow
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现完成，待 Claude Code 验收
- 依据：用户直接要求建立 Claude PM、Codex 执行、Claude Code 验收的项目 skill；补充要求每次计划、返工计划、修复、执行与返工均提交 Git，标注作者和动作，Markdown 交接统一存放在当日目录。
- Git 基线：34a82acec87daad2e08cec2122558b64b4c8d586
- 审查目标：本报告与本次流程文件同一次提交；最终 SHA 由交接回复提供，审查者在新审查单中记录实际 base / head。
- 下一接手者：Claude Code（审查者）

## 完成范围

| ID | 要求 | 实现 |
| --- | --- | --- |
| AC1 | Claude 与用户讨论需求、提交计划；用户随后授权 Codex 执行 | [共享 skill](../../../.agents/skills/sim-front-workflow/SKILL.md) 明确分工、授权与执行依据 |
| AC2 | Claude Code 验收、打回返工，必要时自行修复 | 规定稳定问题 ID、返工轮次、直接修复的范围和记录；行为修复交 Codex 独立复核 |
| AC3 | 双方每次交付均 Git，标注是谁及做了什么 | 统一 `[Claude / Codex][动作] 任务ID: 具体内容`；实际内容作者与代为落盘者分别记录 |
| AC4 | 交接全部使用当日目录的 Markdown | 使用 `docs/agent/YYYY-MM-DD/NNN-任务ID-动作.md`，跨天保留任务 ID 并链接前序记录 |
| AC5 | Codex 与 Claude 有各自项目入口，共用流程正文 | 新增 Codex skill、Claude Code skill 入口和根 [CLAUDE.md](../../../CLAUDE.md)，更新 [AGENTS.md](../../../AGENTS.md) 与 [开发文档](../../development.md) |

## 文件与使用方式

共享正文在 `.agents/skills/sim-front-workflow/SKILL.md`，记录模板在同目录 `references/templates.md`。Codex 使用 `$sim-front-workflow`；Claude Code 使用 `/sim-front-workflow`，其 `.claude/skills/` 入口读取同一正文。根 CLAUDE.md 导入 AGENTS.md 的技术约定，避免重复维护两份开发规则。

目录与入口依据：[Codex skill 文档](https://learn.chatgpt.com/docs/build-skills)、[Claude Code skills 文档](https://code.claude.com/docs/en/skills)、[Claude Code memory 文档](https://code.claude.com/docs/en/memory)。普通 Claude 聊天无法访问仓库时，由用户提供项目规则和相关文件，计划先作为草稿；有仓库权限的客户端保存原文并提交，明确内容作者和实际提交者。

本次按用户的直接指令建立流程，没有另行生成 Claude 计划。历史重构记录保留原位置，后续实际任务交接使用新目录。

## 验证

- `quick_validate.py`：共享 skill 与 Claude Code 入口均通过。系统 Python 和内置 Python 缺少 PyYAML 时校验器直接退出；随后在 `.godot/agent-workflow-validation/` 隔离环境安装依赖并重新校验通过。
- Markdown 链接与入口检查：7 份 Markdown 的 52 个本地链接均有效；两个 skill 名称一致，Codex 元信息满足要求，CLAUDE.md 的 AGENTS 导入有效。
- `./tools/verify.sh`：资源导入与 28 个 headless 套件通过，共 5491 项检查，0 失败。日志位于 `.godot/verification/`，不纳入 Git。
- `git diff --check`：通过。

本次修改为 Markdown 与 skill 元信息，无 UI / 输入行为改动，未运行 native / display 验证。尚未由 Claude Code 独立验收，也未实测重新开启客户端后的技能发现。

## 交接

请 Claude Code 检查 AC1–AC5，重点核对角色分工、计划与执行授权、每种动作的 Git 标注、日期目录与跨天规则、直接修复的记录和复核要求，以及两个入口是否引用同一流程正文。验收或返工记录写入审查当日的 `docs/agent/` 目录，并按对应动作提交 Git。
