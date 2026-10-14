# project-workflow：验收协作流程配置

- 任务 ID：project-workflow
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：用户要求验收积压任务；[Codex 执行汇报](001-project-workflow-execution.md)。本任务由用户直接交办，没有 Claude 计划，验收标准取汇报中的 AC1–AC5。
- Git 基线：34a82acec87daad2e08cec2122558b64b4c8d586
- 审查目标：94f45f22d46c58b2f394dad3a4f57624d13d61f6
- 下一接手者：用户

## 审查范围

逐份阅读 94f45f2 的 8 个文件：共享 skill、记录模板、Codex 元信息、Claude Code 入口、根 CLAUDE.md、AGENTS.md 与 development.md 的增补、执行汇报。之后的 fa034c7、d26c8bf 只改了 AGENTS.md 与 development.md 的导航句；skill、模板和 CLAUDE.md 至今未变，所以本结论同样适用于当前 HEAD。

## 结论

通过。

| AC | 核对结果 |
| --- | --- |
| AC1 | skill 的「分工与授权」区分用户、PM、执行者、审查者；计划完成只交付文档，用户说「执行这份计划」才授权实现。CLAUDE.md 与 AGENTS.md 口径一致 |
| AC2 | 审查结论分通过、返工、待决策三种；问题用稳定 R 编号，新一轮沿用旧编号；自行修复先在审查记录登记 R 编号、理由和范围，改变行为的修复交 Codex 独立复核，纯文案可直接关闭 |
| AC3 | 提交标题统一为 `[作者][动作] 任务ID: 内容`，给出 7 类示例；内容作者与代为落盘者分开记录；不改 Git 身份；与代码同提交的报告不预填自身 SHA |
| AC4 | 文件放 `docs/agent/YYYY-MM-DD/NNN-任务ID-动作.md`，按 Asia/Singapore 取日期；跨天保留任务 ID 并链接前序记录，不移动历史文件 |
| AC5 | Claude Code 入口只负责技能发现并指向共享正文；CLAUDE.md 用 `@AGENTS.md` 导入技术约定，流程正文只在一处维护 |

## 验收证据

- Claude Code 侧实测：本会话的可用技能列表里有 `sim-front-workflow`，CLAUDE.md 的 `@AGENTS.md` 导入生效（AGENTS.md 全文已载入会话）。
- Codex 侧的技能发现没有在 Codex 客户端复核，执行汇报同样注明未实测；以下次 Codex 使用 `$sim-front-workflow` 的结果为准。
- 本地链接（含锚点）用脚本检查：94f45f2 时 37 份 Markdown、93 个链接，当前 HEAD 时 41 份、177 个链接，全部有效。
- 本任务只改文档和 skill 元信息，没有在 94f45f2 单独运行 verify。同一轮验收在当前 HEAD（d26c8bf）运行 `./tools/verify.sh`：28 个 headless 套件 5481 项检查全部通过。

## 后续建议（非阻塞）

document-organization 新增的 [代理交接索引](../README.md) 有「当前任务」状态表，但 skill 没有规定谁在交付时更新它，容易过期。本次三份验收已顺手更新各自的状态行。是否在 skill 中加一句「交付时同步更新索引状态」，由用户决定。
