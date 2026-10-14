# project-workflow：交付时同步更新交接索引

- 任务 ID：project-workflow
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：修复者
- 状态：通过（纯流程文案，核对后关闭）
- 依据：[验收单](014-project-workflow-review.md)中的非阻塞后续建议；用户 2026-10-14 回复「可以加更新索引」
- Git 基线：483668a0e2361cf1d51a62b94b89d7ecc3a32532
- 审查目标：本记录与 skill 修改同一提交
- 下一接手者：用户

## 对应问题与接手理由

验收时发现 [代理交接索引](../README.md) 的「当前任务」表没有指定维护人，skill 也没要求交付时更新它，容易过期。用户同意补上这条规则。改动只有一句流程文案，由审查者直接处理。

## 修复结果

[共享 skill](../../../.agents/skills/sim-front-workflow/SKILL.md) 的「Markdown 交接位置」一节新增一句：每次交付在同一提交中更新交接索引，包括新任务加行、已有任务改为最新交接链接和状态，以及首次使用新日期目录时补日期表。Claude Code 入口只引用共享正文，不需要同步修改。本提交按新规则更新了 project-workflow 的索引行。

## 交接与结论

这是纯流程文案，按 skill「纯文案 / 排版修正可以核对后记录关闭」处理，不需要 Codex 独立复核。本地 Markdown 链接全部有效，`git diff --check` 通过。
