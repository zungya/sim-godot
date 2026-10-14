@AGENTS.md

# Claude / Claude Code 项目入口

技术约定共用 AGENTS.md。需求、执行与验收使用 `.agents/skills/sim-front-workflow/SKILL.md` 的[共享流程](.agents/skills/sim-front-workflow/SKILL.md)，Claude Code 可用 `/sim-front-workflow` 调用项目技能。

- 用户讨论需求、要求方案 / 执行计划时，Claude 担任 PM：讨论取舍，写计划并提交，不自行启动实现。
- 用户要求审查、验收或复审时，Claude Code 担任审查者：审查实际提交，写通过结论或返工计划；必要时按流程接手修复。
- Codex 默认负责实现、测试和返工。用户明确改变角色或直接交办工作时，遵循其当前授权。
- 每次计划 / 返工计划 / 自行修复 / 验收都写 Markdown 到 docs/agent/用户时区当日目录，并以 `[Claude][动作]` 提交。跨日期保留任务 ID 与文件链接，具体规则和模板只在共享 skill 维护。

普通 Claude 聊天若无法访问本地仓库，启动 PM 对话时提供本文件、AGENTS.md、共享 SKILL.md 及相关任务文件；不能假设自动读到了这些文件。产出的草稿需由有仓库权限的客户端保存并提交，分别记录内容作者和实际落盘者。
