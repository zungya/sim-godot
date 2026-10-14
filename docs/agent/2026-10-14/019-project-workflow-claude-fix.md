# project-workflow：记录交接前原地修订，交接后冻结

- 任务 ID：project-workflow
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：修复者
- 状态：通过（纯流程文案，核对后关闭）
- 依据：用户 2026-10-14 指示：已提交的计划在交接前可以修改，交接后之前的内容不能再改，否则讨论有分歧时会多出好几版，造成混乱和上下文浪费；要求把这条规则写进 skill
- Git 基线：de7ba3deaf696048178c418dae328168a04d7f3c
- 审查目标：本记录与 skill 修改同一提交
- 下一接手者：用户

## 对应问题与接手理由

原 skill 规定「修订或新轮次创建新文件」，讨论中的计划每修订一次就多一份文件和一个提交。object-placement 计划确认时，就因此多出了一份确认记录和一个提交。用户要求改为交接前原地修改，由审查者直接更新流程文案。

## 修复结果

- [共享 skill](../../../.agents/skills/sim-front-workflow/SKILL.md)：
  - 「Markdown 交接位置」规定记录在交接前原地修改，交接后冻结，并定义交接是下一角色开始依据该记录工作。
  - 「每次交付都提交 Git」规定交接前的修订合并进原提交；只有原提交之后没有他人提交、也未推送时才改写历史，已交接的提交不得改写。
  - 「1. Claude 讨论需求并提出计划」改为把确认结论直接写回同一份计划，不另建确认记录。
- [记录模板](../../../.agents/skills/sim-front-workflow/references/templates.md)：把「计划版本」改为计划文件和确认状态。
- [AGENTS.md](../../../AGENTS.md)：协作段同步一句，供 Codex 直接遵循。
- 按新规则，object-placement 的确认记录已并回[计划](018-object-placement-plan.md)：原来的两个计划提交 2954d7c、011b5a7 已改写为一个提交 de7ba3d。改写前确认这两个提交位于分支顶端，之后没有其他提交，仓库也没有远端。

## 交接与结论

纯流程文案，按 skill 处理为核对后关闭，不需要 Codex 独立复核。本地 Markdown 链接全部有效，`git diff --check` 通过。
