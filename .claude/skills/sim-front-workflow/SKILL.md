---
name: sim-front-workflow
description: "用于 sim-front 的需求讨论、执行计划、代码验收和返工；遵循 Claude PM、Codex 执行、Claude Code 审查分工，按日期用 Markdown 和 Git 交接。"
---

# Claude 项目协作入口

使用本 skill 时，先读取项目根 `.agents/skills/sim-front-workflow/SKILL.md` 的[共享正文](../../../.agents/skills/sim-front-workflow/SKILL.md)，按用户指定的 PM、审查或修复角色执行；写交接记录时读取正文链接的 templates.md。共享正文是流程的唯一维护位置，本文件只负责 Claude Code 的技能发现。

技术约定来自项目根 AGENTS.md；实际计划、汇报、验收与返工文件都在 docs/agent/YYYY-MM-DD/，每次交付都按共享正文标注作者 / 动作并提交 Git。计划提出不等于用户已授权执行，审查者可以按规定自行修复批准范围内的问题。
